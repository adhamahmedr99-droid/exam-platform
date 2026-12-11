import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../src/core.dart';
import 'subscription.dart';

/// Subscription offer shown to a teacher whose account has no active plan.
///
/// The database gate refuses the write and returns its own Arabic message with
/// the price and the Vodafone Cash number. On the web builder that text shows
/// as-is; here it used to disappear into "حصلت مشكلة". This screen is the
/// replacement: it shows the database's own wording, the two prices, the
/// Vodafone Cash number, and a WhatsApp button so the teacher can say he paid.

const int kPlanMonthlyEgp = 150;
const int kPlanYearlyEgp = 1200;
const String kPlanWhatsapp = '201282948205';

/// Used only when the database refusal carries no text of its own.
const String kPlanRefusalFallback =
    'الحساب مش مفعّل لسه. للاشتراك 150 جنيه في الشهر أو 1200 في السنة على فودافون كاش '
    '$kVodafoneCashNumber، وابعت «حوّلت» على واتساب.';

/// The message a database error carries, flattened into one string.
String dbErrorText(Object e) {
  if (e is PostgrestException) {
    final parts = <String>[e.message];
    if (e.details != null) parts.add(e.details.toString());
    if (e.hint != null) parts.add(e.hint!);
    return parts.where((p) => p.trim().isNotEmpty).join(' • ').trim();
  }
  return e.toString().trim();
}

/// True when the error is the paid-plan refusal rather than a real bug.
///
/// Matches on the payment details the refusal has to carry (the Vodafone Cash
/// number, "اشتراك" / "الباقة"), so a rewording on the server side does not
/// turn the paywall back into a generic error.
bool looksLikePlanRefusal(Object e) {
  final msg = dbErrorText(e);
  if (msg.isEmpty) return false;
  // The refusal always carries the Vodafone Cash number, and always names the
  // subscription. Requiring both means a rewording still matches while an
  // ordinary database error cannot be mistaken for a bill. Markers avoid
  // diacritics, because "مفعّل" comes back with a shadda.
  final hasNumber = msg.contains(kVodafoneCashNumber);
  final hasPlanWord = msg.contains('الاشتراك') ||
      msg.contains('اشتراك') ||
      msg.contains('الباقة') ||
      msg.contains('باقة') ||
      msg.contains('فودافون');
  return hasNumber && hasPlanWord;
}

/// Whether the signed-in teacher has an active plan.
///
/// true = active (lifetime, or paid_until in the future), false = known to be
/// on the free tier, null = could not tell. Callers treat null as "not a
/// paywall", so a lookup problem can never lock a paying teacher out.
Future<bool?> planLooksActive() async {
  try {
    final uid = sb.auth.currentUser?.id;
    if (uid == null) return null;
    // The server owns the answer: my_subscription() applies the same rule as the
    // write gate (paid until, lifetime, or an account from before the paid launch).
    final r = await sb.rpc('my_subscription');
    final m = Map<String, dynamic>.from(r as Map);
    if (m['ok'] != true) return null;
    return m['access'] == true;
  } catch (_) {
    return null;
  }
}

enum DbFailureKind { planRefusal, ordinary }

/// The decision, kept pure so it can be tested without a database.
///
/// A plan that reads as active (lifetime or paid) always means "ordinary": a
/// paying teacher must never be shown a bill because of an unrelated bug. A
/// plan that could not be read (null) is treated the same way, so a lookup
/// problem can never lock anyone out.
DbFailureKind classifyDbFailure(Object e, {bool? planActive}) {
  if (looksLikePlanRefusal(e)) return DbFailureKind.planRefusal;
  if (planActive == false) return DbFailureKind.planRefusal;
  return DbFailureKind.ordinary;
}

/// Single entry point for a failed gated write: paywall for a plan refusal,
/// a clearly different message for anything else.
Future<void> handleDbFailure(BuildContext ctx, Object e, {String? fallbackMessage}) async {
  if (!ctx.mounted) return;
  final kind = looksLikePlanRefusal(e)
      ? DbFailureKind.planRefusal
      : classifyDbFailure(e, planActive: await planLooksActive());
  if (!ctx.mounted) return;
  if (kind == DbFailureKind.planRefusal) {
    await showPlanPaywall(ctx, dbMessage: dbErrorText(e));
    return;
  }
  await showDbErrorSheet(ctx, e, fallbackMessage: fallbackMessage);
}

Future<void> showPlanPaywall(BuildContext ctx, {String? dbMessage}) {
  return showModalBottomSheet<void>(
    context: ctx,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PlanPaywallSheet(dbMessage: dbMessage),
  );
}

Future<void> showDbErrorSheet(BuildContext ctx, Object e, {String? fallbackMessage}) {
  return showModalBottomSheet<void>(
    context: ctx,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DbErrorSheet(text: dbErrorText(e), fallbackMessage: fallbackMessage),
  );
}

class PlanPaywallSheet extends StatelessWidget {
  final String? dbMessage;
  const PlanPaywallSheet({super.key, this.dbMessage});

  String get _message {
    final m = (dbMessage ?? '').trim();
    if (m.isEmpty) return kPlanRefusalFallback;
    // The database message already carries the price and the number; keep it.
    return m;
  }

  Future<void> _whatsapp(BuildContext ctx) async {
    final email = sb.auth.currentUser?.email ?? '';
    final body = 'السلام عليكم، حوّلت اشتراك منصة مِداد'
        '${email.isEmpty ? '' : ' لحساب $email'}.';
    final url = Uri.parse('https://wa.me/$kPlanWhatsapp?text=${Uri.encodeComponent(body)}');
    try {
      final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!ok && ctx.mounted) toast(ctx, 'مش قادرين نفتح واتساب. الرقم: $kVodafoneCashNumber', err: true);
    } catch (_) {
      if (ctx.mounted) toast(ctx, 'مش قادرين نفتح واتساب. الرقم: $kVodafoneCashNumber', err: true);
    }
  }

  Future<void> _copy(BuildContext ctx) async {
    try {
      await Clipboard.setData(const ClipboardData(text: kVodafoneCashNumber));
      if (ctx.mounted) toast(ctx, 'الرقم اتنسخ');
    } catch (_) {
      if (ctx.mounted) toast(ctx, 'الرقم: $kVodafoneCashNumber');
    }
  }

  @override
  Widget build(BuildContext ctx) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: kCream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                  width: 42, height: 4,
                  decoration: BoxDecoration(color: kCream3, borderRadius: BorderRadius.circular(99)),
                ),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: kBlush, shape: BoxShape.circle),
                  child: Icon(Icons.lock_outline, color: kRoseDeep, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('الحساب مش مفعّل',
                      style: TextStyle(fontFamily: kFont, fontSize: 19, fontWeight: FontWeight.w800, color: kNavy)),
                ),
              ]),
              const SizedBox(height: 14),
              Text(_message,
                  style: TextStyle(fontFamily: kFont, fontSize: 14.5, height: 1.7, color: kText1)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _PriceCard(label: 'شهري', price: kPlanMonthlyEgp, note: 'يتجدد كل شهر')),
                const SizedBox(width: 10),
                Expanded(child: _PriceCard(label: 'سنوي', price: kPlanYearlyEgp, note: 'أوفر 600 جنيه')),
              ]),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kCream2,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x1A2C211B)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('فودافون كاش',
                      style: TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w700, color: kText2)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: Text(kVodafoneCashNumber,
                          textDirection: TextDirection.ltr, textAlign: TextAlign.left,
                          style: TextStyle(fontFamily: kFont, fontSize: 20, fontWeight: FontWeight.w800, color: kNavy, letterSpacing: 1.2)),
                    ),
                    TextButton.icon(
                      onPressed: () => _copy(ctx),
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('انسخ'),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => _whatsapp(ctx),
                icon: const Icon(Icons.chat_bubble_outline, size: 19),
                label: const Text('ابعت إنك حوّلت على واتساب'),
              ),
              const SizedBox(height: 10),
              Text('أول ما الدفعة توصل، الحساب بيتفتح على طول وكل حاجة ترجع تشتغل.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: kFont, fontSize: 12.5, height: 1.6, color: kText2)),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: () {
                  final nav = Navigator.of(ctx);
                  Navigator.pop(ctx);
                  nav.push(MaterialPageRoute(builder: (_) => const SubscriptionPage()));
                },
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('عندي إيصال — ابعت رقم العملية'),
              ),
              const SizedBox(height: 6),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  final String label;
  final int price;
  final String note;
  const _PriceCard({required this.label, required this.price, required this.note});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: kCream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x332C211B), width: 1.2),
      ),
      child: Column(children: [
        Text(label, style: TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w700, color: kText2)),
        const SizedBox(height: 4),
        Text('$price جنيه',
            style: TextStyle(fontFamily: kFont, fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
        const SizedBox(height: 2),
        Text(note, style: TextStyle(fontFamily: kFont, fontSize: 11.5, color: kText3)),
      ]),
    );
  }
}

/// A database failure that is not a plan refusal. Kept visually different from
/// the paywall so a real bug is never mistaken for a bill.
class DbErrorSheet extends StatelessWidget {
  final String text;
  final String? fallbackMessage;
  const DbErrorSheet({super.key, required this.text, this.fallbackMessage});

  @override
  Widget build(BuildContext ctx) {
    final shown = text.trim().isEmpty ? (fallbackMessage ?? 'حصلت مشكلة') : text.trim();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: kCream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                  width: 42, height: 4,
                  decoration: BoxDecoration(color: kCream3, borderRadius: BorderRadius.circular(99)),
                ),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: kDangerBg, shape: BoxShape.circle),
                  child: Icon(Icons.error_outline, color: kDanger, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(fallbackMessage ?? 'حصلت مشكلة',
                        style: TextStyle(fontFamily: kFont, fontSize: 17, fontWeight: FontWeight.w800, color: kNavy)),
                    Text('مش مشكلة اشتراك',
                        style: TextStyle(fontFamily: kFont, fontSize: 12, color: kText2)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(12)),
                child: SelectableText(shown,
                    style: TextStyle(fontFamily: kFont, fontSize: 12.5, height: 1.6, color: kText2)),
              ),
              const SizedBox(height: 12),
              Text('جرّب تاني، ولو المشكلة فضلت ابعت الرسالة دي للدعم.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: kFont, fontSize: 12.5, height: 1.6, color: kText2)),
              const SizedBox(height: 6),
              ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام')),
            ]),
          ),
        ),
      ),
    );
  }
}
