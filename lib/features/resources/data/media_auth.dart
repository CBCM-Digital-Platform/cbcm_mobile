import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/storage/secure_storage_provider.dart';
import '../../../core/storage/storage_keys.dart';
import '../../../env/env_config.dart';

class MediaSource {
  const MediaSource(this.uri, this.headers);
  final Uri uri;
  final Map<String, String> headers;
}

/// Builds an authenticated stream address on THIS app's own server only.
class MediaAuth {
  MediaAuth(this._ref);
  final Ref _ref;

  int? _exp(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final e = (jsonDecode(payload) as Map)['exp'];
      return e is num ? e.toInt() : null;
    } catch (_) {
      return null;
    }
  }

  bool _expiresSoon(String token) {
    final exp = _exp(token);
    if (exp == null) return true;
    final left = exp - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return left < 120;
  }

  Future<MediaSource> sourceFor(String path) async {
    final storage = _ref.read(secureStorageProvider);
    var token = await storage.read(StorageKeys.accessToken);

    if (token == null || _expiresSoon(token)) {
      // The shared Dio renews an expired token on a 401 and retries.
      try {
        await _ref.read(dioProvider).get(ApiEndpoints.session);
      } on DioException catch (e) {
        throw apiExceptionFromDio(e);
      }
      token = await storage.read(StorageKeys.accessToken);
    }
    if (token == null) throw StateError('Not signed in');

    final base = EnvConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return MediaSource(
      Uri.parse('$base$path'),
      {'Authorization': 'Bearer $token'},
    );
  }
}

final mediaAuthProvider = Provider<MediaAuth>((ref) => MediaAuth(ref));
