import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../data/repositories/meal_repository.dart';
import '../../domain/entities/meal_log.dart';
import '../family_portal/resident_provider.dart';

class MealTrackerState {
  final List<MealLog> todayMeals;
  final List<FoodItem> foodLibrary;
  final bool isLoading;
  final String? errorMessage;
  final MealType selectedMealType;
  final NutritionTargets targets;

  const MealTrackerState({
    this.todayMeals = const [],
    this.foodLibrary = const [],
    this.isLoading = false,
    this.errorMessage,
    this.selectedMealType = MealType.breakfast,
    this.targets = const NutritionTargets(),
  });

  int get totalConsumedCalories => todayMeals.fold(0, (sum, m) => sum + m.consumedCalories);
  int get totalConsumedProtein => todayMeals.fold(0, (sum, m) => sum + m.consumedProtein);
  int get totalConsumedCarbs => todayMeals.fold(0, (sum, m) => sum + m.consumedCarbs);
  int get totalConsumedFat => todayMeals.fold(0, (sum, m) => sum + m.consumedFat);

  double get calorieProgress => targets.calories <= 0
      ? 0.0
      : (totalConsumedCalories / targets.calories).clamp(0.0, 1.0);
  double get proteinProgress => targets.protein <= 0
      ? 0.0
      : (totalConsumedProtein / targets.protein).clamp(0.0, 1.0);
  double get carbsProgress => targets.carbs <= 0
      ? 0.0
      : (totalConsumedCarbs / targets.carbs).clamp(0.0, 1.0);
  double get fatProgress => targets.fat <= 0
      ? 0.0
      : (totalConsumedFat / targets.fat).clamp(0.0, 1.0);

  bool get hasLowIntakeMeal => todayMeals.any((m) => m.isLowIntake);

  MealTrackerState copyWith({
    List<MealLog>? todayMeals,
    List<FoodItem>? foodLibrary,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    MealType? selectedMealType,
    NutritionTargets? targets,
  }) {
    return MealTrackerState(
      todayMeals: todayMeals ?? this.todayMeals,
      foodLibrary: foodLibrary ?? this.foodLibrary,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      selectedMealType: selectedMealType ?? this.selectedMealType,
      targets: targets ?? this.targets,
    );
  }
}

class MealTrackerNotifier extends StateNotifier<MealTrackerState> {
  final MealRepository _repository;
  final String _residentId;
  int _loadToken = 0;

  MealTrackerNotifier({
    required MealRepository repository,
    required String residentId,
  })  : _repository = repository,
        _residentId = residentId,
        super(MealTrackerState(isLoading: residentId.isNotEmpty)) {
    if (_residentId.isNotEmpty) {
      loadData();
    }
  }

  Future<void> loadData() async {
    if (_residentId.isEmpty) {
      state = const MealTrackerState(isLoading: false);
      return;
    }
    final token = ++_loadToken;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final library = await _repository.getFoodLibrary();
      final meals = await _repository.getTodayMeals(_residentId);
      final targets = await _repository.getNutritionTargets(_residentId);
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        foodLibrary: library,
        todayMeals: meals,
        targets: targets,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is ApiException ? e.message : e.toString(),
      );
    }
  }

  void setSelectedMealType(MealType type) {
    state = state.copyWith(selectedMealType: type);
  }

  Future<void> logMeal(MealLog meal) async {
    if (_residentId.isEmpty) return;
    ++_loadToken;
    final created = await _repository.logMeal(_residentId, meal);
    if (!mounted) return;
    state = state.copyWith(todayMeals: [created, ...state.todayMeals], clearError: true);
  }

  Future<FoodItem> addCustomFood(FoodItem food) async {
    ++_loadToken;
    final created = await _repository.addCustomFood(food);
    if (mounted) {
      state = state.copyWith(foodLibrary: [...state.foodLibrary, created], clearError: true);
    }
    return created;
  }
}

final mealTrackerProvider = StateNotifierProvider<MealTrackerNotifier, MealTrackerState>((ref) {
  final repo = ref.watch(mealRepositoryProvider);
  final residentId = ref.watch(activeResidentProvider.select((r) => r?.id)) ?? '';
  return MealTrackerNotifier(repository: repo, residentId: residentId);
});
