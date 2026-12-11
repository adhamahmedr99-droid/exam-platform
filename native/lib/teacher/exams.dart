import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../src/core.dart';
import '../src/edu.dart';
import 'paywall.dart';
import 'tracking.dart';

class ExamsTab extends StatefulWidget {
  const ExamsTab({super.key});
  @override
  State<ExamsTab> createState() => _ExamsTabState();
}

class _ExamsTabState extends State<ExamsTab> {
  List _exams = [];
  Map<String, int> _qCounts = {};
  Map<String, int> _cCounts = {};
  bool _loading = true;
  bool _deleting = false;
  String _filter = 'all'; // all | published | draft
  bool _selecting = false;
  final Set<String> _selected = {};

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final uid = sb.auth.currentUser!.id;
      final rows = await sb.from('exams').select().eq('teacher_id', uid).order('created_at', ascending: false);
      final ids = (rows as List).map((e) => '${e['id']}').toList();
      final qc = <String, int>{};
      final cc = <String, int>{};
      if (ids.isNotEmpty) {
        try {
          final qs = await sb.from('questions').select('exam_id').inFilter('exam_id', ids);
          for (final q in qs as List) { final k = '${q['exam_id']}'; qc[k] = (qc[k] ?? 0) + 1; }
          final cs = await sb.from('codes').select('exam_id').inFilter('exam_id', ids);
          for (final c in cs as List) { final k = '${c['exam_id']}'; cc[k] = (cc[k] ?? 0) + 1; }
        } catch (_) {/* counts are decorative */}
      }
      if (mounted) setState(() { _exams = rows; _qCounts = qc; _cCounts = cc; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  static bool _archived(dynamic e) => ((e as Map)['status'] ?? '') == 'archived';
  List<Map> get _active => _exams.where((e) => !_archived(e)).map((e) => e as Map).toList();
  List<Map> get _visible => _filter == 'archived'
      ? _exams.where(_archived).map((e) => e as Map).toList()
      : _active.where((e) => _filter == 'all' || (_filter == 'published') == (e['published'] == true)).toList();

  Future<void> _create() async {
    final made = await Navigator.push(context, MaterialPageRoute(builder: (_) => const ExamFormPage()));
    if (made != null && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ExamDetailPage(exam: made))).then((_) => _load());
    }
  }

  // Single or batch delete. Same delete per id (RLS teacher policy), DB cascades
  // questions, codes, sessions, answers, submissions and essay grades.
  Future<void> _deleteExams(List<Map> exams) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: kCream,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: kDangerBg, borderRadius: BorderRadius.circular(13)),
                child: Icon(Icons.delete_outline_rounded, color: kDanger),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(
                exams.length == 1 ? 'احذف «${exams.first['title']}»؟' : 'احذف ${exams.length} امتحانات؟',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              )),
            ]),
            if (exams.length > 1) ...[
              const SizedBox(height: 10),
              for (final e in exams.take(5))
                Padding(padding: EdgeInsets.only(top: 3), child: Text('• ${e['title']}', style: TextStyle(fontSize: 13.5, color: kText2))),
              if (exams.length > 5)
                Padding(padding: EdgeInsets.only(top: 3), child: Text('… و ${exams.length - 5} كمان', style: TextStyle(fontSize: 13.5, color: kText2))),
            ],
            const SizedBox(height: 12),
            Text(
              'الحذف نهائي ومش بيتراجع. الامتحان وأكواده ونتايج طلبته وأي محاولات لسه شغالة هتمسح كلها للأبد.',
              style: TextStyle(fontSize: 13.5, color: kText2, height: 1.7),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: kDanger, foregroundColor: kCream),
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: Text(exams.length == 1 ? 'احذف الامتحان' : 'احذف المحدد (${exams.length})'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('رجوع', style: TextStyle(color: kText2))),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      final ids = exams.map((e) => '${e['id']}').toList();
      await sb.from('exams').delete().inFilter('id', ids);
      if (mounted) {
        toast(context, exams.length == 1 ? 'الامتحان اتمسح' : 'اتمسح ${exams.length} امتحانات');
        setState(() { _selecting = false; _selected.clear(); });
      }
      await _load();
    } catch (_) {
      if (mounted) toast(context, 'المسح ما تمش. جرّب تاني.', err: true);
    }
    if (mounted) setState(() => _deleting = false);
  }

  @override
  Widget build(BuildContext context) {
    final pubCount = _active.where((e) => e['published'] == true).length;
    return Scaffold(
      floatingActionButton: _selecting
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 86),
              child: FloatingActionButton.extended(
                onPressed: _create, backgroundColor: kNavy, foregroundColor: kCream,
                icon: const Icon(Icons.add), label: const Text('امتحان جديد'),
              ),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: kRoseDeep,
        child: _loading
            ? ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
                const MedadHeader(title: 'الامتحانات'),
                for (var i = 0; i < 3; i++)
                  Container(height: 118, margin: const EdgeInsets.only(top: 10), decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(26))),
              ])
            : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
                const MedadHeader(title: 'الامتحانات'),
                if (_selecting) ...[
                  Row(children: [
                    Text('${_visible.length} امتحان', style: TextStyle(fontSize: 13, color: kText2)),
                    const Spacer(),
                    TextButton(onPressed: () => setState(() => _selected..clear()..addAll(_visible.map((e) => '${e['id']}'))), child: const Text('تحديد الكل', style: TextStyle(fontSize: 13))),
                    TextButton(onPressed: () => setState(() { _selecting = false; _selected.clear(); }), child: Text('إلغاء', style: TextStyle(fontSize: 13, color: kText2))),
                  ]),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: kDanger, foregroundColor: kCream, minimumSize: const Size.fromHeight(48)),
                    onPressed: _selected.isEmpty || _deleting ? null : () => _deleteExams(_exams.where((e) => _selected.contains('${e['id']}')).map((e) => e as Map).toList()),
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    label: Text('حذف المحدد (${_selected.length})'),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(16)),
                    child: Text('دوس على أي امتحان تختاره، وبعدين «حذف المحدد». الحذف نهائي وهيمسح الأكواد والنتايج المرتبطة بيه.', style: TextStyle(fontSize: 13, color: kText2, height: 1.6)),
                  ),
                ] else ...[
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    _filterChip('all', 'الكل', _active.length),
                    _filterChip('published', 'منشورة', pubCount),
                    _filterChip('draft', 'مسودات', _active.length - pubCount),
                    if (_exams.any(_archived))
                      _filterChip('archived', 'مؤرشفة', _exams.where(_archived).length),
                    if (_exams.isNotEmpty)
                      TextButton(onPressed: () => setState(() => _selecting = true), child: const Text('تحديد', style: TextStyle(fontSize: 13))),
                  ]),
                ],
                const SizedBox(height: 10),
                if (_visible.isEmpty)
                  EmptyState(
                    icon: Icons.assignment_outlined,
                    title: _exams.isEmpty ? 'مفيش امتحانات لسه' : 'مفيش امتحانات هنا',
                    line: _exams.isEmpty ? 'دوس "امتحان جديد" وابدأ أول امتحان.' : 'جرّب فلتر تاني.',
                  )
                else
                  ..._visible.map(_examCard),
              ]),
      ),
    );
  }

  Widget _filterChip(String key, String label, int n) {
    final sel = _filter == key;
    return GestureDetector(
      onTap: () => setState(() => _filter = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? kNavy : kCream,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: sel ? kNavy : kHairline),
        ),
        child: Text('$label ($n)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sel ? kCream : kText1)),
      ),
    );
  }

  Widget _examCard(Map e) {
    final published = e['published'] == true;
    final id = '${e['id']}';
    final sel = _selected.contains(id);
    return Card(
      color: _selecting && sel ? const Color(0xFFFBEDEA) : null,
      shape: _selecting && sel
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: kRose, width: 1.5))
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: _deleting ? null : () {
          if (_selecting) {
            setState(() { sel ? _selected.remove(id) : _selected.add(id); });
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => ExamDetailPage(exam: e))).then((_) => _load());
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(e['title'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              published ? okChip('منشور') : neutralChip('مسودة'),
              if (_selecting) ...[
                const SizedBox(width: 8),
                Container(
                  width: 26, height: 26,
                  decoration: BoxDecoration(
                    color: sel ? kDanger : kCream,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: sel ? kDanger : kText3, width: 1.5),
                  ),
                  child: sel ? Icon(Icons.check_rounded, size: 17, color: kCream) : null,
                ),
              ],
            ]),
            const SizedBox(height: 6),
            Text('${e['subject'] ?? ''} · ${e['grade'] ?? ''}', style: TextStyle(fontSize: 13, color: kText2)),
            const SizedBox(height: 2),
            Text('${_qCounts[id] ?? 0} سؤال · ${e['duration_min']} دقيقة · ${_cCounts[id] ?? 0} كود', style: TextStyle(fontSize: 13, color: kText2)),
            if (!_selecting) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 8, children: [
                _cardAction('تعديل', Icons.edit_outlined, kCream2, kText1, () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => ExamFormPage(exam: e))).then((v) { if (v != null) _load(); });
                }),
                _cardAction('الأكواد', Icons.key_outlined, kCream2, kText1, () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => ExamDetailPage(exam: e))).then((_) => _load());
                }),
                _cardAction('متابعة', Icons.visibility_outlined, kBlush, kRoseDeep, () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => TrackingPage(initialExamId: id)));
                }),
                _cardAction('حذف', Icons.delete_outline_rounded, kDangerBg, kDanger, () => _deleteExams([e])),
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _cardAction(String label, IconData icon, Color bg, Color fg, VoidCallback onTap) {
    return GestureDetector(
      onTap: _deleting ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg)),
        ]),
      ),
    );
  }
}

// ---------- Exam create/edit form ----------
class ExamFormPage extends StatefulWidget {
  final Map? exam;
  const ExamFormPage({super.key, this.exam});
  @override
  State<ExamFormPage> createState() => _ExamFormPageState();
}

class _ExamFormPageState extends State<ExamFormPage> {
  final _title = TextEditingController();
  final _subject = TextEditingController();
  final _grade = TextEditingController();
  final _desc = TextEditingController();
  final _duration = TextEditingController(text: '15');
  final _pass = TextEditingController(text: '50');
  bool _shuffleQ = true, _shuffleC = true, _showResult = true, _published = false;
  bool _busy = false;
  String? _gradeId, _trackId, _groupId;
  String? _subjectId;
  int _attempts = 1;
  DateTime? _startAt, _endAt;
  final _motivation = TextEditingController();
  List<Map> _groups = [];

  @override
  void initState() {
    super.initState();
    _loadGroups();
    Edu.load().then((_) { if (mounted) setState(() {}); });
    final e = widget.exam;
    if (e != null) {
      _gradeId = e['grade_id'] as String?;
      _trackId = e['track_id'] as String?;
      _subjectId = e['subject_id'] as String?;
      _groupId = e['group_id'] as String?;
      _attempts = (e['attempts_allowed'] ?? 1) as int;
      _motivation.text = (e['motivation'] ?? '').toString();
      _startAt = DateTime.tryParse((e['start_at'] ?? '').toString())?.toLocal();
      _endAt = DateTime.tryParse((e['end_at'] ?? '').toString())?.toLocal();
      _title.text = e['title'] ?? ''; _subject.text = e['subject'] ?? ''; _grade.text = e['grade'] ?? '';
      _desc.text = e['description'] ?? ''; _duration.text = '${e['duration_min'] ?? 15}'; _pass.text = '${e['pass_pct'] ?? 50}';
      _shuffleQ = e['shuffle_q'] ?? true; _shuffleC = e['shuffle_c'] ?? true;
      _showResult = e['show_result'] ?? true; _published = e['published'] ?? false;
    }
  }

  Future<void> _loadGroups() async {
    try {
      final g = await sb.from('study_groups').select('id, name, grade_id').eq('archived', false).order('created_at');
      if (mounted) setState(() => _groups = (g as List).cast<Map>());
    } catch (_) {}
  }

  Future<void> _pickWindow(bool isStart) async {
    final base = (isStart ? _startAt : _endAt) ?? DateTime.now().add(const Duration(hours: 1));
    final d = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      locale: const Locale('ar'),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (t == null || !mounted) return;
    final v = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    setState(() {
      if (isStart) {
        _startAt = v;
      } else {
        _endAt = v;
      }
    });
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) { toast(context, 'اكتب عنوان الامتحان', err: true); return; }
    setState(() => _busy = true);
    final row = {
      'title': _title.text.trim(), 'subject': _subject.text.trim(), 'grade': _grade.text.trim(),
      'description': _desc.text.trim(),
      'duration_min': int.tryParse(_duration.text) ?? 15,
      'pass_pct': int.tryParse(_pass.text) ?? 50,
      'shuffle_q': _shuffleQ, 'shuffle_c': _shuffleC, 'show_result': _showResult, 'published': _published,
      'grade_id': _gradeId, 'track_id': _trackId, 'subject_id': _subjectId, 'group_id': _groupId,
      'attempts_allowed': _attempts, 'motivation': _motivation.text.trim(),
      'start_at': _startAt?.toUtc().toIso8601String(),
      'end_at': _endAt?.toUtc().toIso8601String(),
      'subject': Edu.subjectName(_subjectId).isEmpty ? _subject.text.trim() : Edu.subjectName(_subjectId),
      'grade': Edu.gradeName(_gradeId).isEmpty ? _grade.text.trim() : Edu.gradeName(_gradeId),
    };
    try {
      Map saved;
      if (widget.exam == null) {
        row['teacher_id'] = sb.auth.currentUser!.id;
        saved = await sb.from('exams').insert(row).select().single();
      } else {
        saved = await sb.from('exams').update(row).eq('id', widget.exam!['id']).select().single();
      }
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) { setState(() => _busy = false); handleDbFailure(context, e, fallbackMessage: 'حصلت مشكلة في الحفظ'); }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.exam == null ? 'امتحان جديد' : 'تعديل الامتحان')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان الامتحان *')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _gradeId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الصف الدراسي'),
            items: Edu.grades.map((g) => DropdownMenuItem(value: g.id, child: Text(g.nameAr, style: const TextStyle(fontSize: 13)))).toList(),
            onChanged: (v) => setState(() {
              _gradeId = v;
              if (!Edu.tracksFor(v).any((t) => t.id == _trackId)) _trackId = null;
              _subjectId = null;
              _groupId = null;
            }),
          ),
          const SizedBox(height: 12),
          if (Edu.tracksFor(_gradeId).isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: _trackId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الشعبة'),
              items: Edu.tracksFor(_gradeId).map((t) => DropdownMenuItem(value: t.id, child: Text(t.nameAr, style: const TextStyle(fontSize: 13)))).toList(),
              onChanged: (v) => setState(() { _trackId = v; _subjectId = null; }),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            value: _subjectId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المادة'),
            items: Edu.subjectsFor(_gradeId, _trackId)
                .map((s) => DropdownMenuItem(
                    value: s['id'] as String,
                    child: Text('${s['name_ar']}${s['verified'] == true ? '' : ' (غير مؤكدة)'}',
                        style: const TextStyle(fontSize: 13))))
                .toList(),
            onChanged: (v) => setState(() => _subjectId = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _groupId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المجموعة المستهدفة (اختياري)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('كل طلبة الصف', style: TextStyle(fontSize: 13))),
              ..._groups.map((g) => DropdownMenuItem(
                  value: g['id'] as String,
                  child: Text((g['name'] ?? '').toString(), style: const TextStyle(fontSize: 13)))),
            ],
            onChanged: (v) => setState(() => _groupId = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(labelText: 'وصف (اختياري)')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: _duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المدة (دقيقة)'))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _pass, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'نسبة النجاح %'))),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(value: _shuffleQ, onChanged: (v) => setState(() => _shuffleQ = v), title: const Text('خلط ترتيب الأسئلة'), dense: true),
          SwitchListTile(value: _shuffleC, onChanged: (v) => setState(() => _shuffleC = v), title: const Text('خلط ترتيب الاختيارات'), dense: true),
          SwitchListTile(value: _showResult, onChanged: (v) => setState(() => _showResult = v), title: const Text('إظهار النتيجة للطالب بعد التسليم'), dense: true),
          const SizedBox(height: 6),
          DropdownButtonFormField<int>(
            value: _attempts,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'عدد المحاولات المسموح بها'),
            items: const [
              DropdownMenuItem(value: 1, child: Text('محاولة واحدة', style: TextStyle(fontSize: 13))),
              DropdownMenuItem(value: 2, child: Text('محاولتان', style: TextStyle(fontSize: 13))),
            ],
            onChanged: (v) => setState(() => _attempts = v ?? 1),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 2),
            child: Text('الطالب يقدر يكمّل محاولته لو النت قطع من غير ما تتحسب محاولة جديدة. بعد استنفاد المحاولات مش هيقدر يبدأ غيرها.',
                style: TextStyle(fontSize: 11.5, color: kText3, height: 1.5)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _motivation,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'رسالة تحفيزية تظهر للطالب قبل البدء (اختياري)',
              hintText: 'ابدأ بثقة، فأنت قادر على تقديم أفضل ما لديك.',
            ),
          ),
          const SizedBox(height: 12),
          ExamWindowField(
            label: 'يبدأ في',
            value: _startAt,
            onPick: () => _pickWindow(true),
            onClear: () => setState(() => _startAt = null),
          ),
          const SizedBox(height: 8),
          ExamWindowField(
            label: 'ينتهي في',
            value: _endAt,
            onPick: () => _pickWindow(false),
            onClear: () => setState(() => _endAt = null),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 2),
            child: Text(
                'اختياري. لو حددت بداية، الطالب مش هيقدر يدخل قبلها، ولو حددت نهاية الدخول يتقفل بعدها. الرفض بيحصل على السيرفر نفسه، مش في التطبيق بس.',
                style: TextStyle(fontSize: 11.5, color: kText3, height: 1.5)),
          ),
          const SizedBox(height: 16),
          BusyBtn(label: widget.exam == null ? 'إنشاء الامتحان' : 'حفظ التعديلات', busy: _busy, onTap: _save, icon: Icons.check),
        ]),
      ),
    );
  }
}

// ---------- Exam detail ----------

/// One optional exam window field (start or end). Public so the layout can be
/// rendered and checked on a narrow phone.
class ExamWindowField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final VoidCallback onPick;
  final VoidCallback onClear;
  const ExamWindowField({
    super.key,
    required this.label,
    required this.value,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final has = value != null;
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: kCream2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: has ? kTeal : const Color(0x22000000)),
        ),
        child: Row(children: [
          Icon(Icons.event_outlined, size: 16, color: has ? kTeal : kText3),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(fontSize: 12.5, color: kText2)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              has ? examFmtDateTime(value!) : 'مفتوح من غير موعد',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.left,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: has ? FontWeight.w700 : FontWeight.w400,
                  color: has ? kText1 : kText3),
            ),
          ),
          if (has)
            InkWell(
              onTap: onClear,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(Icons.close, size: 16, color: kText3),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Local date and time as the app shows it elsewhere: 10/12/2026 4:30 م.
String examFmtDateTime(DateTime d) {
  final h24 = d.hour;
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  final ampm = h24 < 12 ? 'ص' : 'م';
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day}/${d.month}/${d.year} $h12:$mm $ampm';
}

class ExamDetailPage extends StatefulWidget {
  final Map exam;
  const ExamDetailPage({super.key, required this.exam});
  @override
  State<ExamDetailPage> createState() => _ExamDetailPageState();
}

class _ExamDetailPageState extends State<ExamDetailPage> {
  late Map _exam;
  List _questions = [];
  List _codes = [];
  List _subs = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _exam = widget.exam; _load(); }

  Future<void> _load() async {
    try {
      final id = _exam['id'];
      final qs = await sb.from('questions').select().eq('exam_id', id).order('ord');
      final cs = await sb.rpc('exam_code_status', params: {'p_exam': id});
      final subs = await sb.from('submissions')
          .select('*, exam_sessions!inner(codes!inner(student_name, exam_id, token))')
          .eq('exam_sessions.codes.exam_id', id);
      final fresh = await sb.from('exams').select().eq('id', id).single();
      if (mounted) setState(() { _exam = fresh; _questions = qs; _codes = cs; _subs = subs; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_exam['title'] ?? ''),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExamFormPage(exam: _exam))).then((v) { if (v != null) _load(); }),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'archive') _setArchived(true);
                  if (v == 'unarchive') _setArchived(false);
                },
                itemBuilder: (_) => [
                  if ((_exam['status'] ?? '') == 'archived')
                    const PopupMenuItem(value: 'unarchive', child: Text('رجّع الامتحان للنشط'))
                  else
                    const PopupMenuItem(value: 'archive', child: Text('أرشفة الامتحان')),
                ],
              ),
            ],
            bottom: TabBar(
              labelColor: kText1, unselectedLabelColor: kText2, indicatorColor: kTeal,
              tabs: [Tab(text: 'الأسئلة'), Tab(text: 'الأكواد'), Tab(text: 'النتائج')],
            ),
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(children: [
                  _publishStrip(),
                  Expanded(child: TabBarView(children: [_questionsTab(), _codesTab(), _resultsTab()])),
                ]),
        ),
      ),
    );
  }

  String get _attemptsLabel =>
      ((_exam['attempts_allowed'] ?? 1) as int) == 2 ? 'محاولتان' : 'محاولة واحدة';

  Widget _publishStrip() {
    final published = _exam['published'] == true;
    var gradeName = Edu.gradeName(_exam['grade_id'] as String?);
    var subjectName = Edu.subjectName(_exam['subject_id'] as String?);
    if (gradeName.isEmpty) gradeName = (_exam['grade'] ?? '').toString();
    if (subjectName.isEmpty) subjectName = (_exam['subject'] ?? '').toString();
    final bits = [gradeName, subjectName].where((x) => x.isNotEmpty).join(' · ');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: published ? kOkBg : kCream2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(published ? Icons.public : Icons.edit_note, size: 18, color: published ? kOk : kText2),
          const SizedBox(width: 6),
          Text(published ? 'منشور ومتاح للطلبة' : 'مسودة',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: published ? kOk : kText1)),
          const Spacer(),
          if (bits.isNotEmpty)
            Flexible(child: Text(bits, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: kText3))),
        ]),
        const SizedBox(height: 6),
        Text(published
                ? 'الطلبة المستهدفين يقدروا يدخلوا الامتحان بالأكواد. إرسال الروابط على واتساب عملية منفصلة.'
                : 'النشر هو اللي بيخلي الامتحان متاح للطلبة. النشر مش بيبعت أي رسائل.',
            style: TextStyle(fontSize: 11.5, color: kText2, height: 1.5)),
        const SizedBox(height: 10),
        if (!published) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _questions.isEmpty ? null : _publishReview,
              icon: const Icon(Icons.send_and_archive_outlined, size: 18),
              label: const Text('نشر الامتحان وإتاحته للطلاب'),
            ),
          ),
          if (_questions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 2),
              child: Text('ضيف سؤال واحد على الأقل عشان تقدر تنشر الامتحان.',
                  style: TextStyle(fontSize: 11.5, color: kText3, height: 1.5)),
            ),
        ]
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _unpublish,
              child: Text('إلغاء النشر', style: TextStyle(fontSize: 12.5, color: kDanger)),
            ),
          ),
      ]),
    );
  }

  Future<void> _setArchived(bool archived) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(archived ? 'أرشفة الامتحان؟' : 'رجّع الامتحان؟'),
        content: Text(archived
            ? 'الامتحان هيتشال من القائمة ويتقفل دخول الطلبة، والنتائج والأكواد بتفضل محفوظة. تقدر ترجعه في أي وقت من فلتر المؤرشفة.'
            : 'الامتحان هيرجع للقائمة النشطة. لو كان منشور قبل الأرشفة هيفضل مسودة لحد ما تنشره تاني.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('إلغاء', style: TextStyle(color: kText2, fontWeight: FontWeight.w600))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(archived ? 'أرشف' : 'رجّع', style: TextStyle(color: kDanger, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await sb.from('exams').update({
        'status': archived ? 'archived' : 'draft',
        'published': false,
      }).eq('id', _exam['id']);
      await audit(archived ? 'exam.archive' : 'exam.unarchive', entity: 'exams', entityId: _exam['id'] as String);
      if (!mounted) return;
      toast(context, archived ? 'الامتحان اتأرشف' : 'الامتحان رجع للنشط');
      _load();
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة، جرب تاني', err: true);
    }
  }

  Future<void> _publishReview() async {
    if (_questions.isEmpty) {
      toast(context, 'ضيف سؤال واحد على الأقل قبل النشر', err: true);
      return;
    }
    final gradeName = Edu.gradeName(_exam['grade_id'] as String?);
    final subjectName = Edu.subjectName(_exam['subject_id'] as String?);
    final groupId = _exam['group_id'] as String?;
    String groupName = 'كل طلبة الصف';
    if (groupId != null) {
      try {
        final g = await sb.from('study_groups').select('name').eq('id', groupId).maybeSingle();
        groupName = (g?['name'] ?? groupName).toString();
      } catch (_) {}
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مراجعة قبل النشر'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _reviewRow('الامتحان', (_exam['title'] ?? '').toString()),
            _reviewRow('الصف', gradeName.isEmpty ? 'غير محدد' : gradeName),
            _reviewRow('المادة', subjectName.isEmpty ? 'غير محددة' : subjectName),
            _reviewRow('المجموعة', groupName),
            _reviewRow('عدد الأسئلة', '${_questions.length}'),
            _reviewRow('عدد المحاولات', _attemptsLabel),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: kWarnBg, borderRadius: BorderRadius.circular(8)),
              child: Text(
                  'إعدادات المحاولات لهذا الامتحان: $_attemptsLabel.\n'
                  'الطالب يقدر يكمّل محاولته الحالية لو النت قطع من غير ما تتحسب محاولة جديدة.\n'
                  'بعد استنفاد عدد المحاولات مش هيقدر يبدأ محاولة تانية.',
                  style: TextStyle(fontSize: 12, color: kWarn, height: 1.6)),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لسه مش جاهز')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('انشر الامتحان')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await sb.from('exams').update({'status': 'published', 'published': true}).eq('id', _exam['id']);
      await audit('exam.publish', entity: 'exams', entityId: _exam['id'] as String,
          details: {'attempts_allowed': _exam['attempts_allowed']});
      _load();
      if (mounted) toast(context, 'الامتحان اتنشر. مفيش رسائل اتبعتت.');
    } catch (_) {
      if (mounted) toast(context, 'النشر متمش، جرّب تاني', err: true);
    }
  }

  Future<void> _unpublish() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إلغاء نشر الامتحان؟'),
          content: const Text('الامتحان هيبقى مسودة، والطلبة مش هيقدروا يدخلوا. النتائج والأكواد بتفضل زي ما هي.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه، ألغِ النشر')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await sb.from('exams').update({'status': 'draft', 'published': false}).eq('id', _exam['id']);
      await audit('exam.unpublish', entity: 'exams', entityId: _exam['id'] as String);
      _load();
    } catch (_) {
      if (mounted) toast(context, 'مش عارف ألغي النشر', err: true);
    }
  }

  Widget _reviewRow(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 92, child: Text(k, style: TextStyle(fontSize: 12.5, color: kText3))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _questionsTab() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _editQuestion(null), backgroundColor: kNavy, foregroundColor: kCream, child: const Icon(Icons.add),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _importing ? null : _importFromPhotos,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(_importing ? 'بقرا الصور... ممكن ياخد دقيقة' : 'إضافة أسئلة من صور'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _importing ? null : _importFromJson,
              icon: const Icon(Icons.upload_file),
              label: const Text('استيراد أسئلة من ملف JSON'),
            ),
          ),
        ),
        if (_importing) const LinearProgressIndicator(),
        Expanded(child: _questions.isEmpty
          ? Center(child: Text('مفيش أسئلة لسه. دوس + وضيف أول سؤال، أو صوّر ورقة الامتحان.', style: TextStyle(color: Colors.grey.shade600)))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _questions.length,
              itemBuilder: (_, i) {
                final q = _questions[i];
                final typeName = {'mcq': 'اختياري', 'tf': 'صح وغلط', 'sa': 'إجابة قصيرة', 'essay': 'مقالي'}[q['type']] ?? q['type'];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 13))),
                    title: Text(q['text'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('$typeName • ${q['points']} درجة'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _editQuestion(q)),
                      IconButton(icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red), onPressed: () => _delQuestion(q)),
                    ]),
                  ),
                );
              },
            ),
        ),
      ]),
    );
  }

  bool _importing = false;

  Future<void> _importFromJson() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    if (picked == null || picked.files.isEmpty) return;
    final f = picked.files.first;
    setState(() => _importing = true);
    try {
      var bytes = f.bytes;
      if (bytes == null && f.path != null) bytes = await File(f.path!).readAsBytes();
      if (bytes == null) throw 'مقدرتش أقرا الملف.';
      if (bytes.length > 500000) throw 'الملف كبير جدًا. الحد الأقصى ٥٠٠ كيلوبايت.';
      dynamic data;
      try { data = jsonDecode(utf8.decode(bytes).replaceFirst('\uFEFF', '')); } catch (_) { throw 'الملف مش JSON صالح. اختار ملف الامتحان الأصلي.'; }
      dynamic rows = data is List ? data : (data is Map ? data['questions'] : null);
      if (rows is! List && data is Map && data['exams'] is List) {
        final ex = data['exams'] as List;
        if (ex.isEmpty) throw 'الملف مفيهوش امتحانات.';
        var pick = 0;
        if (ex.length > 1) {
          if (!mounted) return;
          final chosen = await showDialog<int>(
            context: context,
            builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: SimpleDialog(
                title: const Text('الملف فيه أكتر من امتحان، اختار واحد'),
                children: [
                  for (var i = 0; i < ex.length; i++)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, i),
                      child: Text('${ex[i] is Map ? (ex[i]['exam_number'] ?? i + 1) : i + 1}: ${ex[i] is Map ? (ex[i]['title'] ?? '') : ''}'),
                    ),
                ],
              ),
            ),
          );
          if (chosen == null) return;
          pick = chosen;
        }
        final e = ex[pick];
        rows = e is Map ? e['questions'] : null;
      }
      if (rows is! List || rows.isEmpty || rows.length > 100) throw 'لازم الملف يحتوي من ١ إلى ١٠٠ سؤال.';
      final out = <Map<String, dynamic>>[];
      for (var i = 0; i < rows.length; i++) {
        final q = rows[i];
        if (q is! Map) throw 'نص السؤال ${i + 1} ناقص.';
        final text = q['text'] ?? q['question'];
        if (text is! String || text.trim().isEmpty) throw 'نص السؤال ${i + 1} ناقص.';
        if (q['type'] != null && q['type'] != 'mcq') throw 'الاستيراد بيدعم الاختيار من متعدد بس.';
        final ch = q['choices'] ?? q['options'];
        if (ch is! List || ch.length < 2 || ch.length > 6 || ch.any((c) => c is! String || c.trim().isEmpty)) throw 'راجع اختيارات السؤال ${i + 1}.';
        dynamic c = q['correct'];
        if (c == null) {
          final ca = q['correct_answer'];
          final byText = ca is String ? ch.indexWhere((e) => (e as String).trim() == ca.trim()) : -1;
          c = byText >= 0 ? byText : q['correct_index'];
        }
        if (c is! int || c < 0 || c >= ch.length) throw 'الإجابة الصحيحة للسؤال ${i + 1} مش محددة صح.';
        final pts = q['points'] ?? 1;
        if (pts is! num || pts < 0.5 || pts > 100) throw 'درجة السؤال ${i + 1} غير مدعومة.';
        out.add({'text': text.trim(), 'choices': ch.map((e) => (e as String).trim()).toList(), 'correct': c, 'points': pts});
      }
      var ord = _questions.length;
      for (final q in out) {
        await sb.from('questions').insert({
          'exam_id': _exam['id'], 'ord': ord, 'text': q['text'], 'type': 'mcq',
          'points': q['points'], 'choices': q['choices'], 'correct': q['correct'], 'accepted': null,
        });
        ord++;
      }
      if (mounted) toast(context, 'اتضاف ${out.length} سؤال من الملف. راجعهم.');
      _load();
    } catch (e) {
      if (mounted) toast(context, e is String ? e : 'حصلت مشكلة في الاستيراد: $e', err: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _importFromPhotos() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 70);
    if (files.isEmpty) return;
    setState(() => _importing = true);
    try {
      final picked = files.take(6).toList();
      final rows = <dynamic>[];
      final failed = <int>[];
      String lastErr = '';
      var done = 0;
      Future<void> one(int idx) async {
        try {
          final b64 = base64Encode(await picked[idx].readAsBytes());
          final res = await sb.functions.invoke('exam-from-photo', body: {'images': [b64]}).timeout(const Duration(seconds: 95));
          final out = res.data;
          if (out is Map && out['questions'] is List) rows.addAll(out['questions'] as List);
        } catch (e) {
          failed.add(idx + 1);
          final t = '$e';
          lastErr = t.contains('Timeout') ? 'الصورة خدت وقت طويل، جرّب صورة أوضح أو أصغر.'
              : t.contains('429') ? 'الخدمة مزدحمة، استنى دقيقة وجرّب تاني.'
              : (t.contains('SocketException') || t.contains('ClientException')) ? 'مفيش اتصال بالنت أو النت ضعيف.'
              : t.contains('401') ? 'سجّل دخول تاني وجرّب.' : 'الخدمة مش متاحة دلوقتي، جرّب تاني بعد شوية.';
        }
        done++;
        if (mounted) { ScaffoldMessenger.of(context).hideCurrentSnackBar(); toast(context, 'خلّصت $done من ${picked.length} صورة'); }
      }
      var next = 0;
      Future<void> worker() async { while (next < picked.length) { final i = next++; await one(i); } }
      await Future.wait([worker(), worker()]);
      if (rows.isEmpty && failed.isNotEmpty) throw lastErr;
      if (rows.isEmpty) throw 'مش لاقي أسئلة اختيار من متعدد في الصور. صوّر أوضح وجرّب تاني.';
      var ord = _questions.length;
      var added = 0;
      final guessed = <int>[];
      for (final q in rows) {
        if (q is! Map || q['choices'] is! List) continue;
        final choices = (q['choices'] as List).map((c) => '$c').toList();
        if (choices.length < 2) continue;
        var correct = q['correct'] is int ? q['correct'] as int : (int.tryParse('${q['correct']}') ?? 0);
        if (correct < 0 || correct >= choices.length) correct = 0;
        if (q['answer_source'] == 'guessed') guessed.add(ord + 1);
        await sb.from('questions').insert({
          'exam_id': _exam['id'], 'ord': ord, 'text': '${q['text'] ?? ''}', 'type': 'mcq',
          'points': 1, 'choices': choices, 'correct': correct, 'accepted': null,
        });
        ord++; added++;
      }
      if (added == 0) throw 'مش لاقي أسئلة صالحة في الصور. جرّب تاني.';
      if (mounted) {
        await showDialog(context: context, builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('اتضافت الأسئلة'),
            content: Text('اتضاف $added سؤال من الصور.' + (failed.isEmpty ? '' : '\n\nالصور رقم ${failed.join('، ')} ماتقراتش ($lastErr) جرّبهم تاني.') + (guessed.isEmpty ? '' : '\n\nالإجابة الصحيحة للأسئلة رقم ${guessed.join('، ')} مكانتش معلّمة في الصورة والذكاء الاصطناعي اختارها — راجعها.') + '\n\nراجع الأسئلة والاختيارات كويس (القراءة من الصور ممكن تغلط).'),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('تمام'))],
          ),
        ));
      }
      _load();
    } catch (e) {
      if (mounted) toast(context, e is String ? e : 'الخدمة مش متاحة دلوقتي، جرّب تاني بعد شوية.', err: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _editQuestion(Map? q) async {
    final saved = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true,
      builder: (_) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom), child: QuestionSheet(examId: _exam['id'], question: q, ord: _questions.length)),
    );
    if (saved == true) _load();
  }

  Future<void> _delQuestion(Map q) async {
    final yes = await _confirm(context, 'حذف السؤال ده؟');
    if (yes != true) return;
    try { await sb.from('questions').delete().eq('id', q['id']); _load(); } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة', err: true);
    }
  }

  Widget _codesTab() {
    final openLink = '$kSiteUrl?open=${_exam['open_token'] ?? ''}';
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('لينك مفتوح', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text('أي حد معاه اللينك يدخل يكتب اسمه ويحل (من غير كود).', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
            SwitchListTile(
              value: _exam['open_enabled'] == true, dense: true, contentPadding: EdgeInsets.zero,
              title: const Text('تفعيل اللينك المفتوح'),
              onChanged: (v) async {
                final row = <String, dynamic>{'open_enabled': v};
                if (v && (_exam['open_token'] == null)) row['open_token'] = newToken();
                try {
                  await sb.from('exams').update(row).eq('id', _exam['id']);
                  _load();
                } catch (_) { if (mounted) toast(context, 'حصلت مشكلة', err: true); }
              },
            ),
            if (_exam['open_enabled'] == true && _exam['open_token'] != null)
              OutlinedButton.icon(
                onPressed: () { Clipboard.setData(ClipboardData(text: openLink)); toast(context, 'اللينك اتنسخ'); },
                icon: const Icon(Icons.copy, size: 18), label: const Text('نسخ اللينك'),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('كود لطالب', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text('كل كود بيشتغل مرة واحدة بس للطالب اللي هتكتب اسمه.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
            const SizedBox(height: 8),
            ElevatedButton.icon(onPressed: _addCode, icon: const Icon(Icons.person_add), label: const Text('إنشاء كود')),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      ..._codes.map((c) => Card(
            child: ListTile(
              leading: Icon(c['status'] == 'completed' ? Icons.check_circle : c['status'] == 'in_progress' ? Icons.timelapse : Icons.key,
                  color: c['status'] == 'completed' ? kTeal : c['status'] == 'in_progress' ? kWarn : Colors.grey),
              title: Text(c['student_name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${c['via'] == 'open' ? 'دخل باللينك' : 'الكود: ${c['token']}'} • ${_codeStatus(c['status'])}'),
              trailing: c['via'] == 'open'
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.copy, size: 20),
                      onPressed: () { Clipboard.setData(ClipboardData(text: c['token'] ?? '')); toast(context, 'الكود اتنسخ'); },
                    ),
            ),
          )),
    ]);
  }

  String _codeStatus(String? s) => {'unused': 'مستني', 'in_progress': 'بيحل دلوقتي', 'completed': 'خلّص'}[s] ?? (s ?? '');

  Future<void> _addCode() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('كود جديد'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الطالب *')),
            const SizedBox(height: 10),
            TextField(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: 'موبايل ولي الأمر (اختياري)')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      // upsert student record too (for the students list)
      final uid = sb.auth.currentUser!.id;
      await sb.from('students').insert({'teacher_id': uid, 'name': name.text.trim(), 'parent_phone': phone.text.trim()});
      await sb.from('codes').insert({
        'exam_id': _exam['id'], 'student_name': name.text.trim(), 'token': newToken(), 'parent_phone': phone.text.trim(),
      });
      _load();
      if (mounted) toast(context, 'الكود اتعمل');
    } catch (e) { if (mounted) handleDbFailure(context, e, fallbackMessage: 'حصلت مشكلة في إضافة الطالب'); }
  }

  Widget _resultsTab() {
    if (_subs.isEmpty) return Center(child: Text('مفيش نتايج لسه.', style: TextStyle(color: Colors.grey.shade600)));
    final passPct = (_exam['pass_pct'] ?? 50) as num;
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _subs.length,
      itemBuilder: (_, i) {
        final s = _subs[i];
        final name = s['exam_sessions']?['codes']?['student_name'] ?? '';
        final score = s['auto_score'] as num, total = s['auto_total'] as num;
        final p = total == 0 ? 0 : (score / total * 100).round();
        final passed = p >= passPct;
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: (passed ? kTeal : Colors.red).withOpacity(0.15),
              child: Icon(passed ? Icons.check : Icons.close, color: passed ? kTeal : Colors.red),
            ),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${s['correct_count']}/${s['n_auto']} صح • الوقت: ${(s['time_sec'] as num) ~/ 60}:${((s['time_sec'] as num) % 60).toString().padLeft(2, '0')}${s['auto'] == true ? ' • تسليم تلقائي' : ''}'),
            trailing: Text('$score/$total\n($p%)', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        );
      },
    );
  }
}

// ---------- Question editor sheet ----------
class QuestionSheet extends StatefulWidget {
  final String examId;
  final Map? question;
  final int ord;
  const QuestionSheet({super.key, required this.examId, this.question, required this.ord});
  @override
  State<QuestionSheet> createState() => _QuestionSheetState();
}

class _QuestionSheetState extends State<QuestionSheet> {
  final _text = TextEditingController();
  final _points = TextEditingController(text: '1');
  final _accepted = TextEditingController();
  String _type = 'mcq';
  List<TextEditingController> _choices = [TextEditingController(), TextEditingController()];
  int _correct = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final q = widget.question;
    if (q != null) {
      _text.text = q['text'] ?? ''; _type = q['type'] ?? 'mcq';
      _points.text = '${q['points'] ?? 1}';
      if (_type == 'mcq' && q['choices'] is List) {
        _choices = (q['choices'] as List).map((c) => TextEditingController(text: '$c')).toList();
        if (_choices.length < 2) while (_choices.length < 2) { _choices.add(TextEditingController()); }
        _correct = q['correct'] ?? 0;
      }
      if (_type == 'sa' && q['accepted'] is List) _accepted.text = (q['accepted'] as List).join('، ');
      if (_type == 'tf') _correct = q['correct'] ?? 0;
    }
  }

  @override
  void dispose() {
    _text.dispose(); _points.dispose(); _accepted.dispose();
    for (final c in _choices) { c.dispose(); }
    super.dispose();
  }

  Future<void> _save() async {
    if (_text.text.trim().isEmpty) { toast(context, 'اكتب نص السؤال', err: true); return; }
    if (_type == 'mcq' && _choices.where((c) => c.text.trim().isNotEmpty).length < 2) {
      toast(context, 'لازم اختيارين على الأقل', err: true); return;
    }
    setState(() => _busy = true);
    final row = <String, dynamic>{
      'exam_id': widget.examId, 'text': _text.text.trim(), 'type': _type,
      'points': (num.tryParse(_points.text) ?? 1).clamp(0.5, 100),
      'choices': null, 'correct': null, 'accepted': null,
    };
    if (_type == 'mcq') {
      final cs = _choices.map((c) => c.text.trim()).where((c) => c.isNotEmpty).toList();
      row['choices'] = cs;
      row['correct'] = _correct.clamp(0, cs.length - 1);
    } else if (_type == 'tf') {
      row['choices'] = ['صح', 'غلط'];
      row['correct'] = _correct;
    } else if (_type == 'sa') {
      row['accepted'] = _accepted.text.split(RegExp('[،,]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    try {
      if (widget.question == null) {
        row['ord'] = widget.ord;
        await sb.from('questions').insert(row);
      } else {
        await sb.from('questions').update(row).eq('id', widget.question!['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) { toast(context, 'حصلت مشكلة في الحفظ', err: true); setState(() => _busy = false); }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ListView(shrinkWrap: true, children: [
          Text(widget.question == null ? 'سؤال جديد' : 'تعديل السؤال', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'mcq', label: Text('اختياري')),
              ButtonSegment(value: 'tf', label: Text('صح/غلط')),
              ButtonSegment(value: 'sa', label: Text('قصيرة')),
              ButtonSegment(value: 'essay', label: Text('مقالي')),
            ],
            showSelectedIcon: false,
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: _text, maxLines: 3, decoration: const InputDecoration(labelText: 'نص السؤال *')),
          const SizedBox(height: 12),
          if (_type == 'mcq') ...[
            const Text('الاختيارات (علّم على الإجابة الصح):', style: TextStyle(fontWeight: FontWeight.w700)),
            ...List.generate(_choices.length, (i) => Row(children: [
                  Radio<int>(value: i, groupValue: _correct, onChanged: (v) => setState(() => _correct = v!)),
                  Expanded(child: TextField(controller: _choices[i], decoration: InputDecoration(labelText: 'اختيار ${i + 1}'))),
                  if (_choices.length > 2)
                    IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.red), onPressed: () => setState(() => _choices.removeAt(i))),
                ])),
            TextButton.icon(onPressed: () => setState(() => _choices.add(TextEditingController())), icon: const Icon(Icons.add), label: const Text('ضيف اختيار')),
          ],
          if (_type == 'tf')
            Row(children: [
              Expanded(child: RadioListTile<int>(value: 0, groupValue: _correct, onChanged: (v) => setState(() => _correct = v!), title: const Text('صح'))),
              Expanded(child: RadioListTile<int>(value: 1, groupValue: _correct, onChanged: (v) => setState(() => _correct = v!), title: const Text('غلط'))),
            ]),
          if (_type == 'sa')
            TextField(controller: _accepted, decoration: const InputDecoration(labelText: 'الإجابات المقبولة (افصل بينهم بفاصلة)')),
          const SizedBox(height: 12),
          TextField(controller: _points, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الدرجة')),
          const SizedBox(height: 16),
          BusyBtn(label: 'حفظ السؤال', busy: _busy, onTap: _save, icon: Icons.check),
        ]),
      ),
    );
  }
}

Future<bool?> _confirm(BuildContext context, String msg) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه')),
        ],
      ),
    ),
  );
}

