import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// يتصل بالخدمة الخلفية التي تتولى إرسال رسائل WhatsApp عبر Meta Cloud API.
class WhatsappGatewayService {
  WhatsappGatewayService({Dio? dio, FlutterSecureStorage? storage})
      : _dio = dio ?? Dio(),
        _storage = storage ?? const FlutterSecureStorage();

  final Dio _dio;
  final FlutterSecureStorage _storage;

  Future<void> saveToken(String token) =>
      _storage.write(key: 'whatsapp_backend_token', value: token.trim());

  Future<String> readToken() async =>
      await _storage.read(key: 'whatsapp_backend_token') ?? '';

  Future<void> testConnection({
    required String baseUrl,
    required String token,
  }) async {
    final response = await _dio.get(
      '${_normalize(baseUrl)}/health',
      options: Options(
        headers: token.trim().isEmpty
            ? const {}
            : {'Authorization': 'Bearer ${token.trim()}'},
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    if (response.statusCode != 200) {
      throw StateError('الخدمة الخلفية لم تؤكد جاهزيتها');
    }
  }

  Future<void> send({
    required String baseUrl,
    required String token,
    required String phone,
    required String name,
    required String message,
    required String template,
  }) async {
    await _dio.post(
      '${_normalize(baseUrl)}/v1/whatsapp/messages',
      data: {
        'to': phone,
        'recipient_name': name,
        'message': message,
        'template': template,
      },
      options: Options(
        headers: {
          'Authorization': 'Bearer ${token.trim()}',
          'Content-Type': 'application/json',
        },
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
  }

  String _normalize(String value) => value.trim().replaceFirst(RegExp(r'/+$'), '');
}
