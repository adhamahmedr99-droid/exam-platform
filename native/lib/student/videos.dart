import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../src/core.dart';
import 'landing.dart' show showVodafonePaySheet;

class VideoLoginPage extends StatefulWidget {
  final String stage;
  const VideoLoginPage({super.key, this.stage = ''});
  @override
  State<VideoLoginPage> createState() => _VideoLoginPageState();
}

class _VideoLoginPageState extends State<VideoLoginPage> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _trySaved();
  }

  Future<void> _trySaved() async {
    final prefs = await SharedPreferences.getInstance();
    const ss = FlutterSecureStorage();
    String? u, p;
    try {
      // one-time migration: move any old plaintext credentials into the keystore, then delete them
      final ou = prefs.getString('vuser'), op = prefs.getString('vpass');
      if (ou != null && op != null) {
        await ss.write(key: 'vuser', value: ou);
        await ss.write(key: 'vpass', value: op);
      }
      await prefs.remove('vuser'); await prefs.remove('vpass');
      u = await ss.read(key: 'vuser'); p = await ss.read(key: 'vpass');
    } catch (_) {
      await prefs.remove('vuser'); await prefs.remove('vpass');
    }
    if (u != null && p != null && u.isNotEmpty) _login(u, p, quiet: true);
  }

  Future<void> _login(String u, String p, {bool quiet = false}) async {
    if (u.trim().isEmpty || p.isEmpty) { if (!quiet) toast(context, 'اكتب اسم المستخدم وكلمة السر', err: true); return; }
    setState(() => _busy = true);
    try {
      final r = await sb.rpc('video_login', params: {'p_username': u.trim(), 'p_password': p});
      if (!mounted) return;
      if (r['ok'] != true) {
        final m = {'invalid': 'اليوزر أو الباسورد مش مظبوطين.', 'inactive': 'الاشتراك ده متوقف حاليًا. كلم مدرسك.', 'throttled': 'محاولات كتير غلط. استنى ١٠ دقايق وجرّب تاني.'};
        if (!quiet) toast(context, m[r['error']] ?? 'حصلت مشكلة، جرب تاني', err: true);
        setState(() => _busy = false);
        return;
      }
      try {
        const ss = FlutterSecureStorage();
        await ss.write(key: 'vuser', value: u.trim());
        await ss.write(key: 'vpass', value: p);
      } catch (_) {}
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => VideoLibraryPage(name: r['name'] ?? '', videos: r['videos'] ?? [], stage: widget.stage)));
    } catch (_) {
      if (mounted && !quiet) { toast(context, 'حصلت مشكلة في الاتصال، جرب تاني', err: true); setState(() => _busy = false); }
      else if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('فيديوهات الشرح')),
        body: kVideosLocked ? const VideosLockedView() : ListView(padding: const EdgeInsets.all(20), children: [
          FadeSlideIn(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('دخول المشتركين', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text('ادخل باليوزر والباسورد اللي المدرس دهوملك', style: TextStyle(color: Colors.grey.shade600), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _user, textDirection: TextDirection.ltr, textAlign: TextAlign.left,
                    decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person_outline)),
                  ),
                  const SizedBox(height: 12),
                  PwField(controller: _pass, action: TextInputAction.done, onSubmit: (_) => _login(_user.text, _pass.text)),
                  const SizedBox(height: 16),
                  BusyBtn(label: 'دخول للفيديوهات', busy: _busy, onTap: () => _login(_user.text, _pass.text), icon: Icons.play_arrow),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(Icons.payments_outlined, color: kGold),
              title: const Text('لسه مش مشترك؟', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('دوس هنا عشان تدفع فودافون كاش'),
              onTap: () => showVodafonePaySheet(context),
            ),
          ),
        ]),
      ),
    );
  }
}

class VideoLibraryPage extends StatefulWidget {
  final String name;
  final List videos;
  final String stage;
  const VideoLibraryPage({super.key, required this.name, required this.videos, this.stage = ''});
  @override
  State<VideoLibraryPage> createState() => _VideoLibraryPageState();
}

class _VideoLibraryPageState extends State<VideoLibraryPage> {
  late String _filter = widget.stage;
  @override
  Widget build(BuildContext context) {
    final videos = widget.videos.where((v) => _filter.isEmpty || (v['grade'] ?? '') == _filter).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('فيديوهات الشرح')),
        body: kVideosLocked ? const VideosLockedView() : Column(children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [kNavy, kNavy2], begin: Alignment.topRight, end: Alignment.bottomLeft),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(children: [
              Text('أهلًا ${widget.name}! 👋', style: TextStyle(color: kCream, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('فيديوهات الشرح المتاحة ليك كلها هنا', style: TextStyle(color: kCream.withOpacity(0.8), fontSize: 13)),
            ]),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(padding: const EdgeInsets.only(left: 6), child: ChoiceChip(label: const Text('كل المراحل'), selected: _filter.isEmpty, onSelected: (_) => setState(() => _filter = ''))),
                ...kStages.map((st) => Padding(padding: const EdgeInsets.only(left: 6), child: ChoiceChip(label: Text(st), selected: _filter == st, onSelected: (_) => setState(() => _filter = st)))),
              ],
            ),
          ),
          Expanded(
            child: videos.isEmpty
                ? Center(child: Text('مفيش فيديوهات متاحة ليك لسه.', style: TextStyle(color: Colors.grey.shade600)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: videos.length,
                    itemBuilder: (_, i) {
                      final v = videos[i];
                      final id = ytId(v['url'] ?? '');
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(title: v['title'] ?? '', url: v['url'] ?? ''))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            if (id.isNotEmpty)
                              Image.network('https://i.ytimg.com/vi/$id/hqdefault.jpg', height: 160, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(height: 160, color: kNavy2, child: Icon(Icons.play_circle, color: kCream.withValues(alpha: 0.54), size: 48)))
                            else
                              Container(height: 120, color: kNavy2, child: Icon(Icons.play_circle, color: kCream.withValues(alpha: 0.54), size: 48)),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(children: [
                                Expanded(child: Text(v['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                                Icon(Icons.play_circle_fill, color: kTeal),
                              ]),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

class VideoPlayerPage extends StatefulWidget {
  final String title;
  final String url;
  const VideoPlayerPage({super.key, required this.title, required this.url});
  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  late final WebViewController controller;
  bool _problem = false;
  String get title => widget.title;

  // Either a link (YouTube / Drive) or a file the teacher uploaded. An uploaded
  // file arrives from video_login as a Supabase signed URL, so it has neither a
  // YouTube id nor a Drive id.
  bool get _isUpload => ytId(widget.url).isEmpty && driveId(widget.url).isEmpty;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('videoState', onMessageReceived: (m) {
        if (!mounted) return;
        if (m.message.startsWith('error') || m.message == 'slow') {
          setState(() => _problem = true);
        } else if (m.message == 'ok' && _problem) {
          setState(() => _problem = false);
        }
      });
    _open();
  }

  void _open() {
    if (_problem) setState(() => _problem = false);
    if (!_isUpload) {
      final yt = ytId(widget.url);
      final dr = driveId(widget.url);
      final embed = yt.isNotEmpty
          ? 'https://www.youtube-nocookie.com/embed/$yt?rel=0'
          : 'https://drive.google.com/file/d/$dr/preview';
      controller.loadRequest(Uri.parse(embed));
      return;
    }
    final src = const HtmlEscape().convert(widget.url);
    controller.loadHtmlString('''
<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:#000}video{width:100%;height:100%;object-fit:contain}</style>
</head><body>
<video id="v" controls playsinline preload="metadata" src="$src"></video>
<script>
var v=document.getElementById('v');
v.addEventListener('error',function(){videoState.postMessage('error');});
v.addEventListener('loadeddata',function(){videoState.postMessage('ok');});
setTimeout(function(){ if(v.readyState<2) videoState.postMessage('slow'); },15000);
</script></body></html>''');
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: Stack(children: [
          WebViewWidget(controller: controller),
          if (_problem)
            Positioned.fill(
              child: Container(
                color: kNavy.withValues(alpha: 0.96),
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.wifi_off_rounded, color: kGold, size: 44),
                    const SizedBox(height: 14),
                    Text('الفيديو مش راضي يفتح',
                        style: TextStyle(color: kCream, fontSize: 19, fontWeight: FontWeight.w800),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    Text(
                      'غالبًا اللينك انتهت صلاحيته، أو باقة الشهر بتاعة الفيديوهات خلصت. كلّم مدرسك يجدد اللينك، أو جرّب تاني بعد شوية.',
                      style: TextStyle(color: kCream.withValues(alpha: 0.85), fontSize: 14, height: 1.6),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton.icon(onPressed: _open, icon: const Icon(Icons.refresh), label: const Text('حاول تاني')),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
