import 'package:flutter/material.dart';
import '../src/core.dart';
import '../src/edu.dart';

/// Admin-only: manage the official subject list per grade and year.
/// Anything not confirmed against the ministry stays unverified and is labelled
/// as such everywhere it is shown.
class SubjectsAdminPage extends StatefulWidget {
  const SubjectsAdminPage({super.key});
  @override
  State<SubjectsAdminPage> createState() => _SubjectsAdminPageState();
}

class _SubjectsAdminPageState extends State<SubjectsAdminPage> {
  List<Map> _all = [];
  bool _loading = true;
  String? _gradeId;
  bool _onlyUnverified = false;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final me = await sb.from('profiles').select('is_admin').eq('id', sb.auth.currentUser!.id).maybeSingle();
      _isAdmin = (me?['is_admin'] ?? false) == true;
    } catch (_) {
      _isAdmin = false;
    }
    if (_isAdmin) await _load();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await Edu.load(force: true);
      final r = await sb.from('subjects').select().order('grade_id').order('ord');
      if (mounted) setState(() { _all = (r as List).cast<Map>(); _loading = false; });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, 'حصلت مشكلة في تحميل المواد', err: true);
      }
    }
  }

  List<Map> get _visible => _all.where((s) {
        if (_gradeId != null && s['grade_id'] != _gradeId) return false;
        if (_onlyUnverified && s['verified'] == true) return false;
        return true;
      }).toList();

  Future<void> _edit({Map? subject}) async {
    final name = TextEditingController(text: (subject?['name_ar'] ?? '').toString());
    final note = TextEditingController(text: (subject?['note'] ?? '').toString());
    final source = TextEditingController(text: (subject?['source_url'] ?? '').toString());
    String gradeId = (subject?['grade_id'] ?? _gradeId ?? 'p1') as String;
    String? trackId = subject?['track_id'] as String?;
    String kind = (subject?['kind'] ?? 'total') as String;
    bool verified = subject?['verified'] == true;
    bool active = subject?['active'] != false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(subject == null ? 'مادة جديدة' : 'تعديل المادة'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المادة *')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: gradeId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الصف'),
                    items: Edu.grades.map((g) => DropdownMenuItem(value: g.id, child: Text(g.nameAr))).toList(),
                    onChanged: (v) => setSt(() { gradeId = v ?? gradeId; trackId = null; }),
                  ),
                  if (Edu.tracksFor(gradeId).isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: trackId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'الشعبة (اتركها فاضية لكل الشعب)'),
                      items: Edu.tracksFor(gradeId)
                          .map((t) => DropdownMenuItem(value: t.id, child: Text(t.nameAr)))
                          .toList(),
                      onChanged: (v) => setSt(() => trackId = v),
                    ),
                  ],
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: kind,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'نوع المادة'),
                    items: const [
                      DropdownMenuItem(value: 'total', child: Text('تضاف للمجموع')),
                      DropdownMenuItem(value: 'pass', child: Text('نجاح ورسوب فقط')),
                      DropdownMenuItem(value: 'activity', child: Text('نشاط')),
                    ],
                    onChanged: (v) => setSt(() => kind = v ?? kind),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: source, decoration: const InputDecoration(labelText: 'رابط المصدر الرسمي')),
                  const SizedBox(height: 10),
                  TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة داخلية')),
                  SwitchListTile(
                    value: verified,
                    onChanged: (v) => setSt(() => verified = v),
                    title: const Text('مؤكدة من المصدر الرسمي', style: TextStyle(fontSize: 14)),
                    subtitle: const Text('لو مش مؤكدة هتظهر معلَّمة إنها غير مؤكدة', style: TextStyle(fontSize: 11.5)),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                  SwitchListTile(
                    value: active,
                    onChanged: (v) => setSt(() => active = v),
                    title: const Text('مفعّلة', style: TextStyle(fontSize: 14)),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              ElevatedButton(
                onPressed: () async {
                  if (name.text.trim().isEmpty) return;
                  final body = {
                    'grade_id': gradeId,
                    'track_id': trackId,
                    'name_ar': name.text.trim(),
                    'kind': kind,
                    'verified': verified,
                    'active': active,
                    'source_url': source.text.trim().isEmpty ? null : source.text.trim(),
                    'note': note.text.trim(),
                    'academic_year': '2026-2027',
                  };
                  try {
                    if (subject == null) {
                      final r = await sb.from('subjects').insert(body).select();
                      await audit('subject.create', entity: 'subjects', entityId: (r as List).first['id'] as String);
                    } else {
                      await sb.from('subjects').update(body).eq('id', subject['id']);
                      await audit('subject.update', entity: 'subjects', entityId: subject['id'] as String);
                    }
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (_) {
                    if (mounted) toast(context, 'مش عارف أحفظ المادة', err: true);
                  }
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _toggleVerified(Map s) async {
    try {
      await sb.from('subjects').update({'verified': !(s['verified'] == true)}).eq('id', s['id']);
      await audit('subject.verify', entity: 'subjects', entityId: s['id'] as String,
          details: {'verified': !(s['verified'] == true)});
      _load();
    } catch (_) {
      if (mounted) toast(context, 'مش عارف أعدّل حالة التأكيد', err: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: Center(child: CircularProgressIndicator())));
    }
    if (!_isAdmin) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('إدارة المواد')),
          body: Center(child: Text('الصفحة دي للإدارة بس.', style: TextStyle(color: kText3))),
        ),
      );
    }
    final list = _visible;
    final unverified = _all.where((s) => s['verified'] != true).length;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('إدارة المواد الرسمية')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('مادة جديدة')),
        body: Column(children: [
          if (unverified > 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: kWarnBg, borderRadius: BorderRadius.circular(10)),
              child: Text('$unverified مادة لسه غير مؤكدة من مصدر رسمي. متظهرش لأي مدرس أو طالب على إنها رسمية.',
                  style: TextStyle(fontSize: 12.5, color: kWarn)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _gradeId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'فلتر الصف', isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('كل الصفوف')),
                    ...Edu.grades.map((g) => DropdownMenuItem(value: g.id, child: Text(g.nameAr))),
                  ],
                  onChanged: (v) => setState(() => _gradeId = v),
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: const Text('غير المؤكدة بس', style: TextStyle(fontSize: 12.5)),
                selected: _onlyUnverified,
                onSelected: (v) => setState(() => _onlyUnverified = v),
              ),
            ]),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text('مفيش مواد مطابقة', style: TextStyle(color: kText3)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final s = list[i];
                      final grade = Edu.gradeName(s['grade_id'] as String?);
                      final track = Edu.trackName(s['track_id'] as String?);
                      final kind = s['kind'] == 'pass' ? 'نجاح ورسوب' : (s['kind'] == 'activity' ? 'نشاط' : 'مجموع');
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onTap: () => _edit(subject: s),
                          title: Text((s['name_ar'] ?? '').toString(),
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                          subtitle: Text([grade, track, kind].where((x) => x.isNotEmpty).join(' · '),
                              style: TextStyle(fontSize: 12, color: kText3)),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (s['verified'] == true) okChip('مؤكدة') else warnChip('غير مؤكدة'),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: s['verified'] == true ? 'إلغاء التأكيد' : 'تأكيد',
                              icon: Icon(s['verified'] == true ? Icons.verified_outlined : Icons.verified,
                                  size: 20, color: s['verified'] == true ? kOk : kText3),
                              onPressed: () => _toggleVerified(s),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
