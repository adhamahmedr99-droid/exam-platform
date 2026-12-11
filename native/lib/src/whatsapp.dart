import 'dart:convert';
import 'package:http/http.dart' as http;
import 'core.dart';

/// One provider interface for student invitations. Today the only real route is
/// the official WhatsApp Cloud API; nothing else is allowed to send on the
/// platform's behalf. When credentials are missing the provider reports itself
/// as not configured and refuses to send rather than pretending.
abstract class InviteProvider {
  bool get configured;
  String get statusLine;

  /// Returns the provider message id on success. Throws [ProviderNotConfigured]
  /// when the platform has no credentials, and [ProviderError] otherwise.
  Future<String> send({required String phone, required String body});
}

class ProviderNotConfigured implements Exception {
  final String message;
  ProviderNotConfigured(this.message);
}

class ProviderError implements Exception {
  final String message;
  ProviderError(this.message);
}

/// WhatsApp Cloud API. Credentials are read from [WhatsAppConfig], which the
/// teacher's row carries once the Meta account is verified. Until then
/// [configured] is false and every send is refused with a plain reason.
class CloudApiProvider implements InviteProvider {
  final WhatsAppConfig config;
  CloudApiProvider(this.config);

  @override
  bool get configured => config.isComplete;

  @override
  String get statusLine => configured
      ? 'الإرسال التلقائي متوصل'
      : 'الإرسال التلقائي مش متوصل لسه. ابعت الدعوات بواتساب من موبايلك، وكل دعوة بتتسجل هنا.';

  @override
  Future<String> send({required String phone, required String body}) async {
    if (!configured) {
      throw ProviderNotConfigured('WhatsApp Cloud API credentials are not set up yet');
    }
    final uri = Uri.parse('https://graph.facebook.com/v20.0/${config.phoneNumberId}/messages');
    final res = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer ${config.token}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'messaging_product': 'whatsapp',
        'to': phone,
        'type': 'text',
        'text': {'preview_url': true, 'body': body},
      }),
    ).timeout(const Duration(seconds: 20));
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final id = (decoded['messages'] as List?)?.firstOrNull?['id'] as String?;
      if (id == null || id.isEmpty) throw ProviderError('no message id returned');
      return id;
    }
    final err = (decoded['error'] as Map?)?['message']?.toString() ?? 'http ${res.statusCode}';
    throw ProviderError(err);
  }
}

class WhatsAppConfig {
  final String? phoneNumberId;
  final String? token;
  const WhatsAppConfig({this.phoneNumberId, this.token});
  bool get isComplete => (phoneNumberId ?? '').isNotEmpty && (token ?? '').isNotEmpty;
}

/// Sends invitations and records what actually happened. A row only reaches
/// 'sent' when the provider returned a message id; everything else is 'failed'
/// with the reason, or 'manual' when the teacher sent it from his own phone.
class InviteSender {
  final InviteProvider provider;
  InviteSender(this.provider);

  Future<DeliveryResult> sendOne({
    required String examId,
    required String codeId,
    String? studentId,
    required String phone,
    required String body,
  }) async {
    final row = await sb.from('message_deliveries').insert({
      'exam_id': examId,
      'code_id': codeId,
      'student_id': studentId,
      'to_phone': phone,
      'body': body,
      'status': 'sending',
      'teacher_id': sb.auth.currentUser!.id,
    }).select().single();
    try {
      final id = await provider.send(phone: phone, body: body);
      await sb.from('message_deliveries').update({
        'status': 'sent',
        'provider_message_id': id,
        'updated_at': DateTime.now().toIso8601String(),
        'attempts': 1,
      }).eq('id', row['id']);
      return DeliveryResult(row['id'] as String, true, null);
    } on ProviderNotConfigured catch (e) {
      await _fail(row['id'] as String, 'not_configured', e.message);
      return DeliveryResult(row['id'] as String, false, e.message);
    } on ProviderError catch (e) {
      await _fail(row['id'] as String, 'provider_error', e.message);
      return DeliveryResult(row['id'] as String, false, e.message);
    } catch (e) {
      await _fail(row['id'] as String, 'unknown', e.toString());
      return DeliveryResult(row['id'] as String, false, e.toString());
    }
  }

  /// The teacher tapped WhatsApp on his own phone. Recorded as manual: it is a
  /// record of intent, never a claim that the message arrived.
  Future<void> recordManual({
    required String examId,
    required String codeId,
    String? studentId,
    required String phone,
    required String body,
  }) async {
    await sb.from('message_deliveries').insert({
      'exam_id': examId,
      'code_id': codeId,
      'student_id': studentId,
      'to_phone': phone,
      'body': body,
      'status': 'manual',
      'teacher_id': sb.auth.currentUser!.id,
    });
  }

  Future<void> _fail(String id, String code, String message) async {
    await sb.from('message_deliveries').update({
      'status': 'failed',
      'error': '$code: $message',
      'attempts': 1,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', id);
  }
}

class DeliveryResult {
  final String id;
  final bool sent;
  final String? error;
  const DeliveryResult(this.id, this.sent, this.error);
}
