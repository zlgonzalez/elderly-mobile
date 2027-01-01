import 'package:flutter/material.dart';

/// Root navigator key shared by GoRouter and global dialogs (e.g., inactivity warning,
/// batch regimen completion preview sheets).
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// Root ScaffoldMessenger key for showing global snackbars (e.g., batch job completion).
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
