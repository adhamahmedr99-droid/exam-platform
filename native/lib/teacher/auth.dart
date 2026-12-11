import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../src/core.dart';

class TeacherLoginPage extends StatefulWidget {
  final VoidCallback onLoggedIn;
  const TeacherLoginPage({super.key, required this.onLoggedIn});
  @override
  State<TeacherLoginPage> createState() => _TeacherLoginPageState();
}

class _TeacherLoginPageState extends State<TeacherLoginPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _signupMode = false;

  Future<void> _submit() async {
    final email = _email.text.trim(), pass = _pass.text;
    if (email.isEmpty || pass.isEmpty) { toast(context, 'اكتب الإيميل وكلمة السر', err: true); return; }
    setState(() => _busy = true);
    try {
      if (_signupMode) {
        await sb.auth.signUp(email: email, password: pass);
        if (mounted) toast(context, 'الحساب اتعمل. سجّل دخول دلوقتي بنفس الإيميل وكلمة السر.');
        setState(() => _signupMode = false);
      } else {
        await sb.auth.signInWithPassword(email: email, password: pass);
        widget.onLoggedIn();
      }
    } on AuthException catch (e) {
      if (mounted) toast(context, (e.statusCode == '429' || e.message.toLowerCase().contains('rate limit')) ? 'محاولات كتير. استنى شوية وجرّب تاني.' : (_signupMode ? 'مشكلة في إنشاء الحساب: ${e.message}' : 'الإيميل أو كلمة السر مش مظبوطين'), err: true);
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة، جرب تاني', err: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _google() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // redirectTo must stay the bare deep link: the SDK appends
      // '#access_token=...' to it, and a second '#' would swallow the session.
      await sb.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'medad://login-callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
        queryParams: const {'prompt': 'select_account'},
      );
      // Result arrives via the deep link; main_teacher's auth-state listener
      // flips to the home screen.
    } on AuthException {
      if (mounted) toast(context, 'مش قادرين نفتح تسجيل جوجل دلوقتي. جرّب بالإيميل وكلمة السر، أو جرّب تاني بعد شوية.', err: true);
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة، جرب تاني', err: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (email.isEmpty) { toast(context, 'اكتب إيميلك الأول وبعدين دوس نسيت كلمة السر', err: true); return; }
    setState(() => _busy = true);
    try {
      await sb.auth.resetPasswordForEmail(email);
      if (mounted) toast(context, 'بعنالك لينك إعادة تعيين كلمة السر على إيميلك');
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة، جرب تاني', err: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            const FadeSlideIn(child: BrandHeader()),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: FadeSlideIn(
                delayMs: 150,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(_signupMode ? 'حساب مدرس جديد' : 'دخول المدرس',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                        _signupMode
                            ? 'اعمل حسابك وابدأ امتحاناتك في دقايق. الحساب الجديد بيدخل على طول من غير تأكيد إيميل.'
                            : 'امتحاناتك وطلبتك ونتايجهم في مكان واحد. سجّل دخولك بحسابك.',
                        style: TextStyle(color: kText2, fontSize: 13.5, height: 1.6),
                      ),
                      const SizedBox(height: 18),
                      OutlinedButton(
                        onPressed: _busy ? null : _google,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          side: const BorderSide(color: Color(0xFFD8CCC2)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          backgroundColor: kCream,
                        ),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          SizedBox(width: 20, height: 20, child: CustomPaint(painter: GoogleG())),
                          const SizedBox(width: 10),
                          Text('المتابعة باستخدام Google', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kNavy)),
                        ]),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Row(children: [
                          Expanded(child: Divider(color: Color(0xFFE3D9CF))),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Text('أو بالإيميل', style: TextStyle(fontSize: 12.5, color: kText2)),
                          ),
                          Expanded(child: Divider(color: Color(0xFFE3D9CF))),
                        ]),
                      ),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        decoration: InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.mail_outline, color: kText2, size: 20)),
                      ),
                      const SizedBox(height: 12),
                      PwField(controller: _pass, action: TextInputAction.done, onSubmit: (_) => _submit()),
                      const SizedBox(height: 18),
                      BusyBtn(label: _signupMode ? 'إنشاء الحساب' : 'دخول', busy: _busy, onTap: _submit),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        TextButton(onPressed: _busy ? null : _forgot, child: const Text('نسيت كلمة السر؟', style: TextStyle(fontSize: 13))),
                        TextButton(
                          onPressed: _busy ? null : () => setState(() => _signupMode = !_signupMode),
                          child: Text(_signupMode ? 'عندك حساب؟ دخول' : 'حساب جديد', style: const TextStyle(fontSize: 13)),
                        ),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The four-colour Google "G", drawn so no image asset is needed.
class GoogleG extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.18;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    Paint p(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    const d = math.pi / 180;
    canvas.drawArc(rect, -180 * d, 120 * d, false, p(const Color(0xFFEA4335))); // red, top-left
    canvas.drawArc(rect, -60 * d, 90 * d, false, p(const Color(0xFF4285F4))); // blue, right
    canvas.drawArc(rect, 30 * d, 60 * d, false, p(const Color(0xFF34A853))); // green, bottom-right
    canvas.drawArc(rect, 90 * d, 90 * d, false, p(const Color(0xFFFBBC05))); // yellow, bottom-left
    // The horizontal bar of the G.
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final cy = size.height / 2;
    canvas.drawRect(Rect.fromLTRB(size.width * 0.52, cy - stroke / 2, size.width - stroke * 0.1, cy + stroke / 2), barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
