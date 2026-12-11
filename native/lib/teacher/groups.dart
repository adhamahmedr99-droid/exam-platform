import 'package:flutter/material.dart';
import '../src/core.dart';
import '../src/edu.dart';

/// Study groups = the classroom cards the teacher manages students from.
class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});
  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  List<Map> _groups = [];
  Map<String, int> _counts = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await Edu.load();
      final g = await sb.from('study_groups').select().order('created_at', ascending: false);
      final members = await sb.from('group_students').select('group_id');
      final counts = <String, int>{};
      for (final m in (members as List)) {
        final id = (m as Map)['group_id'] as String;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      if (mounted) {
        setState(() {
          _groups = (g as List).cast<Map>();
          _counts = counts;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, 'حصلت مشكلة في تحميل المجموعات', err: true);
      }
    }
  }

  Future<void> _edit({Map? group}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _GroupForm(group: group),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final active = _groups.where((g) => g['archived'] != true).toList();
    final archived = _groups.where((g) => g['archived'] == true).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الفصول والمجموعات')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(), icon: const Icon(Icons.group_add_outlined), label: const Text('فصل جديد')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  children: [
                    if (active.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 60),
                        child: Column(children: [
                          Icon(Icons.groups_outlined, size: 46, color: kText3),
                          const SizedBox(height: 12),
                          const Text('مفيش فصول لسه', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          const SizedBox(height: 6),
                          Text('اعمل فصل وحدد له الصف والمادة، وبعدها ضم إليه الطلبة.',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: kText3)),
                        ]),
                      ),
                    ...active.map((g) => _card(g)),
                    if (archived.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text('مؤرشفة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kText3)),
                      const SizedBox(height: 6),
                      ...archived.map((g) => _card(g)),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _card(Map g) {
    final n = _counts[g['id']] ?? 0;
    final gradeName = Edu.gradeName(g['grade_id'] as String?);
    final trackName = Edu.trackName(g['track_id'] as String?);
    final subjectName = Edu.subjectName(g['subject_id'] as String?);
    final parts = [gradeName, trackName, subjectName].where((x) => x.isNotEmpty).join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => GroupDetailPage(group: g))).then((_) => _load()),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text((g['name'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
              if (g['archived'] == true) warnChip('مؤرشف') else okChip('شغال'),
              IconButton(
                icon: const Icon(Icons.more_vert, size: 18),
                onPressed: () => _edit(group: g),
              ),
            ]),
            if (parts.isNotEmpty)
              Text(parts, style: TextStyle(fontSize: 12.5, color: kText2)),
            const SizedBox(height: 10),
            Row(children: [
              _stat('$n', n >= 3 && n <= 10 ? 'طلاب' : (n > 10 ? 'طالبًا' : 'طالب')),
              const SizedBox(width: 18),
              _stat((g['academic_year'] ?? '—').toString(), 'العام'),
              const Spacer(),
              Icon(Icons.chevron_left, color: kText3, size: 20),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _stat(String v, String l) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        Text(l, style: TextStyle(fontSize: 11.5, color: kText3)),
      ]);
}

class _GroupForm extends StatefulWidget {
  final Map? group;
  const _GroupForm({this.group});
  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  String? _gradeId;
  String? _trackId;
  String? _subjectId;
  String _year = '2026-2027';
  bool _archived = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.group;
    if (g != null) {
      _name.text = (g['name'] ?? '').toString();
      _desc.text = (g['description'] ?? '').toString();
      _gradeId = g['grade_id'] as String?;
      _trackId = g['track_id'] as String?;
      _subjectId = g['subject_id'] as String?;
      _year = (g['academic_year'] ?? '2026-2027').toString();
      _archived = g['archived'] == true;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اسم الفصل مطلوب.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    final uid = sb.auth.currentUser!.id;
    final body = {
      'name': _name.text.trim(),
      'grade_id': _gradeId,
      'track_id': _trackId,
      'subject_id': _subjectId,
      'academic_year': _year,
      'description': _desc.text.trim(),
      'archived': _archived,
      'updated_at': DateTime.now().toIso8601String(),
    };
    try {
      if (widget.group == null) {
        final r = await sb.from('study_groups').insert({...body, 'teacher_id': uid}).select();
        await audit('group.create', entity: 'study_groups', entityId: (r as List).first['id'] as String);
      } else {
        await sb.from('study_groups').update(body).eq('id', widget.group!['id']);
        await audit('group.update', entity: 'study_groups', entityId: widget.group!['id'] as String);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      setState(() { _saving = false; _error = 'مش عارف أحفظ الفصل، جرّب تاني.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = Edu.tracksFor(_gradeId);
    final subjects = Edu.subjectsFor(_gradeId, _trackId);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.group == null ? 'فصل جديد' : 'تعديل الفصل'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                      labelText: 'اسم الفصل *', hintText: 'مثال: تالتة إعدادي رياضيات - مجموعة الأحد')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _gradeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الصف الدراسي'),
                items: Edu.grades.map((g) => DropdownMenuItem(value: g.id, child: Text(g.nameAr))).toList(),
                onChanged: (v) => setState(() {
                  _gradeId = v;
                  if (!Edu.tracksFor(v).any((t) => t.id == _trackId)) _trackId = null;
                  _subjectId = null;
                }),
              ),
              if (tracks.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _trackId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الشعبة'),
                  items: tracks.map((t) => DropdownMenuItem(value: t.id, child: Text(t.nameAr))).toList(),
                  onChanged: (v) => setState(() { _trackId = v; _subjectId = null; }),
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _subjectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المادة'),
                items: subjects
                    .map((s) => DropdownMenuItem(
                        value: s['id'] as String,
                        child: Text('${s['name_ar']}${s['verified'] == true ? '' : ' (غير مؤكدة)'}')))
                    .toList(),
                onChanged: (v) => setState(() => _subjectId = v),
              ),
              if (_gradeId != null && subjects.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('مفيش مواد مسجلة للصف ده لسه. تتضاف من لوحة الإدارة.',
                      style: TextStyle(fontSize: 12, color: kText3)),
                ),
              const SizedBox(height: 10),
              TextField(controller: _desc, decoration: const InputDecoration(labelText: 'وصف اختياري')),
              SwitchListTile(
                value: _archived,
                onChanged: (v) => setState(() => _archived = v),
                title: const Text('أرشفة الفصل', style: TextStyle(fontSize: 14)),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
              if (_error != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kDangerBg, borderRadius: BorderRadius.circular(8)),
                  child: Text(_error!, style: TextStyle(fontSize: 12.5, color: kDanger)),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: _saving ? null : _save, child: const Text('حفظ')),
        ],
      ),
    );
  }
}


/// The two rows of numbers at the top of a class dashboard. Split out so the
/// layout can be rendered and checked on narrow screens.
class ClassSummaryBoxes extends StatelessWidget {
  final int members;
  final int withPhone;
  final int exams;
  final int publishedExams;
  final int? averagePct;
  final int completionPct;
  const ClassSummaryBoxes({
    super.key,
    required this.members,
    required this.withPhone,
    required this.exams,
    required this.publishedExams,
    required this.averagePct,
    required this.completionPct,
  });

  Widget _box(String v, String l) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 2),
          Text(l,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: kText3, height: 1.3)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(children: [
        Expanded(child: _box('$members', 'طالب في الفصل')),
        const SizedBox(width: 8),
        Expanded(child: _box('$withPhone', 'عندهم رقم واتساب')),
        const SizedBox(width: 8),
        Expanded(child: _box('${members - withPhone}', 'ناقصهم رقم')),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _box('$exams', 'امتحانات الفصل')),
        const SizedBox(width: 8),
        Expanded(child: _box(averagePct == null ? '—' : '$averagePct%', 'متوسط الدرجات')),
        const SizedBox(width: 8),
        Expanded(child: _box('$completionPct%', 'نسبة المشاركة')),
      ]),
    ]);
  }
}

/// Per-class dashboard: real numbers only, all from this class's own exams,
/// codes and submissions.
class GroupDetailPage extends StatefulWidget {
  final Map group;
  const GroupDetailPage({super.key, required this.group});
  @override
  State<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends State<GroupDetailPage> {
  List<Map> _members = [];
  List<Map> _exams = [];
  List<Map> _subs = [];
  final Map<String, num> _gsum = {};
  final Map<String, num> _essayMax = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final gid = widget.group['id'];
      final r = await sb
          .from('group_students')
          .select('student_id, students(id, name, phone, grade_id, active)')
          .eq('group_id', gid);
      final members = (r as List)
          .map((e) => (e as Map)['students'] as Map)
          .where((e) => e != null)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final exams = (await sb
              .from('exams')
              .select('id,title,published,pass_pct')
              .eq('group_id', gid)
              .order('created_at', ascending: false))
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final ids = exams.map((e) => e['id']).toList();
      var subs = <Map>[];
      _gsum.clear();
      _essayMax.clear();
      if (ids.isNotEmpty) {
        final all = await sb
            .from('submissions')
            .select('*, exam_sessions(code_id, codes(exam_id, student_id, student_name))');
        subs = all
            .where((s) => ids.contains(s['exam_sessions']?['codes']?['exam_id']))
            .map((s) => Map<String, dynamic>.from(s))
            .toList();
        final grades = await sb.from('essay_grades').select('submission_id, awarded');
        for (final g in grades) {
          final sid = g['submission_id'] as String;
          _gsum[sid] = (_gsum[sid] ?? 0) + ((g['awarded'] as num?) ?? 0);
        }
        final qs = await sb.from('questions').select('exam_id,type,points').inFilter('exam_id', ids);
        for (final q in qs) {
          if (q['type'] == 'essay') {
            final eid = q['exam_id'] as String;
            _essayMax[eid] = (_essayMax[eid] ?? 0) + ((q['points'] as num?) ?? 0);
          }
        }
      }
      if (mounted) {
        setState(() {
          _members = members;
          _exams = exams;
          _subs = subs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, 'حصلت مشكلة في تحميل طلبة الفصل', err: true);
      }
    }
  }

  num _pctOf(Map s, Map exam) {
    final t = ((s['auto_total'] as num?) ?? 0) + (_essayMax[exam['id']] ?? 0);
    if (t == 0) return 0;
    return (((s['auto_score'] as num?) ?? 0) + (_gsum[s['id']] ?? 0)) * 100 / t;
  }

  List<Map> _subsFor(Map exam) =>
      _subs.where((s) => s['exam_sessions']?['codes']?['exam_id'] == exam['id']).toList();

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final withPhone = _members.where((m) => (m['phone'] ?? '').toString().isNotEmpty).length;
    final pcts = <num>[];
    for (final e in _exams) {
      for (final s in _subsFor(e)) {
        pcts.add(_pctOf(s, e));
      }
    }
    final avg = pcts.isEmpty ? 0 : (pcts.fold<num>(0, (a, b) => a + b) / pcts.length).round();
    final submittedStudentIds = <String>{};
    final submittedNames = <String>{};
    for (final s in _subs) {
      final c = s['exam_sessions']?['codes'];
      final sid = c?['student_id']?.toString();
      if (sid != null && sid.isNotEmpty) submittedStudentIds.add(sid);
      final nm = c?['student_name']?.toString();
      if (nm != null && nm.isNotEmpty) submittedNames.add(nm);
    }

    bool didSubmit(Map m) {
      final id = m['id']?.toString() ?? '';
      final nm = (m['name'] ?? '').toString();
      return submittedStudentIds.contains(id) || submittedNames.contains(nm);
    }

    final notSubmitted = _members.where((m) => !didSubmit(m)).toList();
    final completion =
        _members.isEmpty ? 0 : ((_members.length - notSubmitted.length) * 100 / _members.length).round();
    final publishedExams = _exams.where((e) => e['published'] == true).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text((g['name'] ?? '').toString())),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ClassSummaryBoxes(
                      members: _members.length,
                      withPhone: withPhone,
                      exams: _exams.length,
                      publishedExams: publishedExams,
                      averagePct: pcts.isEmpty ? null : avg,
                      completionPct: completion,
                    ),
                    const SizedBox(height: 18),
                    Row(children: [
                      const Text('امتحانات الفصل', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const Spacer(),
                      Text('$publishedExams منشور من ${_exams.length}',
                          style: TextStyle(fontSize: 11.5, color: kText3)),
                    ]),
                    const SizedBox(height: 8),
                    if (_exams.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                            'مفيش امتحانات مربوطة بالفصل ده. أول ما تعمل امتحان وتختار الفصل هيظهر هنا.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5, color: kText3, height: 1.5)),
                      )
                    else
                      ..._exams.map((e) {
                        final rows = _subsFor(e);
                        final ps = rows.map((s) => _pctOf(s, e)).toList();
                        final eAvg = ps.isEmpty
                            ? null
                            : (ps.fold<num>(0, (a, b) => a + b) / ps.length).round();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(
                                  child: Text((e['title'] ?? '').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700, fontSize: 13.5)),
                                ),
                                const SizedBox(width: 6),
                                e['published'] == true ? okChip('منشور') : neutralChip('مسودة'),
                              ]),
                              const SizedBox(height: 4),
                              Text('سلّموا: ${rows.length} • متوسط: ${eAvg == null ? '—' : '$eAvg%'}',
                                  style: TextStyle(fontSize: 12, color: kText2)),
                            ]),
                          ),
                        );
                      }),
                    const SizedBox(height: 18),
                    Text('طلبة لم يسلّموا أي امتحان (${notSubmitted.length})',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 8),
                    if (notSubmitted.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text('كل طلبة الفصل سلّموا على الأقل امتحان واحد.',
                            style: TextStyle(fontSize: 12.5, color: kText3)),
                      )
                    else
                      ...notSubmitted.map((m) => Card(
                            margin: const EdgeInsets.only(bottom: 6),
                            child: ListTile(
                              dense: true,
                              title: Text((m['name'] ?? '').toString(),
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                              subtitle: Text(
                                  (m['phone'] ?? '').toString().isEmpty
                                      ? 'رقم ناقص'
                                      : displayPhone((m['phone'] ?? '').toString()),
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: (m['phone'] ?? '').toString().isEmpty
                                          ? kDanger
                                          : kText2)),
                            ),
                          )),
                    const SizedBox(height: 18),
                    const Text('طلبة الفصل', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 8),
                    if (_members.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 30),
                        child: Text('مفيش طلبة في الفصل ده. ضيفهم من صفحة الطلبة.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: kText3)),
                      )
                    else
                      ..._members.map((m) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              dense: true,
                              title: Text((m['name'] ?? '').toString(),
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                  (m['phone'] ?? '').toString().isEmpty
                                      ? 'رقم ناقص'
                                      : displayPhone((m['phone'] ?? '').toString()),
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: (m['phone'] ?? '').toString().isEmpty
                                          ? kDanger
                                          : kText2)),
                            ),
                          )),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _box(String v, String l) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 2),
          Text(l,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: kText3, height: 1.3)),
        ]),
      );
}
