import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../src/core.dart';
import 'paywall.dart';

/// Manual Vodafone Cash subscriptions.
///
/// The teacher transfers to the number, then submits the transfer reference
/// here. Nothing activates on the client: `my_subscription()` reports what the
/// server has, and only the owner's approval writes `teacher_plans`.

/// What the status card should say, from the server's own answer.
enum SubState { active, legacyFree, lapsed, free }

SubState subscriptionState(Map m) {
  if (m['active'] == true) return SubState.active;
  if (m['legacy'] == true) return SubState.legacyFree;
  if (m['paid_until'] != null) return SubState.lapsed;
  return SubState.free;
}

Future<Map?> loadSubscription() async {
  try {
    final r = await sb.rpc('my_subscription');
    return Map<String, dynamic>.from(r as Map);
  } catch (_) {
    return null;
  }
}

String planLabel(String plan) => plan == 'yearly' ? 'سنوي' : (plan == 'monthly' ? 'شهري' : plan);

String requestStatusLabel(String status) => switch (status) {
      'approved' => 'اتقبل',
      'rejected' => 'مرفوض',
      _ => 'تحت المراجعة',
    };

String _dateAr(String? iso) {
  if (iso == null) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  final l = d.toLocal();
  return '${l.day}/${l.month}/${l.year}';
}

Future<void> openSubscription(BuildContext ctx) => Navigator.push(
      ctx,
      MaterialPageRoute(builder: (_) => const SubscriptionPage()),
    );

class SubscriptionPage extends StatefulWidget {
  const SubscriptionPage({super.key});
  @override
  State<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends State<SubscriptionPage> {
  Map? _sub;
  bool _loading = true;
  bool _busy = false;
  String _plan = 'monthly';
  final _ref = TextEditingController();
  final _note = TextEditingController();
  DateTime _paidAt = DateTime.now();
  String? _error;

  int get _amount => _plan == 'yearly' ? kPlanYearlyEgp : kPlanMonthlyEgp;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ref.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final s = await loadSubscription();
    if (mounted) setState(() { _sub = s; _loading = false; });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidAt,
      firstDate: DateTime.now().subtract(const Duration(days: 120)),
      lastDate: DateTime.now(),
      locale: const Locale('ar'),
    );
    if (picked != null && mounted) setState(() => _paidAt = picked);
  }

  Future<void> _submit() async {
    final ref = _ref.text.trim();
    if (ref.length < 4) {
      setState(() => _error = 'اكتب رقم العملية زي ما هو في رسالة فودافون كاش');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final res = await sb.rpc('submit_payment_request', params: {
        'p_plan': _plan,
        'p_amount': _amount,
        'p_ref': ref,
        'p_paid_at': _paidAt.toIso8601String().substring(0, 10),
        'p_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      });
      final m = res as Map;
      if (m['ok'] != true) {
        final code = m['error'];
        final msg = switch (code) {
          'amount_mismatch' => 'المبلغ مش مطابق للباقة: ${m['expected']} جنيه.',
          'bad_ref' => 'رقم العملية شكله مش مظبوط. اكتبه زي ما هو من رسالة فودافون كاش.',
          'duplicate_ref' => 'رقم العملية ده اتسجل قبل كده.',
          'future_date' => 'تاريخ التحويل مش ممكن يكون في المستقبل.',
          'old_date' => 'التاريخ أقدم من ١٢٠ يوم. كلّم المدرس.',
          'bad_plan' => 'اختار الباقة تاني.',
          _ => 'مش عارف أسجل الطلب. جرب تاني.',
        };
        setState(() { _busy = false; _error = msg; });
        return;
      }
      _ref.clear();
      _note.clear();
      await _load();
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, 'طلبك اتسجل. هيتفعّل أول ما المدرس يراجعه.');
    } catch (_) {
      if (mounted) setState(() { _busy = false; _error = 'حصلت مشكلة في التسجيل، جرب تاني.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(title: const Text('الاشتراك')),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_sub == null) _offlineCard() else SubscriptionStatusCard(sub: _sub!),
                  const SizedBox(height: 16),
                  _planChoice(),
                  const SizedBox(height: 16),
                  _vodafoneBlock(),
                  const SizedBox(height: 16),
                  _form(),
                  const SizedBox(height: 20),
                  if ((_sub?['requests'] as List?)?.isNotEmpty == true) _history(),
                ],
              ),
      ),
    );
  }

  Widget _offlineCard() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: kWarnBg, borderRadius: BorderRadius.circular(14)),
        child: Text('مش قادر أقرأ حالة الاشتراك دلوقتي. اقفل الصفحة وافتحها تاني.',
            style: TextStyle(fontSize: 13, color: kWarn, height: 1.5)),
      );

  Widget _planChoice() {
    Widget card(String plan, int price, String note) {
      final on = _plan == plan;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _plan = plan),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: on ? kCream : kCream2,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? kNavy : kHairline, width: on ? 1.6 : 1),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(planLabel(plan), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const Spacer(),
                if (on) Icon(Icons.check_circle, size: 18, color: kNavy),
              ]),
              const SizedBox(height: 6),
              Text('$price جنيه', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kNavy)),
              Text(note, style: TextStyle(fontSize: 11.5, color: kText3)),
            ]),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('اختار الباقة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 8),
      Row(children: [
        card('monthly', kPlanMonthlyEgp, 'شهر'),
        const SizedBox(width: 10),
        card('yearly', kPlanYearlyEgp, 'سنة كاملة'),
      ]),
    ]);
  }

  Widget _vodafoneBlock() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: kCream, borderRadius: BorderRadius.circular(16), border: Border.all(color: kHairline)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('حوّل على فودافون كاش', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Text(kVodafoneCashNumber,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
          ),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(const ClipboardData(text: kVodafoneCashNumber));
              toast(context, 'الرقم اتنسخ');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('نسخ'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(90, 42)),
          ),
        ]),
        const SizedBox(height: 8),
        Text('١. حوّل $_amount جنيه على الرقم اللي فوق من فودافون كاش.\n'
            '٢. خد رقم العملية من رسالة التأكيد.\n'
            '٣. اكتبه تحت وابعت الطلب.\n'
            'الاشتراك بيتفعّل بعد مراجعة التحويل، ومش بيبدأ غير من وقت الموافقة.',
            style: TextStyle(fontSize: 12.5, height: 1.7, color: kText2)),
      ]),
    );
  }

  Widget _form() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('ابعت رقم العملية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 8),
      TextField(
        controller: _ref,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'رقم العملية', isDense: true, hintText: 'مثال: 1234567890'),
      ),
      const SizedBox(height: 10),
      InkWell(
        onTap: _pickDate,
        child: InputDecorator(
          decoration: const InputDecoration(labelText: 'تاريخ التحويل', isDense: true),
          child: Row(children: [
            Expanded(child: Text(_dateAr(_paidAt.toIso8601String()), style: const TextStyle(fontSize: 14))),
            Icon(Icons.calendar_today_outlined, size: 16, color: kText3),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _note,
        decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', isDense: true),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, style: TextStyle(color: kDanger, fontSize: 12.5)),
      ],
      const SizedBox(height: 12),
      ElevatedButton.icon(
        onPressed: _busy ? null : _submit,
        icon: const Icon(Icons.upload_file, size: 18),
        label: Text(_busy ? 'لحظة…' : 'ابعت الطلب (${_amount} جنيه)'),
      ),
    ]);
  }

  Widget _history() {
    final list = ((_sub?['requests'] as List?) ?? const []).cast<Map>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('طلباتك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 8),
      ...list.map((r) {
        final st = (r['status'] ?? '').toString();
        final color = st == 'approved' ? kNavy : (st == 'rejected' ? kDanger : kText2);
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${planLabel((r['plan'] ?? '').toString())} · ${r['amount_egp']} جنيه',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(20)),
                  child: Text(requestStatusLabel(st), style: TextStyle(fontSize: 11, color: color)),
                ),
              ]),
              const SizedBox(height: 4),
              Text('رقم العملية: ${r['ref_no']}', textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: kText2)),
              Text('تاريخ التحويل: ${_dateAr((r['paid_at'] ?? '').toString())}',
                  style: TextStyle(fontSize: 12, color: kText3)),
              if (st == 'rejected' && (r['reject_reason'] ?? '') != '')
                Text('سبب الرفض: ${r['reject_reason']}', style: TextStyle(fontSize: 12, color: kDanger)),
              if (st == 'approved' && r['expires_at'] != null)
                Text('مفعّل لحد ${_dateAr(r['expires_at'].toString())}',
                    style: TextStyle(fontSize: 12, color: kNavy)),
            ]),
          ),
        );
      }),
    ]);
  }
}

/// The status card, kept public so it can be rendered on its own.
class SubscriptionStatusCard extends StatelessWidget {
  final Map sub;
  const SubscriptionStatusCard({super.key, required this.sub});

  @override
  Widget build(BuildContext context) {
    final state = subscriptionState(sub);
    final days = sub['days_left'];
    final (String title, String body, Color accent, IconData icon) = switch (state) {
      SubState.active => (
          'اشتراكك مفعّل',
          'مفعّل لحد ${_dateAr(sub['paid_until']?.toString())}'
              '${days is int && days > 0 ? ' · باقي $days يوم' : ''}',
          kNavy,
          Icons.verified_outlined
        ),
      SubState.legacyFree => (
          'حسابك مفتوح',
          'حسابك من أول المدرسين، ومفتوح من غير اشتراك. مش محتاج تدفع حاجة.',
          kNavy,
          Icons.card_giftcard
        ),
      SubState.lapsed => (
          'اشتراكك خلص',
          'الاشتراك انتهى يوم ${_dateAr(sub['paid_until']?.toString())}. '
              'حوّل وجدد عشان تقدر تعمل امتحانات وتضيف طلبة.',
          kDanger,
          Icons.hourglass_disabled_outlined
        ),
      SubState.free => (
          'مش مشترك لسه',
          'حوّل على فودافون كاش وابعت رقم العملية تحت، وهنفعّل حسابك بعد المراجعة.',
          kText2,
          Icons.lock_outline
        ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCream,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: state == SubState.lapsed ? kDanger.withValues(alpha: 0.4) : kHairline),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: accent.withValues(alpha: 0.08), shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: accent)),
            const SizedBox(height: 4),
            Text(body, style: TextStyle(fontSize: 13, height: 1.6, color: kText1)),
          ]),
        ),
      ]),
    );
  }
}
