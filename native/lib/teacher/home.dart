import 'package:flutter/material.dart';
import '../src/core.dart';
import '../src/badges.dart';
import 'exams.dart';
import 'videos.dart';
import 'settings.dart';
import 'students.dart';
import 'groups.dart';
import 'codes.dart';
import 'tracking.dart';
import 'results.dart';
import 'analytics.dart';
import 'reports.dart';
import 'faqs.dart';

class TeacherHome extends StatefulWidget {
  const TeacherHome({super.key});
  @override
  State<TeacherHome> createState() => _TeacherHomeState();
}

class _TeacherHomeState extends State<TeacherHome> {
  int _tab = 0;

  void _go(int i) {
    setState(() => _tab = i);
    // Videos are locked: the tab shows the locked view and tapping says why.
    if (i == 2) showVideosLocked(context);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardTab(onGoToTab: _go),
      const ExamsTab(),
      const VideosTab(),
      const MoreTab(),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Stack(children: [
          Positioned.fill(child: IndexedStack(index: _tab, children: pages)),
          Positioned(
            left: 14, right: 14,
            bottom: 10 + MediaQuery.paddingOf(context).bottom,
            child: _MedadNav(index: _tab, onTap: _go),
          ),
        ]),
      ),
    );
  }
}

// Floating capsule nav (MEDAD shell). Always visible; opaque fill per the
// low-end fallback in the spec (no BackdropFilter).
class _MedadNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _MedadNav({required this.index, required this.onTap});

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'الرئيسية'),
    (Icons.assignment_outlined, Icons.assignment_rounded, 'الامتحانات'),
    (Icons.lock_outline, Icons.lock_rounded, 'الفيديوهات'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: kCream.withOpacity(0.96),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: kHairline),
        boxShadow: const [
          BoxShadow(color: Color(0x0D3A2616), blurRadius: 2, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x0F3A2616), blurRadius: 10, offset: Offset(0, 2)),
          BoxShadow(color: Color(0x143A2616), blurRadius: 34, offset: Offset(0, 14)),
        ],
      ),
      child: Row(children: [
        for (var i = 0; i < _items.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: i == index ? kBlush : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(i == index ? _items[i].$2 : _items[i].$1, size: 21, color: i == index ? kRoseDeep : kText2),
                  const SizedBox(height: 2),
                  Text(_items[i].$3, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: i == index ? kRoseDeep : kText2)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class DashboardTab extends StatefulWidget {
  final void Function(int)? onGoToTab;
  const DashboardTab({super.key, this.onGoToTab});
  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  String _name = '';
  int _exams = 0, _published = 0, _students = 0, _scheduled = 0, _drafts = 0;
  double? _avgPct;
  Map? _featured;
  List _recent = [];
  String? _badge;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    myBadge().then((v) { if (mounted) setState(() => _badge = v); });
    try {
      final uid = sb.auth.currentUser!.id;
      final prof = await sb.from('profiles').select().eq('id', uid).maybeSingle();
      final allExams = await sb.from('exams').select('id, published, status').eq('teacher_id', uid);
      final students = await sb.from('students').select('id').eq('teacher_id', uid).count();
      final recent = await sb.from('exams').select('id, title, subject, grade, duration_min, published, created_at')
          .eq('teacher_id', uid).order('created_at', ascending: false).limit(3);
      final feat = await sb.from('exams').select('id, title, subject, grade, duration_min')
          .eq('teacher_id', uid).eq('published', true).order('created_at', ascending: false).limit(1);
      double? avg;
      try {
        final subs = await sb.from('submissions').select('auto_score, auto_total').limit(500);
        num s = 0, t = 0;
        for (final r in subs as List) {
          s += (r['auto_score'] as num?) ?? 0;
          t += (r['auto_total'] as num?) ?? 0;
        }
        if (t > 0) avg = s / t * 100;
      } catch (_) {/* no submissions readable: show dash */}
      if (mounted) setState(() {
        _name = (prof?['display_name'] ?? '') as String;
        _exams = (allExams as List).length;
        _published = allExams.where((e) => e['published'] == true).length;
        _scheduled = allExams.where((e) => e['status'] == 'scheduled').length;
        _drafts = allExams.where((e) => e['status'] == 'draft').length;
        _students = students.count;
        _avgPct = avg;
        _featured = (feat as List).isEmpty ? null : feat.first;
        _recent = recent;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        color: kRoseDeep,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
          const MedadHeader(title: 'الرئيسية'),
          // Greeting hero
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [kCream, kBlush],
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: kHairline),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(arabicDate(now), style: TextStyle(fontSize: 12.5, color: kText2)),
              const SizedBox(height: 6),
              Row(children: [
                Flexible(
                  child: Text(
                    _name.isEmpty ? greetingFor(now) : '${greetingFor(now)} يا أستاذ $_name',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: kText1, letterSpacing: -0.4),
                  ),
                ),
                if (_badge != null) ...[const SizedBox(width: 6), VerifiedBadge(kind: _badge!, size: 21)],
              ]),
              const SizedBox(height: 4),
              Text('نورت مِداد، مستعد نكمل رحلتنا التعليمية؟', style: TextStyle(fontSize: 13.5, color: kText2, height: 1.6)),
            ]),
          ),
          const SizedBox(height: 10),
          // Featured card: latest published exam, else create-first
          _featuredCard(),
          const SizedBox(height: 10),
          // Quick actions
          Row(children: [
            _quickAction(Icons.add_rounded, 'امتحان جديد', () async {
              final made = await Navigator.push(context, MaterialPageRoute(builder: (_) => const ExamFormPage()));
              if (made != null && mounted) {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => ExamDetailPage(exam: made)));
                _load();
              }
            }),
            _quickAction(Icons.groups_outlined, 'الطلبة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StudentsPage()))),
            _quickAction(Icons.class_outlined, 'الفصول', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupsPage()))),
            _quickAction(Icons.key_outlined, 'الأكواد', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CodesPage()))),
            _quickAction(Icons.bar_chart_rounded, 'التحليلات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsPage()))),
          ]),
          const SizedBox(height: 16),
          const Text('أرقامك', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_loading)
            _statsSkeleton()
          else
            GridView(
              shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 82),
              children: [
                _stat('$_exams', 'امتحانات', false),
                _stat('$_published', 'منشور', false),
                _stat('$_scheduled', 'مجدولة', false),
                _stat('$_drafts', 'مسودات', false),
                _stat('$_students', 'طلبة', false),
                _stat(_avgPct == null ? '—' : '${_avgPct!.round()}%', 'متوسط الدرجات', true),
              ],
            ),
          const SizedBox(height: 16),
          Row(children: [
            const Expanded(child: Text('آخر الامتحانات', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700))),
            GestureDetector(
              onTap: () => widget.onGoToTab?.call(1),
              child: Text('كل الامتحانات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kRoseDeep)),
            ),
          ]),
          const SizedBox(height: 8),
          if (!_loading && _recent.isEmpty)
            const EmptyState(
              icon: Icons.assignment_outlined,
              title: 'مفيش امتحانات لسه',
              line: 'اعمل أول امتحان من زرار "امتحان جديد" فوق.',
            )
          else
            Card(
              child: Column(children: [
                for (var i = 0; i < _recent.length; i++) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    title: Text(_recent[i]['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    subtitle: Text('${_recent[i]['subject'] ?? ''} · ${_recent[i]['grade'] ?? ''}', style: TextStyle(fontSize: 12.5, color: kText2)),
                    trailing: _recent[i]['published'] == true ? okChip('منشور') : neutralChip('مسودة'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExamDetailPage(exam: _recent[i]))).then((_) => _load()),
                  ),
                ],
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _featuredCard() {
    if (_loading) {
      return Container(width: double.infinity, height: 120,
          decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(26)));
    }
    if (_featured == null) {
      return GestureDetector(
        onTap: () async {
          final made = await Navigator.push(context, MaterialPageRoute(builder: (_) => const ExamFormPage()));
          if (made != null && mounted) _load();
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('لسه مفيش امتحان منشور', style: TextStyle(fontSize: 12.5, color: kText2)),
            SizedBox(height: 6),
            Text('اعمل أول امتحان وانشره', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kCream)),
            SizedBox(height: 6),
            Row(children: [Text('ابدأ دلوقتي', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kPeach)), Icon(Icons.chevron_left, color: kPeach, size: 18)]),
          ]),
        ),
      );
    }
    final e = _featured!;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExamDetailPage(exam: e))).then((_) => _load()),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('أحدث امتحان منشور', style: TextStyle(fontSize: 12.5, color: kText2)),
          const SizedBox(height: 6),
          Text(e['title'] ?? '', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kCream)),
          const SizedBox(height: 6),
          Text('${e['subject'] ?? ''} · ${e['grade'] ?? ''} · ${e['duration_min']} دقيقة', style: TextStyle(fontSize: 12.5, color: kCream3)),
          const SizedBox(height: 8),
          Row(children: [Text('أكواد الطلبة ومتابعتهم', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kPeach)), Icon(Icons.chevron_left, color: kPeach, size: 18)]),
        ]),
      ),
    );
  }

  Widget _quickAction(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: kCream,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kHairline),
            ),
            child: Column(children: [
              Container(
                width: 38, height: 38,
                decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: kRoseDeep, size: 20),
              ),
              const SizedBox(height: 8),
              Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _stat(String value, String label, bool accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: accent ? kBlush : kCream,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent ? const Color(0x33C2705F) : kHairline),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(value, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: accent ? kRoseDeep : kText1, height: 1.1)),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(fontSize: 12.5, color: kText2)),
      ]),
    );
  }

  Widget _statsSkeleton() {
    Widget box() => Container(height: 78, decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(20)));
    return GridView(
      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 82),
      children: [box(), box(), box(), box()],
    );
  }
}

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = <(String, List<(String, String, IconData, Widget)>)>[
      ('الطلبة', [
        ('الطلبة', 'سجل طلبتك وأرقام أولياء الأمور', Icons.groups_outlined, const StudentsPage()),
        ('أكواد الطلبة', 'أكواد مرة واحدة ولينك مفتوح', Icons.key_outlined, const CodesPage()),
        ('متابعة الطلبة', 'مين دخل، مين لسه، ووقت الحل', Icons.visibility_outlined, const TrackingPage()),
      ]),
      ('النتائج', [
        ('النتايج وتصحيح المقال', 'الدرجات والتصحيح اليدوي', Icons.fact_check_outlined, const ResultsPage()),
        ('التحليلات', 'مستوى الطلبة والسؤال الأصعب', Icons.bar_chart_rounded, const AnalyticsPage()),
        ('تقارير أولياء الأمور', 'تقرير جاهز لكل طالب', Icons.assignment_ind_outlined, const ReportsPage()),
      ]),
      ('إعدادات', [
        ('بوت الأسئلة المتكررة', 'ردود جاهزة على أسئلة طلبتك', Icons.smart_toy_outlined, const FaqsPage()),
        ('الإعدادات', 'حسابك وتفضيلاتك', Icons.settings_outlined, const SettingsTab()),
        ('عن مِداد', 'القصة والخصوصية', Icons.menu_book_outlined, const AboutPage(teacher: true)),
      ]),
    ];
    return Scaffold(
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
        const MedadHeader(title: 'المزيد'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              medadMark(size: 44),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('مِداد', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                SizedBox(height: 2),
                Text('منصة تعليمية · امتحانات ونتايج ومتابعة', style: TextStyle(fontSize: 12.5, color: kText2)),
              ])),
            ]),
          ),
        ),
        for (final g in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(g.$1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kText2)),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Column(children: [
              for (var i = 0; i < g.$2.length; i++) ...[
                if (i > 0) const Divider(indent: 66, endIndent: 16),
                _menuRow(context, g.$2[i]),
              ],
            ]),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text('الحساب', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kText2)),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
            leading: Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: kDangerBg, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.logout_rounded, color: kDanger, size: 20),
            ),
            title: Text('تسجيل الخروج', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kDanger)),
            subtitle: Text('هتحتاج تسجل دخول تاني', style: TextStyle(fontSize: 12.5, color: kText2)),
            onTap: () async { await sb.auth.signOut(); },
          ),
        ),
      ]),
    );
  }

  Widget _menuRow(BuildContext context, (String, String, IconData, Widget) it) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      leading: Container(
        width: 38, height: 38,
        decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(12)),
        child: Icon(it.$3, color: kRoseDeep, size: 20),
      ),
      title: Text(it.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      subtitle: Text(it.$2, style: TextStyle(fontSize: 12.5, color: kText2)),
      trailing: Icon(Icons.chevron_left, color: kText3, size: 20),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => it.$4)),
    );
  }
}
