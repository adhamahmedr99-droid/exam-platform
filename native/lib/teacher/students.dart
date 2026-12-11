import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../src/core.dart';
import '../src/edu.dart';
import 'guardians.dart';

class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key});
  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  List<Map> _students = [];
  List<Map> _groups = [];
  bool _loading = true;
  String _q = '';
  String? _gradeFilter;
  String? _groupFilter;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await Edu.load();
      final s = await sb.from('students').select('*, group_students(group_id)').order('name');
      final g = await sb.from('study_groups').select().eq('archived', false).order('created_at');
      if (mounted) {
        setState(() {
          _students = (s as List).cast<Map>();
          _groups = (g as List).cast<Map>();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, 'حصلت مشكلة في تحميل الطلبة', err: true);
      }
    }
  }

  List<Map> get _visible {
    final q = _q.trim().toLowerCase();
    return _students.where((s) {
      if (_gradeFilter != null && s['grade_id'] != _gradeFilter) return false;
      if (_groupFilter != null) {
        final ids = ((s['group_students'] as List?) ?? const [])
            .map((e) => (e as Map)['group_id'])
            .toList();
        if (!ids.contains(_groupFilter)) return false;
      }
      if (q.isEmpty) return true;
      final name = (s['name'] ?? '').toString().toLowerCase();
      final phone = (s['phone'] ?? '').toString();
      return name.contains(q) || phone.contains(q) || displayPhone(phone).contains(q);
    }).toList();
  }

  int get _missingPhone => _students.where((s) => (s['phone'] ?? '').toString().isEmpty).length;

  Future<void> _openForm({Map? student}) async {
    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StudentForm(student: student, groups: _groups),
    );
    if (res == true) _load();
  }

  Future<void> _toggleActive(Map s) async {
    try {
      await sb.from('students').update({'active': !(s['active'] == true)}).eq('id', s['id']);
      await audit(s['active'] == true ? 'student.suspend' : 'student.activate',
          entity: 'students', entityId: s['id'] as String);
      _load();
    } catch (_) {
      if (mounted) toast(context, 'مش عارف أعدّل حالة الطالب', err: true);
    }
  }

  Future<void> _delete(Map s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف الطالب؟'),
          content: Text('هيتشال "${s['name']}" من سجل الطلبة ومن كل مجموعاته. '
              'درجاته وأكواده القديمة مش بتتمسح.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه، احذف')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await sb.from('students').delete().eq('id', s['id']);
      await audit('student.delete', entity: 'students', entityId: s['id'] as String);
      _load();
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة في الحذف', err: true);
    }
  }

  // ---- CSV import / export ----
  Future<void> _importCsv() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['csv', 'txt'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.first.bytes;
      if (bytes == null) return;
      final res = await importStudentsCsv(utf8.decode(bytes, allowMalformed: true));
      await audit('students.import', entity: 'students',
          details: {'added': res.added, 'errors': res.errors.length});
      _load();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('نتيجة الاستيراد'),
            content: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('اتضاف ${res.added} طالب.'),
                if (res.errors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('${res.errors.length} سطر مااتضافش:', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  ...res.errors.take(12).map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $e', style: const TextStyle(fontSize: 12.5)))),
                ],
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
          ),
        ),
      );
    } catch (_) {
      if (mounted) toast(context, 'مش عارف أقرأ الملف', err: true);
    }
  }

  Future<void> _exportCsv() async {
    final rows = <String>['الاسم,رقم الواتساب,الصف,ولي الأمر,رقم ولي الأمر,المجموعات,الحالة'];
    for (final s in _visible) {
      final groups = ((s['group_students'] as List?) ?? const []).map((g) {
        final id = (g as Map)['group_id'];
        final g2 = _groups.where((x) => x['id'] == id);
        return g2.isEmpty ? '' : (g2.first['name'] ?? '').toString();
      }).where((x) => x.isNotEmpty).join(' / ');
      rows.add([
        (s['name'] ?? '').toString(),
        displayPhone((s['phone'] ?? '').toString()),
        Edu.gradeName(s['grade_id'] as String?),
        (s['guardian_name'] ?? '').toString(),
        (s['guardian_phone'] ?? '').toString(),
        groups,
        s['active'] == true ? 'نشط' : 'موقوف',
      ].map((c) => '"${c.replaceAll('"', '""')}"').join(','));
    }
    final csv = rows.join('\r\n');
    try {
      await FilePicker.platform.saveFile(
          fileName: 'medad-students.csv', bytes: utf8.encode(csv), type: FileType.custom,
          allowedExtensions: ['csv']);
      if (mounted) toast(context, 'الملف اتحفظ');
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: csv));
      if (mounted) toast(context, 'الملف اتنسخ، الصقه في Excel');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الطلبة'),
          actions: [
            IconButton(tooltip: 'استيراد CSV', icon: const Icon(Icons.upload_file), onPressed: _importCsv),
            IconButton(tooltip: 'تصدير', icon: const Icon(Icons.download_outlined), onPressed: _exportCsv),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(), icon: const Icon(Icons.person_add_alt), label: const Text('طالب جديد')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: 'ابحث بالاسم أو رقم الواتساب',
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () { _search.clear(); setState(() => _q = ''); }),
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _gradeFilter,
                        isExpanded: true,
                        isDense: true,
                        decoration: const InputDecoration(labelText: 'الصف', isDense: true),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('كل الصفوف')),
                          ...Edu.grades.map((g) => DropdownMenuItem(value: g.id, child: Text(g.nameAr))),
                        ],
                        onChanged: (v) => setState(() => _gradeFilter = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _groupFilter,
                        isExpanded: true,
                        isDense: true,
                        decoration: const InputDecoration(labelText: 'المجموعة', isDense: true),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('كل المجموعات')),
                          ..._groups.map((g) => DropdownMenuItem(
                              value: g['id'] as String, child: Text((g['name'] ?? '').toString()))),
                        ],
                        onChanged: (v) => setState(() => _groupFilter = v),
                      ),
                    ),
                  ]),
                ),
                if (_missingPhone > 0)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: kWarnBg, borderRadius: BorderRadius.circular(10)),
                    child: Text('$_missingPhone طالب مسجل قبل كده بدون رقم. لازم تضيف رقمه قبل أي إرسال واتساب.',
                        style: TextStyle(fontSize: 12.5, color: kWarn)),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: list.isEmpty
                        ? ListView(children: [
                            const SizedBox(height: 80),
                            Center(
                                child: Text(_students.isEmpty ? 'مفيش طلبة لسه. سجّل أول طالب من الزرار تحت.' : 'مفيش نتايج للبحث ده.',
                                    textAlign: TextAlign.center, style: TextStyle(color: kText3))),
                          ])
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final s = list[i];
                              final hasPhone = (s['phone'] ?? '').toString().isNotEmpty;
                              final gradeName = Edu.gradeName(s['grade_id'] as String?);
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  onTap: () => _openForm(student: s),
                                  leading: CircleAvatar(
                                    backgroundColor: (s['active'] == true ? kNavy : kText3).withOpacity(0.1),
                                    child: Icon(Icons.person_outline,
                                        color: s['active'] == true ? kNavy : kText3),
                                  ),
                                  title: Row(children: [
                                    Flexible(child: Text((s['name'] ?? '').toString(),
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700))),
                                    if (s['active'] != true) ...[
                                      const SizedBox(width: 6),
                                      warnChip('موقوف'),
                                    ],
                                  ]),
                                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    const SizedBox(height: 2),
                                    Text(hasPhone ? displayPhone((s['phone']).toString()) : 'رقم الواتساب ناقص',
                                        textDirection: TextDirection.ltr,
                                        style: TextStyle(fontSize: 12.5, color: hasPhone ? kText2 : kDanger)),
                                    if (gradeName.isNotEmpty)
                                      Text(gradeName, style: TextStyle(fontSize: 12, color: kText3)),
                                  ]),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (v) {
                                      if (v == 'edit') _openForm(student: s);
                                      if (v == 'guardian') openGuardianSheet(context, s);
                                      if (v == 'toggle') _toggleActive(s);
                                      if (v == 'delete') _delete(s);
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                                      const PopupMenuItem(value: 'guardian', child: Text('ولي الأمر')),
                                      PopupMenuItem(
                                          value: 'toggle',
                                          child: Text(s['active'] == true ? 'إيقاف مؤقت' : 'تفعيل')),
                                      const PopupMenuItem(value: 'delete', child: Text('حذف')),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ]),
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: ChoiceChip(
          label: Text(label, style: TextStyle(fontSize: 12.5, color: on ? kCream : kText1)),
          selected: on,
          selectedColor: kNavy,
          backgroundColor: kCream2,
          onSelected: (_) => tap(),
        ),
      );
}

class _StudentForm extends StatefulWidget {
  final Map? student;
  final List<Map> groups;
  const _StudentForm({this.student, required this.groups});
  @override
  State<_StudentForm> createState() => _StudentFormState();
}

class _StudentFormState extends State<_StudentForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _guardian = TextEditingController();
  final _guardianPhone = TextEditingController();
  final _note = TextEditingController();
  String? _gradeId;
  String? _trackId;
  bool _active = true;
  bool _saving = false;
  final Set<String> _groupIds = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = widget.student;
    if (s != null) {
      _name.text = (s['name'] ?? '').toString();
      _phone.text = displayPhone((s['phone'] ?? '').toString());
      _guardian.text = (s['guardian_name'] ?? '').toString();
      _guardianPhone.text = (s['guardian_phone'] ?? '').toString();
      _note.text = (s['note'] ?? '').toString();
      _gradeId = s['grade_id'] as String?;
      _trackId = s['track_id'] as String?;
      _active = s['active'] != false;
      for (final g in ((s['group_students'] as List?) ?? const [])) {
        _groupIds.add((g as Map)['group_id'] as String);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _guardian, _guardianPhone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = normPhoneEg(_phone.text);
    if (name.isEmpty) {
      setState(() => _error = 'اسم الطالب مطلوب.');
      return;
    }
    if (phone.isEmpty) {
      setState(() => _error = 'رقم الواتساب مطلوب، وهو اللي بيميز الطالب مش اسمه.');
      return;
    }
    if (!isValidEgMobile(phone)) {
      setState(() => _error = 'الرقم مش صحيح. اكتبه بالشكل 01xxxxxxxxx.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    final uid = sb.auth.currentUser!.id;
    final body = {
      'name': name,
      'phone': phone,
      'grade_id': _gradeId,
      'track_id': _trackId,
      'guardian_name': _guardian.text.trim(),
      'guardian_phone': _guardianPhone.text.trim(),
      'note': _note.text.trim(),
      'active': _active,
    };
    try {
      String studentId;
      if (widget.student == null) {
        final r = await sb.from('students').insert({...body, 'teacher_id': uid}).select();
        studentId = (r as List).first['id'] as String;
        await audit('student.create', entity: 'students', entityId: studentId,
            details: {'phone': phone, 'grade': _gradeId});
      } else {
        studentId = widget.student!['id'] as String;
        await sb.from('students').update(body).eq('id', studentId);
        await audit('student.update', entity: 'students', entityId: studentId);
      }
      // groups: sync membership
      final current = ((widget.student?['group_students'] as List?) ?? const [])
          .map((g) => (g as Map)['group_id'] as String).toSet();
      for (final gid in current.difference(_groupIds)) {
        await sb.from('group_students').delete().eq('group_id', gid).eq('student_id', studentId);
      }
      for (final gid in _groupIds.difference(current)) {
        await sb.from('group_students')
            .insert({'group_id': gid, 'student_id': studentId, 'teacher_id': uid});
      }
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      setState(() {
        _saving = false;
        if (e.code == '23505') {
          _error = 'الرقم ده مسجل بالفعل عند طالب تاني. الأرقام مايتكررش عند نفس المدرس.';
        } else if (e.message.contains('PHONE_REQUIRED')) {
          _error = 'رقم الواتساب مطلوب.';
        } else if (e.message.contains('PHONE_INVALID')) {
          _error = 'الرقم مش صحيح. اكتبه بالشكل 01xxxxxxxxx.';
        } else {
          _error = 'مش عارف أحفظ: ${e.message}';
        }
      });
    } catch (_) {
      setState(() { _saving = false; _error = 'حصلت مشكلة، جرّب تاني.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = Edu.tracksFor(_gradeId);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.student == null ? 'طالب جديد' : 'تعديل بيانات الطالب'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الطالب *')),
              const SizedBox(height: 10),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                decoration: const InputDecoration(
                  labelText: 'رقم واتساب الطالب *',
                  hintText: '01xxxxxxxxx',
                  helperText: 'ده اللي بيميز الطالب. بيتحول تلقائي لـ +20',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _gradeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الصف الدراسي'),
                items: Edu.grades
                    .map((g) => DropdownMenuItem(value: g.id, child: Text(g.nameAr)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _gradeId = v;
                  if (!Edu.tracksFor(v).any((t) => t.id == _trackId)) _trackId = null;
                }),
              ),
              if (tracks.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _trackId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الشعبة'),
                  items: tracks
                      .map((t) => DropdownMenuItem(value: t.id, child: Text(t.nameAr)))
                      .toList(),
                  onChanged: (v) => setState(() => _trackId = v),
                ),
              ],
              const SizedBox(height: 10),
              TextField(controller: _guardian, decoration: const InputDecoration(labelText: 'اسم ولي الأمر')),
              const SizedBox(height: 10),
              TextField(
                controller: _guardianPhone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: 'رقم ولي الأمر (اختياري)'),
              ),
              if (widget.groups.isNotEmpty) ...[
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('المجموعات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kText2)),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: widget.groups.map((g) {
                    final on = _groupIds.contains(g['id']);
                    return FilterChip(
                      label: Text((g['name'] ?? '').toString(), style: const TextStyle(fontSize: 12.5)),
                      selected: on,
                      onSelected: (v) => setState(() {
                        if (v) {
                          _groupIds.add(g['id'] as String);
                        } else {
                          _groupIds.remove(g['id']);
                        }
                      }),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 6),
              SwitchListTile(
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('الطالب نشط', style: TextStyle(fontSize: 14)),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
              TextField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظات')),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kDangerBg, borderRadius: BorderRadius.circular(8)),
                  child: Text(_error!, style: TextStyle(fontSize: 12.5, color: kDanger)),
                ),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}
