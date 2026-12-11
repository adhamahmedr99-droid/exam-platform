import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import '../src/core.dart';

class CodeEntryPage extends StatefulWidget {
  const CodeEntryPage({super.key});
  @override
  State<CodeEntryPage> createState() => _CodeEntryPageState();
}

class _CodeEntryPageState extends State<CodeEntryPage> {
  final _code = TextEditingController();
  bool _busy = false;

  Future<void> _redeem() async {
    final token = _code.text.trim().toUpperCase();
    if (token.isEmpty) { toast(context, 'اكتب الكود الأول', err: true); return; }
    setState(() => _busy = true);
    try {
      final r = await sb.rpc('redeem_code_v2', params: {'p_token': token});
      if (!mounted) return;
      if (r['ok'] != true) {
        setState(() => _busy = false);
        await _blocked(r);
        return;
      }
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ExamIntroPage(data: r)));
    } catch (_) {
      if (mounted) { toast(context, 'حصلت مشكلة في الاتصال، جرب تاني', err: true); setState(() => _busy = false); }
    }
  }

  Future<void> _blocked(Map r) async {
    final err = (r['error'] ?? '').toString();
    String title;
    String body;
    switch (err) {
      case 'invalid_code':
        title = 'الكود مش مظبوط';
        body = 'اتأكد من الكود اللي المدرس بعتهولك وجرّب تاني.';
        break;
      case 'not_published':
        title = 'الامتحان لسه مش متاح';
        body = 'المدرس لسه ما نشرش الامتحان ده. استنى لحد ما يفتحه.';
        break;
      case 'not_yet':
        title = 'الامتحان لسه ما بدأش';
        body = 'الامتحان هيفتح في المعاد اللي حدده مدرسك.';
        break;
      case 'expired':
        title = 'وقت الامتحان خلص';
        body = 'الوقت المتاح للامتحان ده انتهى. كلم مدرسك.';
        break;
      case 'already_completed':
        title = 'الكود اتستخدم';
        body = 'الكود ده اتستخدم وخلاص. كلم مدرسك لو في غلط.';
        break;
      case 'wrong_grade':
        final eg = (r['exam_grade'] ?? '').toString();
        final sg = (r['student_grade'] ?? '').toString();
        title = 'الامتحان مش لصفك';
        body = sg.isEmpty
            ? 'الامتحان ده معمول لصف تاني. راجع مع مدرسك.'
            : 'انت مسجل في $sg، والامتحان ده لـ $eg. مينفعش تدخل امتحان صف تاني. كلم مدرسك لو في غلط في تسجيلك.';
        break;
      case 'wrong_track':
        title = 'الامتحان مش لشعبتك';
        body = 'الامتحان ده معمول لشعبة تانية. كلم مدرسك.';
        break;
      case 'not_in_group':
        title = 'انت مش في المجموعة';
        body = 'الامتحان ده لمجموعة معينة مش انت ضمنها. كلم مدرسك يضيفك.';
        break;
      case 'student_inactive':
        title = 'حسابك موقوف';
        body = 'حسابك عند المدرس موقوف دلوقتي. كلم مدرسك.';
        break;
      case 'attempts_exhausted':
        final used = r['used'];
        final allowed = r['allowed'];
        title = 'خلاص، مفيش محاولات';
        body = 'استنفدت عدد المحاولات المسموح بيها في الامتحان ده ($used من $allowed). كلم مدرسك لو محتاج محاولة زيادة.';
        break;
      default:
        title = 'حصلت مشكلة';
        body = 'جرّب تاني بعد شوية.';
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(title),
          content: Text(body, style: const TextStyle(height: 1.6)),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('دخول الامتحان')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('بوابة الامتحانات', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text('اكتب الكود اللي المدرس بعتهولك', style: TextStyle(color: Colors.grey.shade600), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  textDirection: TextDirection.ltr, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, letterSpacing: 3, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(hintText: 'XXXX-XXXX'),
                  onSubmitted: (_) => _redeem(),
                ),
                const SizedBox(height: 16),
                BusyBtn(label: 'دخول', busy: _busy, onTap: _redeem, icon: Icons.login),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Turns an ISO timestamp from the server into the local form the student
/// reads: 12/12/2026 4:30 م. Returns null when there is no date.
String? _windowText(dynamic iso) {
  final raw = (iso ?? '').toString();
  if (raw.isEmpty || raw == 'null') return null;
  final d = DateTime.tryParse(raw)?.toLocal();
  if (d == null) return null;
  final h24 = d.hour;
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  final ampm = h24 < 12 ? 'ص' : 'م';
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day}/${d.month}/${d.year} $h12:$mm $ampm';
}

class ExamIntroPage extends StatelessWidget {

  final Map data;
  const ExamIntroPage({super.key, required this.data});
  @override
  Widget build(BuildContext context) {
    final exam = data['exam'] as Map;
    final qs = (data['questions'] as List?) ?? [];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تفاصيل الامتحان')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  Text(exam['title'] ?? '', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900), textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text('${exam['subject'] ?? ''} ${exam['grade'] ?? ''}', style: TextStyle(color: Colors.grey.shade600)),
                  const Divider(height: 28),
                  _row('الطالب', data['student'] ?? ''),
                  _row('عدد الأسئلة', '${qs.length}'),
                  _row('المدة', fmtDur(exam['duration_min'] ?? 15)),
                  _row('نسبة النجاح', '${exam['pass_pct'] ?? 50}%'),
                  if (_windowText(exam['start_at']) != null)
                    _row('يبدأ', _windowText(exam['start_at'])!),
                  if (_windowText(exam['end_at']) != null)
                    _row('ينتهي', _windowText(exam['end_at'])!),
                  if (data['attempt'] is Map)
                    _row('المحاولة', '${(data['attempt'] as Map)['no']} من ${(data['attempt'] as Map)['allowed']}'),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            if ((exam['motivation'] ?? '').toString().trim().isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFEAF7F5), borderRadius: BorderRadius.circular(12)),
                child: Text((exam['motivation']).toString().trim(), textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13.5, height: 1.7, color: Color(0xFF0F766E))),
              ),
              const SizedBox(height: 10),
            ],
            Text('بالتوفيق يا بطل! خد نفسك وركّز.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TakeExamPage(data: data))),
              icon: const Icon(Icons.play_arrow), label: const Text('ابدأ الامتحان'),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k, style: TextStyle(color: Colors.grey.shade600)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

class TakeExamPage extends StatefulWidget {
  final Map data;
  const TakeExamPage({super.key, required this.data});
  @override
  State<TakeExamPage> createState() => _TakeExamPageState();
}

class _TakeExamPageState extends State<TakeExamPage> with WidgetsBindingObserver {
  late List _questions;
  late Map _answers; // question_id -> dynamic (int index for mcq/tf, string for sa/essay)
  late DateTime _startedAt;
  late int _durationSec;
  Timer? _timer;
  int _remaining = 0;
  int _index = 0;
  bool _submitting = false;
  bool _warned5 = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final exam = widget.data['exam'] as Map;
    _questions = List.from(widget.data['questions'] ?? []);
    if (exam['shuffle_q'] == true) _questions.shuffle(Random());
    // choices carry their original index so shuffled display still grades right
    for (final q in _questions) {
      if (q['type'] == 'mcq' && q['choices'] is List) {
        final mapped = [for (var i = 0; i < (q['choices'] as List).length; i++) {'t': q['choices'][i], 'i': i}];
        if (exam['shuffle_c'] == true) mapped.shuffle(Random());
        q['choices'] = mapped;
      } else if (q['type'] == 'tf') {
        q['choices'] = [
          {'t': (q['choices'] as List)[0], 'i': 0},
          {'t': (q['choices'] as List)[1], 'i': 1},
        ];
      }
    }
    _answers = Map.from(widget.data['saved'] ?? {});
    _startedAt = DateTime.tryParse(widget.data['exam']['started_at'] ?? '') ?? DateTime.now();
    _durationSec = (widget.data['exam']['duration_min'] ?? 15) * 60;
    final elapsed = DateTime.now().difference(_startedAt.toLocal()).inSeconds;
    _remaining = (_durationSec - elapsed).clamp(0, _durationSec);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remaining <= 1) { t.cancel(); _submit(auto: true); return; }
      if (mounted) {
        setState(() => _remaining--);
        if (_remaining == 300 && !_warned5) {
          _warned5 = true;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content: Text('فاضل 5 دقايق على آخر الوقت. راجع إجاباتك.'),
            duration: Duration(seconds: 6),
          ));
        }
      }
    });
  }

  final Map<dynamic, TextEditingController> _ctrls = {};
  final Map<dynamic, Timer> _debounce = {};
  Timer? _retry;

  @override
  void dispose() {
    _timer?.cancel(); _retry?.cancel();
    for (final t in _debounce.values) { t.cancel(); }
    for (final c in _ctrls.values) { c.dispose(); }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _flushText() {
    final pending = _debounce.keys.toList();
    for (final k in pending) { _debounce.remove(k)?.cancel(); _save(k, _answers[k]); }
  }

  String _saveNote = '';
  bool _expired = false;

  void _save(dynamic qid, dynamic answer) {
    _answers[qid] = answer;
    if (mounted) setState(() => _saveNote = 'جاري الحفظ…');
    sb.rpc('save_answer', params: {'p_session': widget.data['session_id'], 'p_question': qid, 'p_answer': answer}).then((r) {
      if (!mounted) return;
      if (r is Map && (r['rejected'] == 'time_expired' || r['error'] == 'time_expired')) {
        // server says time is over: stop editing and hand in what was saved
        if (!_expired) { _expired = true; _submit(auto: true); }
        return;
      }
      setState(() => _saveNote = (r is Map && r['ok'] == false) ? 'مشكلة في الحفظ، اتأكد من النت' : '✓ اتحفظت');
    }).catchError((_) { if (mounted) setState(() => _saveNote = 'مشكلة في الحفظ، اتأكد من النت'); });
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting) return;
    _flushText();
    if (!auto) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تسليم الامتحان؟'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('جاوبت $_answeredCount من ${_questions.length} سؤال.',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              if (_answeredCount < _questions.length)
                Text('فاضل ${_questions.length - _answeredCount} سؤال مش متجاوب. لو سلّمت دلوقتي هيتحسبوا غلط.',
                    style: TextStyle(fontSize: 12.5, height: 1.6, color: kWarn))
              else
                const Text('كل الأسئلة متجاوبة.', style: TextStyle(fontSize: 12.5)),
              const SizedBox(height: 8),
              Text('مش هتقدر ترجع بعد التسليم.', style: TextStyle(fontSize: 12.5, color: kText2)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لسه')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('سلّم')),
            ],
          ),
        ),
      );
      if (yes != true) return;
    }
    setState(() => _submitting = true);
    try {
      final timeSec = DateTime.now().difference(_startedAt.toLocal()).inSeconds;
      final r = await sb.rpc('submit_exam', params: {
        'p_session': widget.data['session_id'], 'p_time_sec': timeSec, 'p_auto': auto,
      });
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ExamResultPage(result: r, student: widget.data['student'] ?? '', examTitle: '${(widget.data['exam'] as Map?)?['title'] ?? ''}')));
    } catch (_) {
      if (mounted) {
        setState(() { _submitting = false; _saveNote = auto ? 'الوقت خلص. مفيش نت، هنحاول نسلّم تاني لحد ما ينجح…' : ''; });
        if (auto) { _retry?.cancel(); _retry = Timer(const Duration(seconds: 8), () { if (mounted) _submit(auto: true); }); }
        else { toast(context, 'حصلت مشكلة في التسليم، جرب تاني', err: true); }
      }
    }
  }

  int get _answeredCount => _questions.where((q) {
        final a = _answers[q['id']];
        return a != null && a.toString().trim().isNotEmpty;
      }).length;

  void _jump(int i) {
    _flushText();
    setState(() => _index = i);
  }

  Future<void> _openPalette() async {
    _flushText();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('خريطة الأسئلة', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('جاوبت $_answeredCount من ${_questions.length}',
                style: TextStyle(fontSize: 12.5, color: kText3)),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (var i = 0; i < _questions.length; i++)
                Builder(builder: (_) {
                  final qid = _questions[i]['id'];
                  final a = _answers[qid];
                  final answered = a != null && a.toString().trim().isNotEmpty;
                  final current = i == _index;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () { Navigator.pop(ctx); _jump(i); },
                    child: Container(
                      width: 46, height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: current ? kNavy : (answered ? kOkBg : kCream),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: current ? kNavy : (answered ? kOk : const Color(0xFFD9CBB2)),
                          width: current ? 2 : 1.5,
                        ),
                      ),
                      child: Text('${i + 1}', style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14,
                        color: current ? kCream : (answered ? kOk : kText2))),
                    ),
                  );
                }),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              _legend(kOkBg, kOk, 'متجاوب'),
              const SizedBox(width: 14),
              _legend(kCream, const Color(0xFFD9CBB2), 'مش متجاوب'),
              const SizedBox(width: 14),
              _legend(kNavy, kNavy, 'السؤال الحالي'),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _legend(Color bg, Color border, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: bg, border: Border.all(color: border, width: 1.5), borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11, color: kText2)),
      ]);

  @override
  Widget build(BuildContext context) {
    final q = _questions[_index];
    final mins = (_remaining ~/ 60).toString().padLeft(2, '0');
    final secs = (_remaining % 60).toString().padLeft(2, '0');
    final low = _remaining < 60;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final leave = await showDialog<bool>(
            context: context,
            builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('تخرج من الامتحان؟'),
                content: const Text('الوقت هيفضل شغال، وإجاباتك اتحفظت. تقدر ترجع بنفس الكود طول ما الوقت لسه موجود.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('كمّل امتحان')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اخرج')),
                ],
              ),
            ),
          );
          if (leave == true && context.mounted) { _flushText(); Navigator.of(context).popUntil((r) => r.isFirst); }
        },
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text('سؤال ${_index + 1} من ${_questions.length}'),
            actions: [
              IconButton(
                tooltip: 'خريطة الأسئلة',
                icon: const Icon(Icons.grid_view_rounded),
                onPressed: _openPalette,
              ),
              Center(child: Container(
                margin: const EdgeInsetsDirectional.only(end: 14),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: low ? kTeal : (_remaining < 300 ? kGold : kCream),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: kNavy, width: 2),
                ),
                child: Text('$mins:$secs', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: low ? kCream : kNavy)),
              )),
            ],
          ),
          body: Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              color: kCream2,
              child: Row(children: [
                Icon(Icons.person_outline, size: 17, color: kText2),
                const SizedBox(width: 6),
                Expanded(
                  child: Text((widget.data['student'] ?? '').toString(),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                ),
                if (widget.data['attempt'] is Map)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: kCream, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFD9CBB2))),
                    child: Text(
                      'محاولة ${(widget.data['attempt'] as Map)['no']} من ${(widget.data['attempt'] as Map)['allowed']}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kText2),
                    ),
                  ),
                const SizedBox(width: 8),
                Text('جاوبت $_answeredCount من ${_questions.length}',
                    style: TextStyle(fontSize: 11.5, color: kText3)),
              ]),
            ),
            LinearProgressIndicator(minHeight: 7, value: _questions.isEmpty ? 0 : _answeredCount / _questions.length, color: kTeal, backgroundColor: const Color(0xFFEADFC9)),
            if (_remaining <= 300)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: _remaining <= 60 ? kTeal : kWarnBg,
                child: Row(children: [
                  Icon(Icons.timer_outlined, size: 15, color: _remaining <= 60 ? kCream : kWarn),
                  const SizedBox(width: 6),
                  Text(
                    _remaining <= 60 ? 'فاضل أقل من دقيقة! سلّم حالًا.' : 'فاضل ${(_remaining / 60).ceil()} دقايق على آخر الوقت.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _remaining <= 60 ? kCream : kWarn),
                  ),
                ]),
              ),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(20), children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(q['text'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('${q['points']} درجة', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                      const SizedBox(height: 16),
                      _answerWidget(q),
                    ]),
                  ),
                ),
              ]),
            ),
            if (_saveNote.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(_saveNote, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _saveNote.startsWith('✓') ? const Color(0xFF2F8F5B) : (_saveNote.startsWith('مشكلة') ? Colors.red.shade700 : Colors.grey.shade600)))),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                if (_index > 0)
                  Expanded(child: OutlinedButton(onPressed: () => setState(() => _index--), child: const Text('السابق'))),
                if (_index > 0) const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: _index < _questions.length - 1
                      ? ElevatedButton(onPressed: () => setState(() => _index++), child: const Text('اللي بعده'))
                      : BusyBtn(label: 'تسليم الامتحان', busy: _submitting, onTap: () => _submit(), icon: Icons.check),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _answerWidget(Map q) {
    final qid = q['id'];
    final type = q['type'];
    if (type == 'mcq' || type == 'tf') {
      final choices = (q['choices'] as List?) ?? [];
      final sel = _answers[qid];
      return Column(
        children: List.generate(choices.length, (row) {
          final origIdx = choices[row]['i'];
          final isSel = sel == origIdx || (sel is String && sel == '$origIdx');
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _save(qid, origIdx)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isSel ? kMint : kCream,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: kNavy, width: 2),
                  boxShadow: isSel ? [BoxShadow(color: kNavy, offset: Offset(3, 3))] : null,
                ),
                child: Row(children: [
                  Container(
                    width: 32, height: 32, alignment: Alignment.center,
                    decoration: BoxDecoration(color: isSel ? kNavy : kBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: kNavy, width: 2)),
                    child: Text(row < 4 ? 'أبجد'[row] : '${row + 1}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: isSel ? kCream : kNavy)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text('${choices[row]['t']}', style: TextStyle(color: kNavy, fontWeight: FontWeight.w700, fontSize: 15))),
                ]),
              ),
            ),
          );
        }),
      );
    }
    // sa / essay: free text
    return TextField(
      maxLines: type == 'essay' ? 6 : 2,
      controller: _ctrls.putIfAbsent(qid, () => TextEditingController(text: _answers[qid]?.toString() ?? '')),
      decoration: InputDecoration(hintText: type == 'essay' ? 'اكتب إجابتك بالتفصيل...' : 'اكتب إجابتك...'),
      onChanged: (v) {
        _answers[qid] = v;
        _debounce[qid]?.cancel();
        _debounce[qid] = Timer(const Duration(milliseconds: 700), () { _debounce.remove(qid); _save(qid, v); });
      },
    );
  }
}

class ExamResultPage extends StatelessWidget {
  final Map result;
  final String student;
  final String examTitle;
  const ExamResultPage({super.key, required this.result, required this.student, this.examTitle = ''});

  static const _bands = <String, List<List<String>>>{
    'high': [
      ['برافو\u0001!', 'الدرجة دي مش بتيجي بالحظ. إنت فهمت الدرس وطبّقته صح، وده اللي بيفرق.'],
      ['أداء يستاهل الوقوف عنده\u0001', 'درجة عالية وثبات في المستوى. حافظ على الروتين اللي وصّلك لكده.'],
      ['شغل محترم\u0001', 'إجاباتك دقيقة ومظبوطة. كمّل بنفس الطريقة وهتفضل في القمة.'],
    ],
    'good': [
      ['شغل حلو\u0001', 'إنت ماشي صح. باقي تفاصيل صغيرة في الأسئلة اللي ضاعت، ولو راجعتها هتوصل للدرجة النهائية.'],
      ['مستوى كويس\u0001', 'أساسك ثابت وواضح إنك بتذاكر. ركّز على الأخطاء دي مرة واحدة وهتفرق.'],
      ['قريب من الامتياز\u0001', 'النتيجة دي بتقول إنك فاهم. ناقصك تركيز أكتر في القراءة قبل الإجابة.'],
    ],
    'mid': [
      ['عدّيت\u0001', 'في أساس كويس تقدر تبني عليه، بس في أسئلة كانت في إيدك وضاعت. راجعها قبل الامتحان الجاي.'],
      ['النتيجة مقبولة\u0001', 'إنت مش بعيد، بس محتاج تراجع الأخطاء بدل ما تعدّي عليها. المراجعة هي اللي هترفعك.'],
      ['خطوة على الطريق\u0001', 'عدّيت الامتحان، وده مش كفاية لوحدك. حدد الأسئلة اللي غلطت فيها وذاكرها تاني.'],
    ],
    'low': [
      ['النتيجة دي أقل من المستوى المطلوب\u0001', 'محتاجين نراجع أسبابها بجدية. ابدأ بالأسئلة اللي غلطت فيها بالظبط، مش من أول الدرس.'],
      ['واضح إن في أجزاء محتاجة مراجعة\u0001', 'النتيجة دي مش نهاية الطريق، بس لازم تراجع أخطاءك قبل الامتحان الجاي. لو محتاج مساعدة اسأل.'],
      ['النتيجة محتاجة مجهود أكبر\u0001', 'تقدر تحسّن مستواك، بس لازم تبدأ من نقاط ضعفك. خد الدرس تاني بهدوء وحل الأسئلة لوحدك.'],
    ],
  };
  static const _chips = {'high': 'ممتاز', 'good': 'جيد جدًا', 'mid': 'مقبول', 'low': 'محتاج مراجعة'};

  // Stable per student + exam + percentage (FNV-1a over UTF-16 code units).
  static int _variant(String key) {
    var h = 0x811c9dc5;
    for (final u in key.codeUnits) { h = ((h ^ u) * 0x01000193) & 0x7fffffff; }
    return h % 3;
  }

  static String _first(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? '' : parts.first;
  }
  @override
  Widget build(BuildContext context) {
    final show = result['show'] == true;
    final score = result['score'], total = result['total'];
    final p = (total is num && total > 0 && score is num) ? (score / total * 100).round() : 0;
    final first = _first(student);
    final say = first.isEmpty ? '' : ' يا $first';
    final canBand = show && result['ok'] == true && total is num && total > 0 && score is num;
    final band = p >= 80 ? 'high' : p >= 65 ? 'good' : p >= 50 ? 'mid' : 'low';
    final variant = _variant('$student$examTitle$p');
    final msg = _bands[band]![variant];
    final head = canBand ? msg[0].replaceAll('\u0001', say) : 'تم تسليم امتحانك$say';
    final body = canBand ? msg[1] : 'امتحانك اتسلّم بنجاح';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FadeSlideIn(
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(color: kNavy, shape: BoxShape.circle),
                  child: Icon(canBand && band == 'low' ? Icons.menu_book : Icons.emoji_events, color: kGold, size: 54),
                ),
              ),
              const SizedBox(height: 18),
              Text(head, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(body, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700, height: 1.6)),
              const SizedBox(height: 16),
              if (show && result['ok'] == true) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
                    child: Column(children: [
                      Text('$score / $total', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: kNavy)),
                      Text('$p%', style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: (band == 'low' ? kWarn : kTeal).withOpacity(0.15), borderRadius: BorderRadius.circular(20)),
                        child: Text(_chips[band]!, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: band == 'low' ? kWarn : kTeal)),
                      ),
                      if (result['essay_pending'] == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('في أسئلة مقالية هتتصحح من المدرس', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                        ),
                    ]),
                  ),
                ),
              ] else
                Text('النتيجة هتتقاللك من مدرسك', style: TextStyle(color: Colors.grey.shade600)),
              const SizedBox(height: 24),
              ElevatedButton(onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst), child: const Text('تمام')),
            ]),
          ),
        ),
      ),
    );
  }
}

