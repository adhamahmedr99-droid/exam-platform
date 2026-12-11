import 'package:flutter/material.dart';
import '../src/core.dart';
import '../src/badges.dart';

/// Owner-only screen: grant, revoke or hand back the blue badge per teacher.
/// Every call is checked on the server against app_admins, so a teacher who
/// reaches this screen can read nothing and change nothing.

Future<List> loadBadgeTeachers() async {
  try {
    final r = await sb.rpc('admin_teachers');
    return r is List ? r : [];
  } catch (_) {
    return [];
  }
}

/// state: 'granted' (force the blue badge), 'revoked' (force it off),
/// 'auto' (back to the subscription rule). Returns the resulting badge.
Future<String?> saveBadgeState(String teacherId, String state) async {
  try {
    final r = await sb.rpc('admin_set_badge', params: {'p_teacher': teacherId, 'p_state': state});
    return r?.toString();
  } catch (_) {
    return null;
  }
}

Future<void> openBadgeAdmin(BuildContext ctx) => Navigator.push(
      ctx,
      MaterialPageRoute(builder: (_) => const BadgesAdminPage()),
    );

class BadgesAdminPage extends StatefulWidget {
  const BadgesAdminPage({super.key});
  @override
  State<BadgesAdminPage> createState() => _BadgesAdminPageState();
}

class _BadgesAdminPageState extends State<BadgesAdminPage> {
  List _rows = [];
  bool _loading = true;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await loadBadgeTeachers();
    if (mounted) setState(() { _rows = r; _loading = false; });
  }

  Future<void> _set(String id, String state) async {
    if (state == 'revoked') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تسحب العلامة الزرقاء؟'),
            content: const Text('المدرس مش هيبان موثّق للطلبة، وتقدر ترجعها في أي وقت.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أيوه، اسحبها')),
            ],
          ),
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy.add(id));
    final res = await saveBadgeState(id, state);
    if (!mounted) return;
    setState(() => _busy.remove(id));
    if (res == null && state != 'revoked' && state != 'auto') {
      toast(context, 'حصلت مشكلة، جرّب تاني', err: true);
    } else {
      toast(context, state == 'granted' ? 'العلامة الزرقاء اتفعّلت' : (state == 'revoked' ? 'العلامة اتشالت' : 'رجعت للتلقائي'));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('العلامة الزرقاء للمدرسين')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Card(
                    color: kCream2,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.info_outline, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'أي مدرس يخلّص ٣ شهور اشتراك مدفوعة بياخد العلامة الزرقاء لوحده. من هنا تقدر تمنحها لحد قبل كده، أو تسحبها من حد، أو ترجّعها للتلقائي.',
                            style: TextStyle(fontSize: 12.5, height: 1.7, color: kText2),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('مفيش مدرسين ظاهرين دلوقتي.', textAlign: TextAlign.center, style: TextStyle(color: kText2)),
                    ),
                  ..._rows.map((r) => _teacherCard(Map<String, dynamic>.from(r as Map))),
                ]),
              ),
      ),
    );
  }

  Widget _teacherCard(Map<String, dynamic> r) {
    final id = (r['id'] ?? '').toString();
    final name = (r['name'] ?? '').toString().trim();
    final badge = (r['badge'] ?? '').toString();
    final state = (r['state'] ?? '').toString();
    final months = (r['months'] as num?)?.toInt() ?? 0;
    final owner = badge == 'gold';
    final busy = _busy.contains(id);

    final stateLabel = state == 'granted'
        ? 'ممنوحة منك'
        : state == 'revoked'
            ? 'مسحوبة منك'
            : (months >= 3 ? 'تلقائي — عدّى ٣ شهور' : 'تلقائي — اشتراك $months شهر');

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kNavy.withOpacity(0.08),
          child: Text(name.isEmpty ? '؟' : name.substring(0, 1), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        title: Row(children: [
          Flexible(child: Text(name.isEmpty ? 'مدرس' : name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
          if (badge.isNotEmpty) ...[
            const SizedBox(width: 5),
            VerifiedBadge(kind: badge, size: 17),
          ],
        ]),
        subtitle: Text(
          owner ? 'صاحب المنصة — العلامة الذهبية' : stateLabel,
          style: TextStyle(fontSize: 12, color: kText2),
        ),
        trailing: owner || busy
            ? (busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lock_outline, size: 18))
            : PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (v) => _set(id, v),
                itemBuilder: (_) => [
                  if (badge != 'blue') const PopupMenuItem(value: 'granted', child: Text('امنح العلامة الزرقاء')),
                  if (badge == 'blue') const PopupMenuItem(value: 'revoked', child: Text('اسحب العلامة الزرقاء')),
                  if (state.isNotEmpty) const PopupMenuItem(value: 'auto', child: Text('رجّعها للتلقائي')),
                ],
              ),
      ),
    );
  }
}
