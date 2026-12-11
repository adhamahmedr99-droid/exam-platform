import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'src/core.dart';
import 'teacher/auth.dart';
import 'teacher/home.dart';
import 'teacher/intro.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (details) => Directionality(
        textDirection: TextDirection.rtl,
        child: Material(
          color: const Color(0xFFFBF3E3),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline, size: 40, color: Color(0xFF2C211B)),
                const SizedBox(height: 10),
                const Text('حصلت مشكلة في عرض الشاشة دي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF2C211B))),
                const SizedBox(height: 6),
                const Text('ارجع للشاشة اللي قبلها وجرّب تاني. لو المشكلة اتكررت ابعتلنا الكود اللي تحت.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF2C211B))),
                const SizedBox(height: 8),
                Text('${details.exceptionAsString()}'.length > 200 ? '${details.exceptionAsString()}'.substring(0, 200) : details.exceptionAsString(), textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 10.5, color: Colors.black54)),
              ]),
            ),
          ),
        ),
      );
  await initSupabase();
  unawaited(pingInstallOnce('teacher')); // fire and forget: never blocks start
  await loadDarkMode();
  runApp(const TeacherApp());
}

class TeacherApp extends StatefulWidget {
  const TeacherApp({super.key});
  @override
  State<TeacherApp> createState() => _TeacherAppState();
}

class _TeacherAppState extends State<TeacherApp> {
  bool _loggedIn = false;
  bool _showIntro = false;

  @override
  void initState() {
    super.initState();
    _loggedIn = sb.auth.currentUser != null;
    SharedPreferences.getInstance().then((p) {
      final seen = p.getBool('medad.intro.seen') ?? false;
      final off = p.getBool('medad.intro.off') ?? false;
      if (mounted && !seen && !off) setState(() => _showIntro = true);
    });
    darkMode.addListener(_onDarkChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => checkForUpdate('teacher'));
    sb.auth.onAuthStateChange.listen((e) {
      final logged = e.session != null;
      if (logged) ensureTeacherProfile();
      if (mounted && logged != _loggedIn) setState(() => _loggedIn = logged);
    });
  }

  void _onDarkChanged() { if (mounted) setState(() {}); }

  @override
  void dispose() { darkMode.removeListener(_onDarkChanged); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مِداد',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      builder: (context, child) => AppFrame(child: child ?? const SizedBox()),
      theme: buildTheme(teacher: true),
      home: Stack(children: [
        _loggedIn ? const TeacherHome() : TeacherLoginPage(onLoggedIn: () => setState(() => _loggedIn = true)),
        if (_showIntro)
          Positioned.fill(
            child: BookIntroScreen(onDone: () {
              SharedPreferences.getInstance().then((p) => p.setBool('medad.intro.seen', true));
              if (mounted) setState(() => _showIntro = false);
            }),
          ),
      ]),
    );
  }
}

