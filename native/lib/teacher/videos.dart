import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../src/core.dart';

/// Must match video_max_bytes() in migration 36: a single object is capped at
/// 50 MB (the Free plan cannot raise that), so anything bigger is refused
/// before the upload starts instead of failing halfway.
const int kMaxVideoBytes = 50 * 1024 * 1024;

class VideosTab extends StatefulWidget {
  const VideosTab({super.key});
  @override
  State<VideosTab> createState() => _VideosTabState();
}

class _VideosTabState extends State<VideosTab> {
  List _videos = [];
  List _subs = [];
  bool _loading = true;
  bool _uploading = false;
  String _stageFilter = '';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final uid = sb.auth.currentUser!.id;
      var vs = await sb.from('videos').select().eq('teacher_id', uid).order('created_at', ascending: false);
      final ss = await sb.from('video_students').select().eq('teacher_id', uid).order('created_at', ascending: false);
      // Uploaded files play through a signed URL, and those expire. Refresh the
      // ones older than 20 days every time this screen opens, so a student never
      // gets a dead link as long as the teacher opens the app once a month.
      var refreshed = false;
      for (final v in vs) {
        final path = v['storage_path'];
        if (path == null) continue;
        final at = DateTime.tryParse('${v['signed_at'] ?? ''}');
        if (at != null && DateTime.now().toUtc().difference(at).inDays < 20) continue;
        try {
          final signed = await sb.storage.from('lesson-videos').createSignedUrl(path as String, 60 * 60 * 24 * 30);
          await sb.from('videos').update({'url': signed, 'signed_at': DateTime.now().toUtc().toIso8601String()}).eq('id', v['id']);
          refreshed = true;
        } catch (_) {}
      }
      if (refreshed) vs = await sb.from('videos').select().eq('teacher_id', uid).order('created_at', ascending: false);
      if (mounted) setState(() { _videos = vs; _subs = ss; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فيديوهات الشرح')),
      body: kVideosLocked ? const VideosLockedView() : RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                AddVideoCard(uploading: _uploading, onAddLink: _addVideo, onUpload: _uploadVideo),
                SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Padding(padding: const EdgeInsets.only(left: 6), child: ChoiceChip(label: const Text('كل المراحل'), selected: _stageFilter.isEmpty, onSelected: (_) => setState(() => _stageFilter = ''))),
                      ...kStages.map((st) => Padding(padding: const EdgeInsets.only(left: 6), child: ChoiceChip(label: Text(st), selected: _stageFilter == st, onSelected: (_) => setState(() => _stageFilter = st)))),
                    ],
                  ),
                ),
                ..._videos.where((v) => _stageFilter.isEmpty || (v['grade'] ?? '') == _stageFilter).map((v) => Card(
                      child: ListTile(
                        leading: Icon(Icons.play_circle, color: v['active'] == true ? kTeal : Colors.grey, size: 30),
                        title: Text(v['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${(v['grade'] ?? '').toString().isNotEmpty ? '${v['grade']} • ' : ''}${v['url'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            icon: Icon(v['active'] == true ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                            tooltip: v['active'] == true ? 'إخفاء' : 'إظهار',
                            onPressed: () async {
                              await sb.from('videos').update({'active': v['active'] != true}).eq('id', v['id']);
                              _load();
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                            onPressed: () async {
                              final yes = await showDialog<bool>(context: context, builder: (ctx) => Directionality(textDirection: TextDirection.rtl, child: AlertDialog(title: const Text('حذف الفيديو ده؟'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('احذف'))])));
                              if (yes != true) return;
                              try {
                                final sp = v['storage_path'];
                                if (sp != null) {
                                  try { await sb.storage.from('lesson-videos').remove([sp as String]); } catch (_) {}
                                }
                                await sb.from('videos').delete().eq('id', v['id']);
                              } catch (_) { if (mounted) toast(context, 'حصلت مشكلة', err: true); }
                              _load();
                            },
                          ),
                        ]),
                      ),
                    )),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Text('الطلبة المشتركين', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text('اعمل يوزر وباسورد لكل طالب دفع الاشتراك (الدفع فودافون كاش أو إنستاباي خارج مِداد). تقدر توقف اشتراك أي طالب في أي وقت.',
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(onPressed: _addSub, icon: const Icon(Icons.person_add), label: const Text('أضف المشترك')),
                    ]),
                  ),
                ),
                ..._subs.map((s) => Card(
                      child: ListTile(
                        leading: Icon(s['active'] == true ? Icons.check_circle : Icons.pause_circle,
                            color: s['active'] == true ? kTeal : Colors.grey),
                        title: Text(s['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('اليوزر: ${s['username']}'),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => _subAction(v, s),
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'toggle', child: Text(s['active'] == true ? 'إيقاف الاشتراك' : 'تفعيل الاشتراك')),
                            const PopupMenuItem(value: 'reset', child: Text('باسورد جديد')),
                            const PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: Colors.red))),
                          ],
                        ),
                      ),
                    )),
              ]),
      ),
    );
  }

  Future<void> _addVideo() async {
    final title = TextEditingController();
    final url = TextEditingController();
    String stage = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('فيديو جديد'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الفيديو *')),
            const SizedBox(height: 10),
            TextField(controller: url, textDirection: TextDirection.ltr, textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: 'لينك الفيديو *', hintText: 'https://')),
            const SizedBox(height: 10),
            StatefulBuilder(builder: (ctx2, setS) => DropdownButtonFormField<String>(
              value: stage.isEmpty ? null : stage,
              decoration: const InputDecoration(labelText: 'المرحلة / الصف'),
              items: kStages.map((st) => DropdownMenuItem(value: st, child: Text(st, style: const TextStyle(fontSize: 13)))).toList(),
              onChanged: (v) => setS(() => stage = v ?? ''),
            )),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty || url.text.trim().isEmpty) return;
    final u = url.text.trim();
    if (ytId(u).isEmpty && driveId(u).isEmpty) {
      if (mounted) toast(context, 'اللينك لازم يكون يوتيوب أو جوجل درايف', err: true);
      return;
    }
    try {
      await sb.from('videos').insert({'teacher_id': sb.auth.currentUser!.id, 'title': title.text.trim(), 'url': u, 'grade': stage});
      _load();
      if (mounted) toast(context, 'الفيديو اتضاف');
    } catch (_) { if (mounted) toast(context, 'حصلت مشكلة', err: true); }
  }

  Future<void> _uploadVideo() async {
    final title = TextEditingController();
    String stage = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('ارفع فيديو'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الفيديو *')),
            const SizedBox(height: 10),
            StatefulBuilder(builder: (ctx2, setS) => DropdownButtonFormField<String>(
              value: stage.isEmpty ? null : stage,
              decoration: const InputDecoration(labelText: 'المرحلة / الصف'),
              items: kStages.map((st) => DropdownMenuItem(value: st, child: Text(st, style: const TextStyle(fontSize: 13)))).toList(),
              onChanged: (v) => setS(() => stage = v ?? ''),
            )),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('اختار الفيديو')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final name = title.text.trim();
    if (name.isEmpty) { if (mounted) toast(context, 'اكتب عنوان الفيديو الأول', err: true); return; }

    final picked = await FilePicker.platform.pickFiles(type: FileType.video);
    if (picked == null || picked.files.isEmpty) return;
    final f = picked.files.first;
    final mb = (f.size / (1024 * 1024)).toStringAsFixed(0);
    if (f.size > kMaxVideoBytes) {
      if (mounted) {
        toast(context,
            'الملف $mb ميجا، والحد الأقصى 50 ميجا. اضغط الفيديو (أو نزّله بجودة أقل) وجرّب تاني، أو حط لينك يوتيوب بدل الرفع.',
            err: true);
      }
      return;
    }
    final ext = (f.extension ?? 'mp4').toLowerCase();
    final mime = const {'mp4': 'video/mp4', 'm4v': 'video/mp4', 'webm': 'video/webm', 'mov': 'video/quicktime'}[ext];
    if (mime == null) {
      if (mounted) toast(context, 'الصيغة ($ext) مش مدعومة. حوّل الفيديو MP4 وجرّب تاني، أو حط لينك يوتيوب.', err: true);
      return;
    }
    final localPath = f.path;
    if (localPath == null) { if (mounted) toast(context, 'مش قادر أوصل للملف، جرّب تختاره تاني', err: true); return; }

    setState(() => _uploading = true);
    try {
      final uid = sb.auth.currentUser!.id;
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
      final bytes = await File(localPath).readAsBytes();
      await sb.storage.from('lesson-videos').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
      final signed = await sb.storage.from('lesson-videos').createSignedUrl(path, 60 * 60 * 24 * 30);
      await sb.from('videos').insert({
        'teacher_id': uid,
        'title': name,
        'url': signed,
        'grade': stage,
        'storage_path': path,
        'size_bytes': f.size,
        'mime': mime,
        'signed_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _load();
      if (mounted) toast(context, 'الفيديو اترفع وظهر للطلبة');
    } catch (_) {
      if (mounted) {
        toast(context, 'الرفع ماقدرش يكمل (غالبًا النت قطع). جرّب تاني، أو حط لينك يوتيوب بدل الرفع.', err: true);
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _addSub() async {
    final name = TextEditingController();
    final user = TextEditingController();
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مشترك جديد'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الطالب *')),
            const SizedBox(height: 10),
            TextField(controller: user, textDirection: TextDirection.ltr, textAlign: TextAlign.left,
                decoration: const InputDecoration(labelText: 'اسم المستخدم (إنجليزي من غير مسافات) *')),
            const SizedBox(height: 10),
            PwField(controller: pass, label: 'كلمة السر *'),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await sb.rpc('create_video_student', params: {
        'p_name': name.text.trim(), 'p_username': user.text.trim(), 'p_password': pass.text,
      });
      if (r['ok'] != true) {
        final m = {
          'bad_username': 'اسم المستخدم لازم يكون 3 حروف إنجليزي أو أرقام على الأقل من غير مسافات.',
          'bad_password': 'كلمة السر لازم تكون 8 حروف على الأقل.',
          'taken': 'اسم المستخدم ده متاخد، جرب اسم تاني.',
          'auth': 'سجّل دخول من الأول.',
        };
        if (mounted) toast(context, m[r['error']] ?? 'حصلت مشكلة، جرب تاني', err: true);
        return;
      }
      _load();
      if (mounted) toast(context, 'المشترك اتضاف');
    } catch (_) { if (mounted) toast(context, 'حصلت مشكلة', err: true); }
  }

  Future<void> _subAction(String action, Map s) async {
    try {
      if (action == 'toggle') {
        await sb.from('video_students').update({'active': s['active'] != true}).eq('id', s['id']);
      } else if (action == 'delete') {
        final yes = await showDialog<bool>(context: context, builder: (ctx) => Directionality(textDirection: TextDirection.rtl, child: AlertDialog(title: const Text('حذف المشترك ده؟'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('احذف'))])));
        if (yes != true) return;
        await sb.from('video_students').delete().eq('id', s['id']);
      } else if (action == 'reset') {
        final pass = TextEditingController();
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('باسورد جديد'),
              content: PwField(controller: pass, label: 'كلمة السر الجديدة'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
              ],
            ),
          ),
        );
        if (ok != true || pass.text.length < 8) { if (mounted) toast(context, 'كلمة السر لازم تكون 8 حروف على الأقل.', err: true); return; }
        final r = await sb.rpc('reset_video_student_password', params: {'p_student': s['id'], 'p_password': pass.text});
        if (r['ok'] != true) { if (mounted) toast(context, 'حصلت مشكلة', err: true); return; }
        if (mounted) toast(context, 'الباسورد اتغير');
      }
      _load();
    } catch (_) { if (mounted) toast(context, 'حصلت مشكلة', err: true); }
  }
}

/// The "add a video" card: the link path and the upload path side by side.
/// Public so a render test can check both states at a narrow phone width.
class AddVideoCard extends StatelessWidget {
  final bool uploading;
  final VoidCallback onAddLink;
  final VoidCallback onUpload;
  const AddVideoCard({super.key, required this.uploading, required this.onAddLink, required this.onUpload});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('أضف فيديو', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          Text('لينك يوتيوب "غير مدرج" أو جوجل درايف، أو ارفع الفيديو من موبايلك (لحد 50 ميجا). بيظهر للطلبة المشتركين بس.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: uploading ? null : onAddLink,
            icon: const Icon(Icons.video_library),
            label: const Text('أضف الفيديو بلينك'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: uploading ? null : onUpload,
            icon: uploading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.upload_file),
            label: Text(uploading ? 'بيترفع…' : 'ارفع فيديو من الموبايل'),
          ),
        ]),
      ),
    );
  }
}
