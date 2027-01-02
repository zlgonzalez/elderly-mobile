import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/memory_item.dart';
import '../../auth/auth_provider.dart';
import '../../family_portal/resident_provider.dart';
import '../../shared/widgets/kubo_authorized_image.dart';
import '../memory_box_provider.dart';

class AddMemorySheet extends ConsumerStatefulWidget {
  const AddMemorySheet({super.key});

  @override
  ConsumerState<AddMemorySheet> createState() => _AddMemorySheetState();
}

class _AddMemorySheetState extends ConsumerState<AddMemorySheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _urlController = TextEditingController();
  final _tagsController = TextEditingController();
  late final TextEditingController _sharedByController;

  MemoryFormat _selectedFormat = MemoryFormat.photo;
  DateTime _selectedDate = DateTime.now();
  String? _selectedThemeTag;

  static const List<({String label, String tag, IconData icon})> _presetThemes = [
    (label: 'Family', tag: '#family', icon: Icons.favorite_outline),
    (label: 'Garden', tag: '#garden', icon: Icons.local_florist_outlined),
    (label: 'Teaching', tag: '#career', icon: Icons.school_outlined),
    (label: 'Nature', tag: '#nature', icon: Icons.park_outlined),
    (label: 'Keepsakes', tag: '#keepsakes', icon: Icons.auto_stories_outlined),
  ];

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _sharedByController = TextEditingController(text: user?.fullName ?? 'Family Member');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _urlController.dispose();
    _tagsController.dispose();
    _sharedByController.dispose();
    super.dispose();
  }

  Future<void> _saveMemory() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final resident = ref.read(residentProvider);
    final rawTags = _tagsController.text.trim();
    final tags = rawTags.isEmpty
        ? <String>[]
        : rawTags
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .map((t) => t.startsWith('#') ? t : '#$t')
            .toList();

    String? mediaUrl = _urlController.text.trim();
    if (mediaUrl.isEmpty) {
      mediaUrl = null;
    }
    if (_selectedThemeTag != null && !tags.contains(_selectedThemeTag)) {
      tags.add(_selectedThemeTag!);
    }

    final memory = MemoryItem(
      id: 'mem_${DateTime.now().millisecondsSinceEpoch}',
      residentId: resident.id,
      format: _selectedFormat,
      title: _titleController.text.trim(),
      content: _contentController.text.trim().isEmpty ? null : _contentController.text.trim(),
      mediaUrl: mediaUrl,
      date: _selectedDate,
      sharedBy: _sharedByController.text.trim().isEmpty ? 'Family Member' : _sharedByController.text.trim(),
      tags: tags,
    );

    try {
      await ref.read(memoryBoxProvider.notifier).addMemory(memory);
      if (!mounted) return;
      Navigator.of(context).pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Memory "${memory.title}" added to Memory Box'),
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : 'Unable to add memory. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.allergyRed),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Add to Memory Box',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Format Selector Tabs
              Row(
                children: MemoryFormat.values.map((format) {
                  final isSelected = _selectedFormat == format;
                  IconData icon;
                  switch (format) {
                    case MemoryFormat.photo:
                      icon = Icons.photo_library_outlined;
                      break;
                    case MemoryFormat.story:
                      icon = Icons.auto_stories_outlined;
                      break;
                    case MemoryFormat.letter:
                      icon = Icons.mail_outline;
                      break;
                    case MemoryFormat.video:
                      icon = Icons.videocam_outlined;
                      break;
                  }

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () => setState(() => _selectedFormat = format),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected ? AppColors.surfaceVariant : AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? AppColors.primary : AppColors.borderLight,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                icon,
                                color: isSelected ? AppColors.primary : AppColors.textSecondary,
                                size: 22,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                format.displayName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? AppColors.primary : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Title Field
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title *',
                  hintText: 'e.g. Summer at the lake, 1978',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please enter a memory title';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Media / Content based on format
              if (_selectedFormat == MemoryFormat.photo || _selectedFormat == MemoryFormat.video) ...[
                Text(
                  'Choose a theme or paste a photo URL',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 68,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _presetThemes.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      final item = _presetThemes[idx];
                      final isSelected = _selectedThemeTag == item.tag;
                      return InkWell(
                        onTap: () {
                          setState(() {
                            _selectedThemeTag = isSelected ? null : item.tag;
                          });
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 84,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? AppColors.primary : AppColors.borderLight,
                              width: isSelected ? 2 : 1,
                            ),
                            color: isSelected
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : AppColors.surfaceVariant,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(item.icon, size: 22, color: AppColors.primary),
                              const SizedBox(height: 4),
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _urlController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Or paste a photo URL...',
                    prefixIcon: Icon(Icons.link),
                  ),
                ),
                if (_urlController.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: KuboAuthorizedImage(
                      url: _urlController.text.trim(),
                      height: 120,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_) => Container(
                        height: 80,
                        color: AppColors.surfaceVariant,
                        child: const Center(
                          child: Icon(Icons.image_outlined, color: AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ],

              // Content / Story text
              TextFormField(
                controller: _contentController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: _selectedFormat == MemoryFormat.letter ? 'Letter text *' : 'Description / Story',
                  hintText: 'Share details, feelings, or memories associated with this...',
                ),
              ),
              const SizedBox(height: 16),

              // Date and Shared By
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime(1920),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setState(() => _selectedDate = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Date',
                          prefixIcon: Icon(Icons.calendar_today, size: 18),
                        ),
                        child: Text(
                          '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _sharedByController,
                      decoration: const InputDecoration(
                        labelText: 'Shared by',
                        prefixIcon: Icon(Icons.person_outline, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Tags
              TextFormField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: 'Tags',
                  hintText: 'family, milestone, joy (comma-separated)',
                  prefixIcon: Icon(Icons.tag, size: 18),
                ),
              ),
              const SizedBox(height: 24),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _saveMemory,
                      icon: const Icon(Icons.check),
                      label: const Text('Save Memory'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
