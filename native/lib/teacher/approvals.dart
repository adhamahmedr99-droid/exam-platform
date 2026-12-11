import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../src/core.dart';
import 'subscription.dart';

/// The owner's approval queue for manual Vodafone Cash payments.
///
/// This screen is only a convenience: every call it makes is checked on the
/// server against app_admins, so a teacher who reaches it sees "مش من حسابك"
/// and can do nothing. Approval sets the expiry from the moment of approval,
/// on the server.

Future<Map?> loadAdminQueue() async {
  try {
    final r = await sb.rpc('admin_payment_queue', params: {'p_limit': 40});
    return Map<String, dynamic>.from(r as Map);
  } catch (_) {
    return null;
  }
}

Future<bool> amIApprover() async {
  try {
    final r = await sb.rpc('is_app_admin');
    return r == true;
  } catch (_) {
    return false;
  }
}

Future<void> openApprovals(BuildContext ctx) => Navigator.push(
      ctx,
      MaterialPageRoute(builder: (_) => const ApprovalsPage()),
    );

String approvalDateAr(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  final l = d.toLocal();
  return '${l.day}/${l.month}/${l.year}';
}

String approvalWho(Map r) {
  final name = (r['teacher_name'] ?? '').toString().trim();
  final email = (r['teacher_email'] ?? '').toString().trim();
  if (name.isNotEmpty) return name;
  if (email.isNotEmpty) return email;
  return 'مدرس';
}

class ApprovalsPage extends StatefulWidget {
  const ApprovalsPage({super.key});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  Map? _data;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final d = await loadAdminQueue();
    if (mounted) setState(() { _data = d; _loading = false; });
  }

  Future<void> _approve(Map r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تعتمد التحويل؟'),
          content: Text('${approvalWho(r)} · ${r['amount_egp']} جنيه · رقم العملية ${r['ref_no']}\n\n'
              'الاشتراك هيبدأ من دلوقتي: ${planLabel((r['plan'] ?? '').toString())}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه، اعتمد')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await sb.rpc('admin_approve_payment', params: {'p_id': r['id']});
      final m = res as Map;
      if (m['ok'] != true) {
        toast(context, m['error'] == 'not_admin' ? 'مش من حسابك' : 'الاعتماد متمش', err: true);
      } else {
        toast(context, 'اتفعّل لحد ${approvalDateAr(m['expires_at']?.toString())}');
      }
      await _load();
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة', err: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(Map r) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('ترفض الطلب؟'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${approvalWho(r)} · ${r['amount_egp']} جنيه · رقم العملية ${r['ref_no']}'),
            const SizedBox(height: 10),
            TextField(
              controller: ctl,
              decoration: const InputDecoration(labelText: 'سبب الرفض (بيظهر للمدرس)', isDense: true),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ارفض')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await sb.rpc('admin_reject_payment',
          params: {'p_id': r['id'], 'p_reason': ctl.text.trim().isEmpty ? null : ctl.text.trim()});
      final m = res as Map;
      toast(context, m['ok'] == true ? 'الطلب اترفض' : 'الرفض متمش', err: m['ok'] != true);
      await _load();
    } catch (_) {
      if (mounted) toast(context, 'حصلت مشكلة', err: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(title: const Text('الموافقات')),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : _body(),
      ),
    );
  }

  Widget _body() {
    final d = _data;
    if (d == null) {
      return Center(child: Text('مش قادر أقرأ الطلبات دلوقتي', style: TextStyle(color: kText3)));
    }
    if (d['ok'] != true) return const NotApproverCard();

    final all = ((d['requests'] as List?) ?? const []).cast<Map>();
    final pending = all.where((r) => r['status'] == 'pending').toList();
    final decided = all.where((r) => r['status'] != 'pending').toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: kCream, borderRadius: BorderRadius.circular(16), border: Border.all(color: kHairline)),
            child: Row(children: [
              Icon(Icons.receipt_long_outlined, size: 20, color: kNavy),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${pending.length} طلب مستني قرارك من ${all.length} طلب.',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          if (pending.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(child: Text('مفيش تحويلات مستنية.', style: TextStyle(color: kText3))),
            ),
          ...pending.map((r) => ApprovalRequestCard(
                request: r, busy: _busy,
                onApprove: () => _approve(r), onReject: () => _reject(r))),
          if (decided.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('اتقررت قبل كده', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 8),
            ...decided.take(20).map((r) => ApprovalRequestCard(
                  request: r, busy: _busy,
                  onApprove: () => _approve(r), onReject: () => _reject(r))),
          ],
        ],
      ),
    );
  }
}

class NotApproverCard extends StatelessWidget {
  const NotApproverCard({super.key});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline, size: 40, color: kText3),
          const SizedBox(height: 12),
          Text('الصفحة دي لحساب المالك بس.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kText1)),
          const SizedBox(height: 6),
          Text('مفيش حاجة تقدر تعملها من الحساب ده.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: kText3)),
        ]),
      ),
    );
  }
}

/// One transfer in the queue. Public so the real card can be rendered on its own.
class ApprovalRequestCard extends StatelessWidget {
  final Map request;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  const ApprovalRequestCard({
    super.key,
    required this.request,
    this.busy = false,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final r = request;
    final status = (r['status'] ?? '').toString();
    final pending = status == 'pending';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(approvalWho(r),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: pending ? kWarnBg : kCream2,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(requestStatusLabel(status),
                  style: TextStyle(fontSize: 11, color: pending ? kWarn : kText2)),
            ),
          ]),
          const SizedBox(height: 6),
          Text('${planLabel((r['plan'] ?? '').toString())} · ${r['amount_egp']} جنيه',
              style: TextStyle(fontSize: 13.5, color: kText1, fontWeight: FontWeight.w700)),
          Text('رقم العملية: ${r['ref_no']}',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 12.5, color: kText2)),
          Text('اتحوّل يوم ${approvalDateAr((r['paid_at'] ?? '').toString())} · اتسجل ${approvalDateAr((r['submitted_at'] ?? '').toString())}',
              style: TextStyle(fontSize: 12, color: kText3)),
          if ((r['teacher_email'] ?? '').toString().isNotEmpty)
            Text((r['teacher_email']).toString(),
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 11.5, color: kText3)),
          if (status == 'rejected' && (r['reject_reason'] ?? '') != '')
            Text('سبب الرفض: ${r['reject_reason']}',
                style: TextStyle(fontSize: 12, color: kDanger)),
          if (status == 'approved' && r['expires_at'] != null)
            Text('مفعّل لحد ${approvalDateAr(r['expires_at'].toString())}',
                style: TextStyle(fontSize: 12, color: kNavy)),
          if (pending) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: busy ? null : onApprove,
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('اعتماد'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onReject,
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('رفض'),
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
