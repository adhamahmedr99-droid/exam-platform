import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../src/core.dart';
import '../src/edu.dart';

/// The guardian page itself (a plain static page, no login).
const kGuardianUrl = 'https://adhamahmedr99-droid.github.io/exam-platform/guardian.html';

String guardianLink(String token) => '$kGuardianUrl?t=$token';

Future<void> openGuardianSheet(BuildContext context, Map student) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: kBg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: GuardianSheet(student: student),
    ),
  );
}

/// One guardian link per guardian, tied to one or more students.
/// The token is shown once, at creation or re-issue; only its hash is stored,
/// so a lost link is replaced, never recovered.
class GuardianSheet extends StatefulWidget {
  final Map student;
  const GuardianSheet({super.key, required this.student});
  @override
  State<GuardianSheet> createState() => _GuardianSheetState();
}

class _GuardianSheetState extends State<GuardianSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  List<Map> _guardians = [];
  bool _loading = true;
  bool _busy = false;
  String? _freshLink;
  String _freshName = '';
  String _freshPhone = '';
  String? _error;

  String get _studentId => widget.student['id'] as String;
  String get _studentName => (widget.student['name'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await sb
          .from('guardian_students')
          .select('guardian_id, guardians(id, name, phone, revoked_at, created_at, last_seen_at)')
          .eq('student_id', _studentId);
      final list = <Map>[];
      for (final r in (rows as List)) {
        final g = (r as Map)['guardians'];
        if (g is Map) list.add(Map<String, dynamic>.from(g));
      }
      list.sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
      if (mounted) setState(() { _guardians = list; _loading = false; });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, 'مش عارف أحمّل أولياء الأمور', err: true);
      }
    }
  }

  String _cleanPhone(String raw) {
    final p = normPhoneEg(raw);
    return p;
  }

  bool _validPhone(String p) => isValidEgMobile(p);

  Future<void> _create() async {
    final name = _name.text.trim();
    final phone = _cleanPhone(_phone.text);
    if (name.isEmpty) { setState(() => _error = 'اكتب اسم ولي الأمر'); return; }
    if (!_validPhone(phone)) { setState(() => _error = 'رقم الموبايل لازم يكون ١١ رقم ويبدأ بـ 01'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      // A guardian already known by this phone (a brother or sister) gets the
      // student added to the same link instead of a second guardian row.
      final existing = await sb.from('guardians').select('id, name').eq('phone', phone).limit(1);
      String? token;
      String gid;
      var displayName = name;
      if ((existing as List).isNotEmpty) {
        gid = (existing.first as Map)['id'] as String;
        displayName = ((existing.first as Map)['name'] ?? name).toString();
        final linked = await sb.rpc('link_guardian_student', params: {'p_guardian': gid, 'p_student': _studentId});
        if ((linked as Map)['ok'] != true) throw Exception('link failed');
        final rot = await sb.rpc('rotate_guardian_token', params: {'p_guardian': gid});
        if ((rot as Map)['ok'] != true) throw Exception('rotate failed');
        token = (rot)['token'] as String;
      } else {
        final res = await sb.rpc('create_guardian', params: {
          'p_name': name,
          'p_phone': phone,
          'p_student_ids': [_studentId],
        });
        final m = res as Map;
        if (m['ok'] != true) {
          setState(() { _busy = false; _error = m['error'] == 'missing_fields' ? 'الاسم والرقم مطلوبين' : 'مش عارف أعمل اللينك، جرب تاني'; });
          return;
        }
        gid = m['guardian_id'] as String;
        token = m['token'] as String;
      }
      await audit('guardian.link', entity: 'students', entityId: _studentId, details: {'guardian': gid});
      _name.clear();
      _phone.clear();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _freshLink = guardianLink(token!);
        _freshName = displayName;
        _freshPhone = phone;
      });
      await _load();
    } catch (_) {
      if (mounted) setState(() { _busy = false; _error = 'حصلت مشكلة، جرب تاني'; });
    }
  }

  Future<void> _rotate(Map g) async {
    setState(() => _busy = true);
    try {
      final res = await sb.rpc('rotate_guardian_token', params: {'p_guardian': g['id']});
      final m = res as Map;
      if (m['ok'] != true) throw Exception('rotate');
      await audit('guardian.rotate', entity: 'guardians', entityId: g['id'] as String);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _freshLink = guardianLink(m['token'] as String);
        _freshName = (g['name'] ?? '').toString();
        _freshPhone = _cleanPhone((g['phone'] ?? '').toString());
      });
      await _load();
    } catch (_) {
      if (mounted) { setState(() => _busy = false); toast(context, 'مش عارف أعمل لينك جديد', err: true); }
    }
  }

  Future<void> _revoke(Map g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تلغي لينك ولي الأمر؟'),
          content: Text('لينك "${g['name']}" هيقف على طول، وأول ما يفتحه مش هيشوف حاجة. '
              'تقدر تعمل له لينك جديد في أي وقت.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه، الغيه')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await sb.rpc('revoke_guardian', params: {'p_guardian': g['id']});
      if ((res as Map)['ok'] != true) throw Exception('revoke');
      await audit('guardian.revoke', entity: 'guardians', entityId: g['id'] as String);
      if (mounted) setState(() => _busy = false);
      await _load();
    } catch (_) {
      if (mounted) { setState(() => _busy = false); toast(context, 'مش عارف ألغي اللينك', err: true); }
    }
  }

  void _copy(String link) {
    Clipboard.setData(ClipboardData(text: link));
    toast(context, 'اللينك اتنسخ');
  }

  Future<void> _sendWhatsApp(String name, String phone, String link) async {
    final text = 'أهلًا $name، ده لينك متابعة $_studentName على مِداد. '
        'بتشوف فيه امتحاناته ونتايجه: $link';
    await launchUrl(waLink(phone, text), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(width: 42, height: 4,
                  decoration: BoxDecoration(color: kCream3, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 14),
            Row(children: [
              CircleAvatar(backgroundColor: kNavy.withOpacity(0.08),
                  child: Icon(Icons.family_restroom, color: kNavy, size: 20)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ولي الأمر', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                Text('متابعة $_studentName · لينك من غير تسجيل دخول',
                    style: TextStyle(fontSize: 12.5, color: kText3)),
              ])),
            ]),
            const SizedBox(height: 14),

            if (_freshLink != null) _freshLinkCard(),
            if (_freshLink != null) const SizedBox(height: 14),

            if (_loading)
              const Padding(padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
            else if (_guardians.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(12)),
                child: Text('مفيش ولي أمر مربوط بـ$_studentName لسه. '
                    'اكتب اسمه ورقمه تحت، وهايطلعلك لينك تبعتهوله.',
                    style: TextStyle(fontSize: 13, color: kText2, height: 1.5)),
              )
            else
              ..._guardians.map(_guardianCard),

            const SizedBox(height: 16),
            const Text('ضيف ولي أمر', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'اسم ولي الأمر', isDense: true),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رقم موبايل ولي الأمر', isDense: true, hintText: '01xxxxxxxxx'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: kDanger, fontSize: 12.5)),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _busy ? null : _create,
              icon: const Icon(Icons.link, size: 18),
              label: Text(_busy ? 'لحظة…' : 'اعمل لينك ولي الأمر'),
            ),
            const SizedBox(height: 8),
            Text('لو الرقم متسجل قبل كده (أخ أو أخت)، الطالب هيتربط بنفس اللينك وهايتعمل لينك جديد.',
                style: TextStyle(fontSize: 11.5, color: kText3, height: 1.4)),
          ]),
        ),
      ),
    );
  }

  Widget _freshLinkCard() {
    final link = _freshLink!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kNavy.withOpacity(0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.check_circle_outline, size: 18, color: kNavy),
          const SizedBox(width: 6),
          Expanded(child: Text('لينك ${_freshName.isEmpty ? 'ولي الأمر' : _freshName} جاهز',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
        ]),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(10)),
          child: SelectableText(link, textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11.5, height: 1.5)),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () => _copy(link),
            icon: const Icon(Icons.copy, size: 18), label: const Text('نسخ اللينك'))),
          const SizedBox(width: 8),
          Expanded(child: ElevatedButton.icon(
            onPressed: () => _sendWhatsApp(_freshName, _freshPhone, link),
            icon: const Icon(Icons.send, size: 18), label: const Text('واتساب'))),
        ]),
        const SizedBox(height: 8),
        Text('اللينك ده بيظهر مرة واحدة بس. لو ضاع، اعمل لينك جديد والقديم هيقف.',
            style: TextStyle(fontSize: 11.5, color: kText3, height: 1.4)),
      ]),
    );
  }

  Widget _guardianCard(Map g) {
    final revoked = g['revoked_at'] != null;
    final phone = displayPhone((g['phone'] ?? '').toString());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text((g['name'] ?? '').toString(),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: revoked ? kDangerBg : kCream2,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(revoked ? 'اللينك ملغي' : 'اللينك شغّال',
                  style: TextStyle(fontSize: 11, color: revoked ? kDanger : kText2)),
            ),
          ]),
          const SizedBox(height: 3),
          Text(phone, textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 12.5, color: kText2)),
          Row(children: [
            TextButton(
              onPressed: _busy ? null : () => _rotate(g),
              child: Text(revoked ? 'لينك جديد' : 'جدّد اللينك'),
            ),
            if (!revoked)
              TextButton(
                onPressed: _busy ? null : () => _revoke(g),
                child: Text('إلغاء', style: TextStyle(color: kDanger)),
              ),
          ]),
        ]),
      ),
    );
  }
}
