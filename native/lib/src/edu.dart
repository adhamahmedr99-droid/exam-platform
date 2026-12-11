import 'package:supabase_flutter/supabase_flutter.dart';
import 'core.dart';

/// Taxonomy (stages, grades, tracks, subjects) loaded once from the database.
/// Nothing here is hardcoded except the display order of the three stages.
class EduGrade {
  final String id, nameAr, stageId;
  final bool hasTracks;
  EduGrade(this.id, this.nameAr, this.stageId, this.hasTracks);
  factory EduGrade.from(Map m) => EduGrade(
      m['id'] as String, (m['name_ar'] ?? '') as String,
      (m['stage_id'] ?? '') as String, (m['has_tracks'] ?? false) == true);
}

class EduTrack {
  final String id, nameAr;
  EduTrack(this.id, this.nameAr);
  factory EduTrack.from(Map m) =>
      EduTrack(m['id'] as String, (m['name_ar'] ?? '') as String);
}

class Edu {
  static List<EduGrade> grades = [];
  static List<EduTrack> tracks = [];
  static List<Map> subjects = [];
  static Map<String, List<String>> _gradeTracks = {};
  static bool loaded = false;

  static const stageOrder = ['primary', 'prep', 'secondary'];
  static const stageNames = {
    'primary': 'المرحلة الابتدائية',
    'prep': 'المرحلة الإعدادية',
    'secondary': 'المرحلة الثانوية',
  };

  static Future<void> load({bool force = false}) async {
    if (loaded && !force) return;
    final g = await sb.from('edu_grades').select().order('ord');
    final t = await sb.from('edu_tracks').select().order('ord');
    final gt = await sb.from('grade_tracks').select();
    final s = await sb.from('subjects').select().eq('active', true).order('ord');
    grades = (g as List).map((e) => EduGrade.from(e as Map)).toList();
    tracks = (t as List).map((e) => EduTrack.from(e as Map)).toList();
    subjects = (s as List).cast<Map>();
    _gradeTracks = {};
    for (final row in (gt as List)) {
      _gradeTracks.putIfAbsent(row['grade_id'] as String, () => [])
          .add(row['track_id'] as String);
    }
    loaded = true;
  }

  static List<EduGrade> byStage(String stageId) =>
      grades.where((g) => g.stageId == stageId).toList();

  static EduGrade? grade(String? id) {
    if (id == null) return null;
    for (final g in grades) {
      if (g.id == id) return g;
    }
    return null;
  }

  static String gradeName(String? id) => grade(id)?.nameAr ?? '';

  static String trackName(String? id) {
    for (final t in tracks) {
      if (t.id == id) return t.nameAr;
    }
    return '';
  }

  static List<EduTrack> tracksFor(String? gradeId) {
    if (gradeId == null) return const [];
    final ids = _gradeTracks[gradeId] ?? const <String>[];
    return tracks.where((t) => ids.contains(t.id)).toList();
  }

  static List<Map> subjectsFor(String? gradeId, String? trackId) {
    if (gradeId == null) return const [];
    return subjects
        .where((s) => s['grade_id'] == gradeId &&
            (s['track_id'] == null || trackId == null || s['track_id'] == trackId))
        .toList();
  }

  static Map? subject(String? id) {
    if (id == null) return null;
    for (final s in subjects) {
      if (s['id'] == id) return s;
    }
    return null;
  }

  static String subjectName(String? id) => (subject(id)?['name_ar'] ?? '') as String;
}

/// Egyptian mobile normalisation, identical to norm_phone_eg() in the database.
String normPhoneEg(String? raw) {
  if (raw == null) return '';
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return '';
  if (d.startsWith('0020')) d = d.substring(2);
  if (d.startsWith('20') && d.length == 12) return '+$d';
  if (d.startsWith('0')) return '+20${d.substring(1)}';
  return '+$d';
}

bool isValidEgMobile(String phone) => RegExp(r'^\+201[0125]\d{8}$').hasMatch(phone);

/// +201012345678 -> 01012345678, for display.
String displayPhone(String? phone) {
  if (phone == null || phone.isEmpty) return '';
  if (phone.startsWith('+20')) return '0${phone.substring(3)}';
  return phone;
}

/// Writes an audit row. Never throws: a failed log must not break the action.
Future<void> audit(String action,
    {String? entity, String? entityId, Map<String, dynamic>? details}) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null) return;
  try {
    await sb.from('audit_logs').insert({
      'teacher_id': uid,
      'actor': uid,
      'action': action,
      'entity': entity,
      'entity_id': entityId,
      'details': details ?? const <String, dynamic>{},
    });
  } catch (_) {}
}

/// Minimal CSV reader: handles quoted fields, doubled quotes, CRLF.
List<List<String>> parseCsvRows(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cur = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cur.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      row.add(cur.toString());
      cur.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cur.toString());
      cur.clear();
      if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cur.write(ch);
    }
  }
  row.add(cur.toString());
  if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
  return rows;
}

class ImportResult {
  int added = 0;
  final List<String> errors = <String>[];
}

/// Imports students from CSV text: name, phone, grade (id or exact Arabic name).
/// The first row is treated as a header when it holds no digits.
/// Phone rules are the database's: normalised to +20, unique per teacher.
Future<ImportResult> importStudentsCsv(String text) async {
  final res = ImportResult();
  final rows = parseCsvRows(text);
  if (rows.isEmpty) return res;
  var start = 0;
  if (!RegExp(r'\d').hasMatch(rows.first.join())) start = 1;
  final uid = sb.auth.currentUser!.id;
  for (var i = start; i < rows.length; i++) {
    final r = rows[i];
    if (r.length < 2) continue;
    final name = r[0].trim();
    final phone = normPhoneEg(r[1]);
    final gradeRaw = r.length > 2 ? r[2].trim() : '';
    if (name.isEmpty) continue;
    if (!isValidEgMobile(phone)) {
      res.errors.add('سطر ${i + 1}: رقم غير صالح (${r[1].trim()})');
      continue;
    }
    String? gid;
    for (final g in Edu.grades) {
      if (g.nameAr == gradeRaw || g.id == gradeRaw) gid = g.id;
    }
    try {
      await sb.from('students').insert({
        'teacher_id': uid,
        'name': name,
        'phone': phone,
        'grade_id': gid,
      });
      res.added++;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        res.errors.add('سطر ${i + 1}: الرقم مسجل قبل كده ($name)');
      } else {
        res.errors.add('سطر ${i + 1}: ${e.message}');
      }
    }
  }
  return res;
}
