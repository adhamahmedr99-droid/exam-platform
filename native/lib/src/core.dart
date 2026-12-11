import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const kSupabaseUrl = 'https://lrlwdktnlmfxhpwcnskn.supabase.co';
const kSupabaseAnonKey = 'sb_publishable_nPTht0gtZDeKzJH1J4NpTA_Pfb-jbam';
const kSiteUrl = 'https://adhamahmedr99-droid.github.io/exam-platform/';
const kRunnerUrl = 'https://adhamahmedr99-droid.github.io/exam-platform/exam/';
const kVodafoneCashNumber = 'XXXXXXXXXXX';

SupabaseClient get sb => Supabase.instance.client;
final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

Future<void> initSupabase() async {
  await Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseAnonKey);
}

/// Google sign-in creates the auth user without a profiles row; make one on
/// first sign-in so the teacher name shows to students and in reports.
/// RLS (profiles_owner) allows inserting the row where auth.uid() = id.
Future<void> ensureTeacherProfile() async {
  try {
    final user = sb.auth.currentUser;
    if (user == null) return;
    final existing = await sb.from('profiles').select('id').eq('id', user.id).maybeSingle();
    if (existing != null) return;
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final name = (meta['full_name'] ?? meta['name'] ?? '').toString().trim();
    await sb.from('profiles').insert({
      'id': user.id,
      'display_name': name.isEmpty ? (user.email ?? '').split('@').first : name,
      'phone': '',
      'default_pass_pct': 50,
      'default_duration': 15,
    });
  } catch (_) {
    // Profile will be retried on next sign-in; never block login on this.
  }
}

// ---------- Theme (MEDAD / مِداد) ----------
// Old token names kept as aliases so existing screens keep compiling.
// kTeal stays the success color (per owner decision); the brand accent is kRose.
// The palette is resolved at runtime so the whole app can switch to dark mode.
// kDark is set by the theme controller before the first frame and on every toggle.
bool kDark = false;

Color _c(int light, int dark) => Color(kDark ? dark : light);

Color get kNavy        => _c(0xFF2C211B, 0xFFF1E8DC);  // ink; in dark it is the light ink/button fill
Color get kNavy2       => _c(0xFF382A22, 0xFFE7DCCB);
Color get kTeal        => _c(0xFF4E7A5E, 0xFF7FB98D);  // ok green
Color get kGold        => _c(0xFFF2B6A4, 0xFF5A443C);
Color get kMint        => _c(0xFF4E7A5E, 0xFF2F4A39);
Color get kBg          => _c(0xFFFBF3E3, 0xFF141110);  // app background
Color get kCharcoal    => _c(0xFF171923, 0xFF0F1116);

Color get kCream       => _c(0xFFFFFDF9, 0xFF1D1815);  // cards
Color get kCream2      => _c(0xFFF5EBDD, 0xFF262019);  // recessed / chips / input fill
Color get kCream3      => _c(0xFFF0E5D3, 0xFF4A3F35);
Color get kRose        => _c(0xFFD98F82, 0xFFE3A697);
Color get kRoseDeep    => _c(0xFFC2705F, 0xFFE8A08C);
Color get kBlush       => _c(0xFFF8DDD7, 0xFF3A2A26);
Color get kPeach       => _c(0xFFF2B6A4, 0xFF5A443C);
Color get kOk          => _c(0xFF4E7A5E, 0xFF7FB98D);
Color get kOkBg        => _c(0xFFE6F0E7, 0xFF1B2E22);
Color get kWarn        => _c(0xFF9A6B22, 0xFFE0B463);
Color get kWarnBg      => _c(0xFFFBEFD6, 0xFF33280F);
Color get kDanger      => _c(0xFFA5524A, 0xFFFF8B7E);
Color get kDangerBg    => _c(0xFFFAE4E0, 0xFF3A2320);
Color get kText1       => _c(0xFF2A211C, 0xFFF2EAE0);
Color get kText2       => _c(0xFF82766E, 0xFFB4A89C);
Color get kText3       => _c(0xFFA69B92, 0xFF8B8076);
Color get kHairline    => _c(0x142C211B, 0x1FFFFFFF);
Color get kHairlineSoft=> _c(0x0E2C211B, 0x14FFFFFF);

// Dark mode: one switch, every screen. The flag is read by the palette getters
// above, so flipping it and rebuilding the app repaints everything.
final ValueNotifier<bool> darkMode = ValueNotifier<bool>(false);

Future<void> loadDarkMode() async {
  try {
    final p = await SharedPreferences.getInstance();
    final v = p.getBool('medad.dark') ?? false;
    kDark = v;
    darkMode.value = v;
  } catch (_) {}
}

Future<void> setDarkMode(bool v) async {
  kDark = v;
  darkMode.value = v;
  try {
    final p = await SharedPreferences.getInstance();
    await p.setBool('medad.dark', v);
  } catch (_) {}
}

const kFont = 'IBM Plex Sans Arabic';
const kFontFallback = ['Cairo'];

ThemeData buildTheme({bool teacher = false}) {
  final base = kDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: kBg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kRose, brightness: kDark ? Brightness.dark : Brightness.light,
      primary: kNavy, secondary: kRose, surface: kBg,
    ),
    textTheme: base.textTheme.apply(fontFamily: kFont, fontFamilyFallback: kFontFallback, bodyColor: kText1, displayColor: kText1),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: kFont, fontFamilyFallback: kFontFallback),
    appBarTheme: AppBarTheme(
      backgroundColor: kBg, foregroundColor: kText1, centerTitle: true, elevation: 0, scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: kFont, fontSize: 18, fontWeight: FontWeight.w700, color: kText1),
    ),
    cardTheme: CardThemeData(
      color: kCream, elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: kHairline)),
      margin: const EdgeInsets.symmetric(vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: kCream2,
      labelStyle: TextStyle(color: kText2, fontSize: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: kHairline)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: kHairline)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: kRoseDeep, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: kNavy, foregroundColor: kCream, elevation: 0,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: kFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kNavy, minimumSize: const Size.fromHeight(54),
        side: const BorderSide(color: Color(0x2E2C211B), width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: kFont, fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: kRoseDeep, textStyle: const TextStyle(fontFamily: kFont, fontWeight: FontWeight.w700)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kNavy,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: kCream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: kCream,
      elevation: 8,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), side: BorderSide(color: kHairline)),
      textStyle: TextStyle(
          fontFamily: kFont, fontFamilyFallback: kFontFallback, color: kText1,
          fontSize: 14, fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(color: kHairline, thickness: 1, space: 1),
  );
}

// ---------- Brand ----------
// The MEDAD mark (peer's icon.svg): cream book with a peach bookmark on an
// espresso rounded square (radius 22.6% per spec).
Widget medadMark({double size = 32}) {
  return Container(
    width: size, height: size,
    decoration: BoxDecoration(
      color: kNavy,
      borderRadius: BorderRadius.circular(size * 0.226),
      boxShadow: const [BoxShadow(color: Color(0x143A2616), blurRadius: 10, offset: Offset(0, 2))],
    ),
    child: CustomPaint(size: Size.square(size), painter: const _BookTilePainter()),
  );
}

// Ports the peer's icon.svg book group (512 viewBox) onto the tile.
class _BookTilePainter extends CustomPainter {
  const _BookTilePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 512;
    canvas.scale(s);
    // pages
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(124, 112, 264, 288), const Radius.circular(34)),
      Paint()..color = const Color(0xFFFBF3E3),
    );
    // darker page edge on the right
    final edge = Path()
      ..moveTo(330, 112)
      ..lineTo(354, 112)
      ..arcToPoint(const Offset(388, 146), radius: const Radius.circular(34))
      ..lineTo(388, 366)
      ..arcToPoint(const Offset(354, 400), radius: const Radius.circular(34))
      ..lineTo(330, 400)
      ..close();
    canvas.drawPath(edge, Paint()..color = const Color(0xFFE8D9C3));
    // spine shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(146, 140, 10, 232), const Radius.circular(5)),
      Paint()..color = const Color(0x472C211B),
    );
    // peach bookmark
    final bm = Path()
      ..moveTo(248, 112)
      ..lineTo(288, 112)
      ..lineTo(288, 298)
      ..lineTo(268, 281)
      ..lineTo(248, 298)
      ..close();
    canvas.drawPath(bm, Paint()..color = const Color(0xFFF2B6A4));
    // faint text lines
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(186, 196, 120, 14), const Radius.circular(7)),
      Paint()..color = const Color(0x382C211B),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(186, 234, 80, 14), const Radius.circular(7)),
      Paint()..color = const Color(0x1F2C211B),
    );
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------- Videos locked ----------
// Adham, Dec 8: the videos section opens nothing until the access method is
// settled. One shared lock so both apps show the same thing and no list,
// playback or upload path stays reachable behind it.
const bool kVideosLocked = true;
const String kVideosLockedTitle = 'الفيديوهات مقفولة مؤقتًا';
const String kVideosLockedMsg = 'قفلنا فيديوهات الشرح مؤقتًا لحد ما نظبط طريقة الوصول. هنعلن أول ما ترجع تفتح تاني.';

Future<void> showVideosLocked(BuildContext context) async {
  await showDialog(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text(kVideosLockedTitle),
        content: const Text(kVideosLockedMsg),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
      ),
    ),
  );
}

class VideosLockedView extends StatelessWidget {
  final String note;
  const VideosLockedView({super.key, this.note = kVideosLockedMsg});
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline, size: 44, color: kText2),
            const SizedBox(height: 12),
            const Text(kVideosLockedTitle, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(note, textAlign: TextAlign.center, style: TextStyle(color: kText2, height: 1.7)),
          ]),
        ),
      ),
    );
  }
}

class BrandHeader extends StatelessWidget {
  final String subtitle;
  const BrandHeader({super.key, this.subtitle = ''});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 46, 22, 8),
      child: Column(children: [
        medadMark(size: 84),
        const SizedBox(height: 14),
        Text('مِداد', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: kText1, letterSpacing: -0.3)),
        const SizedBox(height: 3),
        const Text('MEDAD', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: Color(0xFFA98F79), letterSpacing: 3.1)),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: kText2, fontSize: 13.5, height: 1.7)),
        ],
      ]),
    );
  }
}

// Sticky page header: eyebrow lockup + page name, mark on the other side.
class MedadHeader extends StatelessWidget {
  final String title;
  const MedadHeader({super.key, required this.title});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('مِداد · MEDAD', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: kText3, letterSpacing: 1.5)),
          const SizedBox(height: 3),
          Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kText1)),
        ])),
        medadMark(size: 32),
      ]),
    );
  }
}

// ---------- Shared widgets ----------
class StatusChip extends StatelessWidget {
  final String label;
  final Color fg;
  final Color bg;
  const StatusChip(this.label, {super.key, required this.fg, required this.bg});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
      );
}

Widget okChip(String l) => StatusChip(l, fg: kOk, bg: kOkBg);
Widget warnChip(String l) => StatusChip(l, fg: kWarn, bg: kWarnBg);
Widget dangerChip(String l) => StatusChip(l, fg: kDanger, bg: kDangerBg);
Widget neutralChip(String l) => StatusChip(l, fg: kText2, bg: kCream2);

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String line;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, required this.line, this.action});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(color: kCream2, borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: kRoseDeep, size: 26),
          ),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kText1)),
          const SizedBox(height: 4),
          Text(line, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: kText2, height: 1.6)),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      ),
    );
  }
}

class PwField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final TextInputAction? action;
  final void Function(String)? onSubmit;
  const PwField({super.key, required this.controller, this.label = 'كلمة السر', this.action, this.onSubmit});
  @override
  State<PwField> createState() => _PwFieldState();
}

class _PwFieldState extends State<PwField> {
  bool _hide = true;
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      obscureText: _hide,
      textInputAction: widget.action,
      onSubmitted: widget.onSubmit,
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: IconButton(
          icon: Icon(_hide ? Icons.visibility : Icons.visibility_off, size: 20, color: kText2),
          onPressed: () => setState(() => _hide = !_hide),
        ),
      ),
    );
  }
}

void toast(BuildContext ctx, String msg, {bool err = false}) {
  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
    content: Text(msg, textAlign: TextAlign.center, style: TextStyle(color: kCream)),
    backgroundColor: err ? kDanger : kNavy,
  ));
}

class BusyBtn extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback? onTap;
  final IconData? icon;
  const BusyBtn({super.key, required this.label, required this.busy, this.onTap, this.icon});
  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: busy ? null : onTap,
      child: busy
          ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: kCream, strokeWidth: 2.4))
          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, size: 19), const SizedBox(width: 8)],
              Text(label),
            ]),
    );
  }
}

// Animated entrance wrapper (light animation for login screens)
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int delayMs;
  const FadeSlideIn({super.key, required this.child, this.delayMs = 0});
  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 340));
    _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));
    Future.delayed(Duration(milliseconds: widget.delayMs), () { if (mounted) _c.forward(); });
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _fade, child: SlideTransition(position: _slide, child: widget.child));
}

// ---------- Helpers ----------
String token6() {
  const a = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(6, (_) => a[r.nextInt(a.length)]).join();
}
String newToken() => token6() + token6();

String ytId(String url) {
  final m = RegExp(r'(?:youtube\.com/(?:watch\?[^#]*v=|shorts/|embed/)|youtu\.be/)([\w-]{6,})').firstMatch(url);
  return m == null ? '' : m.group(1)!;
}
String driveId(String url) {
  final m = RegExp(r'drive\.google\.com/file/d/([\w-]+)').firstMatch(url);
  return m == null ? '' : m.group(1)!;
}

String fmtDur(int min) => '$min دقيقة';
String pct(num a, num b) => b == 0 ? '0%' : '${(a / b * 100).round()}%';

// Arabic date from const lists (no intl locale init needed): الاثنين، 30 نوفمبر
const kWeekdaysAr = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const kMonthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
String arabicDate(DateTime d) => '${kWeekdaysAr[d.weekday - 1]}، ${d.day} ${kMonthsAr[d.month - 1]}';
String greetingFor(DateTime d) {
  final h = d.hour;
  if (h >= 5 && h < 12) return 'صباح الفل';
  if (h >= 12 && h < 17) return 'أهلاً بيك';
  return 'مساء الخير';
}

// ---------- Grade stages ----------
const kStages = [
  'الصف الرابع الابتدائي',
  'الصف الخامس الابتدائي',
  'الصف السادس الابتدائي',
  'الصف الأول الإعدادي',
  'الصف الثاني الإعدادي',
  'الصف الثالث الإعدادي',
];

// ---------- WhatsApp ----------
String waPhone(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('0020')) d = d.substring(2);
  if (d.startsWith('0')) d = '2$d';
  return d;
}
Uri waLink(String phone, String text) =>
    Uri.parse('https://wa.me/${waPhone(phone)}?text=${Uri.encodeComponent(text)}');

// ---------- In-app update checker ----------
// Fetches app-version.json from the site; if a newer versionCode exists, offers
// a one-tap update (downloads the APK; installs over the current app - no uninstall).
const kVersionUrl = 'https://adhamahmedr99-droid.github.io/exam-platform/app-version.json';
Future<void> checkForUpdate(String appKey) async {
  try {
    await Future.delayed(const Duration(milliseconds: 1500));
    final context = navKey.currentContext;
    if (context == null) return;
    final info = await PackageInfo.fromPlatform();
    final res = await http.get(Uri.parse(kVersionUrl)).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return;
    final j = jsonDecode(res.body);
    if (j is! Map || j[appKey] is! Map) return;
    var m = j[appKey] as Map;
    // Per-ABI entries (v4.0.1+): pick the entry for this phone's best ABI, else use the top-level entry.
    try {
      final abis = ((await const MethodChannel('exam/abi').invokeMethod<List<dynamic>>('supportedAbis')) ?? []).map((e) => '$e').toList();
      final per = m['abis'];
      if (per is Map) {
        for (final a in abis) {
          if (per[a] is Map) { m = {...m, ...(per[a] as Map)}; break; }
        }
      }
    } catch (_) {/* no channel: fall back to top-level entry */}
    final latest = (m['versionCode'] as num?)?.toInt() ?? 0;
    final current = int.tryParse(info.buildNumber) ?? 0;
    if (latest <= current || !context.mounted) return;
    final url = m['apk']?.toString() ?? '';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(textDirection: TextDirection.rtl, child: _UpdateDialog(url: url, versionName: '${m['versionName'] ?? ''}', sha256: '${m['sha256'] ?? ''}')),
    );
  } catch (_) {/* offline or no update info: stay quiet */}
}


// ---------- About us ----------
class AboutPage extends StatelessWidget {
  final bool teacher;
  const AboutPage({super.key, this.teacher = false});
  Widget _sec(String t, String body, IconData ic) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Icon(ic, color: kRoseDeep), const SizedBox(width: 8), Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))]),
            const SizedBox(height: 8),
            Text(body, style: TextStyle(height: 1.8, fontSize: 14, color: kText2)),
          ]),
        ),
      );
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('عن مِداد')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: BrandHeader())),
          _sec('إحنا مين', 'مِداد مكان بسيط للمدرسين والطلبة: المدرس بيعمل الامتحانات ويبعت الكود، والطالب بيحل من موبايله في أي وقت من غير تسجيل حساب.', Icons.auto_stories),
          _sec('للطلبة', 'اكتب الكود اللي مدرسك بعتهولك وابدأ الامتحان. إجاباتك بتتحفظ تلقائيًا، وتقدر تشوف فيديوهات الشرح وتختار مرحلتك من رابعة ابتدائي لحد تالتة إعدادي وتسأل بوت الأسئلة.', Icons.school_outlined),
          _sec('للمدرسين', 'اعمل امتحانك بإيدك أو من ملف أو من صورة، ووزّع أكواد أو لينك مفتوح، وتابع النتايج والتحليلات، وضيف فيديوهات للمشتركين بس.', Icons.edit_note),
          _sec('التحديثات', 'التطبيق بيشوف لو في نسخة جديدة أول ما تفتحه، وبيقولك. المحتوى (الامتحانات والفيديوهات والأسئلة) بيتحدث لوحده من غير ما تنزّل حاجة.', Icons.system_update),
          _sec('خصوصيتك', 'بنحفظ بس اللي لازم عشان الامتحان يشتغل: اسم الطالب وإجاباته. مفيش إعلانات ومش بنبيع أي بيانات.', Icons.lock_outline),
        ]),
      ),
    );
  }
}


class _UpdateDialog extends StatefulWidget {
  final String url, versionName, sha256;
  const _UpdateDialog({required this.url, required this.versionName, this.sha256 = ''});
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _started = false;
  int _pct = 0;
  String _msg = '';
  bool _failed = false;

  void _go() {
    setState(() { _started = true; _failed = false; _msg = 'جاري تنزيل التحديث…'; _pct = 0; });
    try {
      OtaUpdate().execute(widget.url, destinationFilename: 'manassa-update.apk', sha256checksum: widget.sha256.isEmpty ? null : widget.sha256).listen((e) {
        if (!mounted) return;
        switch (e.status) {
          case OtaStatus.DOWNLOADING:
            setState(() { _pct = int.tryParse(e.value ?? '') ?? _pct; _msg = 'جاري تنزيل التحديث… $_pct%'; });
            break;
          case OtaStatus.INSTALLING:
            setState(() => _msg = 'اضغط "تثبيت" في الشاشة اللي ظهرت. لو اتسألت، اسمح بالتثبيت من التطبيق ده.');
            break;
          case OtaStatus.INSTALLATION_DONE:
            Navigator.of(context).maybePop();
            break;
          case OtaStatus.CHECKSUM_ERROR:
            setState(() { _failed = true; _msg = 'الملف اللي نزل مش سليم، جرّب تاني.'; });
            break;
          case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
            setState(() { _failed = true; _msg = 'محتاج تسمح للتطبيق بتثبيت التحديثات من الإعدادات، وبعدها جرّب تاني.'; });
            break;
          default:
            setState(() { _failed = true; _msg = 'التحديث ماتنزلش. اتأكد من النت وجرّب تاني، أو حمّله من اللينك.'; });
        }
      }, onError: (_) { if (mounted) setState(() { _failed = true; _msg = 'التحديث ماتنزلش. اتأكد من النت وجرّب تاني، أو حمّله من اللينك.'; }); });
    } catch (_) {
      setState(() { _failed = true; _msg = 'التحديث ماتنزلش. جرّب تاني.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('في تحديث جديد'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_started ? _msg : 'النسخة ${widget.versionName} متاحة. التحديث بينزل جوه التطبيق وبيتثبت فوق الحالي، من غير ما تمسح التطبيق ولا تضيع أي بيانات.', style: const TextStyle(height: 1.7)),
        if (_started && !_failed) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(value: _pct > 0 ? _pct / 100 : null, minHeight: 8, color: kRoseDeep, backgroundColor: kCream3, borderRadius: BorderRadius.circular(999)),
        ],
      ]),
      actions: [
        if (!_started || _failed) TextButton(onPressed: () => Navigator.pop(context), child: const Text('بعدين')),
        if (_failed) TextButton(onPressed: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication), child: const Text('حمّل من اللينك')),
        if (!_started || _failed) ElevatedButton(onPressed: _go, style: ElevatedButton.styleFrom(minimumSize: const Size(110, 46)), child: Text(_failed ? 'جرّب تاني' : 'حدّث دلوقتي')),
      ],
    );
  }
}


/// Root frame: RTL, themed background, and a centred content column on wide
/// screens so the app does not stretch edge to edge on tablets.
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: ColoredBox(
          color: kBg,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: child,
            ),
          ),
        ),
      );
}

// ---------- Install analytics: one row per install, first open ----------
// Privacy: a random id generated on the device, the app name and the version.
// No device fingerprint, no advertising id, no location from the phone. The
// server derives country/city from the request IP and keeps nothing else.
Future<void> pingInstallOnce(String app) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('medad_install_id_v1');
    if (id == null || id.length < 32) {
      final rnd = Random.secure();
      id = List<int>.generate(16, (_) => rnd.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await prefs.setString('medad_install_id_v1', id);
    }
    final info = await PackageInfo.fromPlatform();
    await sb
        .rpc('log_install', params: {
          'p_install_id': id,
          'p_app': app,
          'p_version': '${info.version}+${info.buildNumber}',
        })
        .timeout(const Duration(seconds: 10));
  } catch (_) {
    // Silent on purpose: a dead network must never block or slow app start.
  }
}
