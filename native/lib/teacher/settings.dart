import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../src/core.dart';
import '../src/badges.dart';
import '../src/governorates.dart';
import '../admin/subjects.dart';
import 'badges_admin.dart';
import 'intro.dart';
import 'subscription.dart';
import 'approvals.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});
  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _duration = TextEditingController();
  final _pass = TextEditingController();
  bool _loading = true, _busy = false;
  bool _approver = false;
  String? _badge;
  String? _gov;
  bool _introOn = true;

  @override
  void initState() {
    super.initState();
    _load();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _introOn = !(p.getBool('medad.intro.off') ?? false));
    });
  }

  Future<void> _load() async {
    amIApprover().then((v) { if (mounted) setState(() => _approver = v); });
    myBadge().then((v) { if (mounted) setState(() => _badge = v); });
    try {
      final uid = sb.auth.currentUser!.id;
      final p = await sb.from('profiles').select().eq('id', uid).maybeSingle();
      if (mounted) setState(() {
        _name.text = p?['display_name'] ?? '';
        _phone.text = p?['phone'] ?? '';
        final g = (p?['governorate'] ?? '').toString();
        _gov = g.isEmpty ? null : g;
        _duration.text = '${p?['default_duration'] ?? 15}';
        _pass.text = '${p?['default_pass_pct'] ?? 50}';
        _loading = false;
      });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final uid = sb.auth.currentUser!.id;
      await sb.from('profiles').upsert({
        'id': uid, 'display_name': _name.text.trim(), 'phone': _phone.text.trim(),
        'governorate': _gov,
        'default_duration': int.tryParse(_duration.text) ?? 15,
        'default_pass_pct': int.tryParse(_pass.text) ?? 50,
      });
      if (mounted) toast(context, 'اتحفظ');
    } catch (_) { if (mounted) toast(context, 'حصلت مشكلة', err: true); }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const Text('الملف الشخصي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      if (_badge != null) ...[const SizedBox(width: 6), VerifiedBadge(kind: _badge!, size: 19)],
                    ]),
                    const SizedBox(height: 12),
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسمك (بيظهر للطلبة)')),
                    const SizedBox(height: 12),
                    TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, textAlign: TextAlign.left,
                        decoration: const InputDecoration(labelText: 'رقم الواتساب بتاعك')),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _gov,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'المحافظة (اختياري)'),
                      hint: const Text('اختار محافظتك'),
                      items: kGovernorates
                          .map((g) => DropdownMenuItem<String>(value: g, child: Text(g)))
                          .toList(),
                      onChanged: (v) => setState(() => _gov = v),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: TextField(controller: _duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة افتراضية (دقيقة)'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: _pass, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'نجاح افتراضي %'))),
                    ]),
                    const SizedBox(height: 16),
                    BusyBtn(label: 'حفظ', busy: _busy, onTap: _save, icon: Icons.check),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_outlined),
                  title: const Text('إدارة المواد الرسمية'),
                  subtitle: const Text('إضافة مادة أو تأكيدها من المصدر الرسمي'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SubjectsAdminPage())),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: SwitchListTile(
                  secondary: Icon(kDark ? Icons.dark_mode : Icons.dark_mode_outlined),
                  title: const Text('الوضع الليلي'),
                  subtitle: const Text('بيغيّر كل الشاشات فورًا ويفضل محفوظ'),
                  value: kDark,
                  activeColor: kTeal,
                  onChanged: (v) async {
                    await setDarkMode(v);
                    if (mounted) setState(() {});
                  },
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.menu_book_outlined),
                    title: const Text('مقدمة الكتاب عند الفتح'),
                    subtitle: const Text('بتظهر مرة أول ما يتثبت التطبيق، وتقدر تشغّلها تاني من تحت'),
                    value: _introOn,
                    activeColor: kNavy,
                    onChanged: (v) async {
                      setState(() => _introOn = v);
                      final p = await SharedPreferences.getInstance();
                      await p.setBool('medad.intro.off', !v);
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.replay),
                    title: const Text('شغّل المقدمة'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookIntroScreen(onDone: () => Navigator.pop(context)))),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.card_membership_outlined),
                    title: const Text('الاشتراك'),
                    subtitle: const Text('الباقة، فودافون كاش، ورقم العملية'),
                    onTap: () => openSubscription(context),
                  ),
                  if (_approver) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.fact_check_outlined),
                      title: const Text('الموافقات'),
                      subtitle: const Text('تحويلات فودافون كاش المستنية'),
                      onTap: () => openApprovals(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.verified_user_outlined),
                      title: const Text('العلامة الزرقاء للمدرسين'),
                      subtitle: const Text('امنحها لمدرس أو اسحبها منه'),
                      onTap: () => openBadgeAdmin(context),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 8),
              Card(
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: const Text('تغيير كلمة السر'),
                    subtitle: const Text('هيتبعت لينك إعادة التعيين على إيميلك'),
                    onTap: () async {
                      final email = sb.auth.currentUser?.email;
                      if (email == null) return;
                      try {
                        await sb.auth.resetPasswordForEmail(email);
                        if (context.mounted) toast(context, 'بعنالك لينك إعادة تعيين كلمة السر على إيميلك');
                      } catch (_) { if (context.mounted) toast(context, 'حصلت مشكلة', err: true); }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('عن مِداد'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPage(teacher: true))),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.red),
                    title: const Text('تسجيل الخروج', style: TextStyle(color: Colors.red)),
                    onTap: () async { await sb.auth.signOut(); },
                  ),
                ]),
              ),
            ]),
    );
  }
}

