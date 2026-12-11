import 'dart:async';
import 'package:flutter/material.dart';
import 'src/core.dart';
import 'student/landing.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initSupabase();
  unawaited(pingInstallOnce('student')); // fire and forget: never blocks start
  await loadDarkMode();
  runApp(const StudentApp());
}

class StudentApp extends StatefulWidget {
  const StudentApp({super.key});
  @override
  State<StudentApp> createState() => _StudentAppState();
}

class _StudentAppState extends State<StudentApp> {
  @override
  void initState() {
    super.initState();
    darkMode.addListener(_onDarkChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => checkForUpdate('student'));
  }

  void _onDarkChanged() { if (mounted) setState(() {}); }

  @override
  void dispose() { darkMode.removeListener(_onDarkChanged); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مِداد للطالب',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      builder: (context, child) => AppFrame(child: child ?? const SizedBox()),
      theme: buildTheme(),
      home: const StudentLanding(),
    );
  }
}

