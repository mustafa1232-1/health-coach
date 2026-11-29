import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config.dart';

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  final int? status;
  final String code;
  final String? message;
  ApiException(this.status, this.code, [this.message]);
  @override
  String toString() => code;
}

class Api {
  final Dio dio;
  String? token;
  void Function()? onUnauthorized;

  Api()
      : dio = Dio(BaseOptions(
          baseUrl: '${AppConfig.apiUrl}/api',
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 60),
          sendTimeout: const Duration(minutes: 10),
        )) {
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (token != null) o.headers['Authorization'] = 'Bearer $token';
      h.next(o);
    }));
  }

  /// Adds the auth token to a file URL so images / videos / downloads work without headers.
  String authUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    if (!url.contains('/api/files/') || token == null) return url;
    return '$url${url.contains('?') ? '&' : '?'}token=$token';
  }

  ApiException _err(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (e.response?.statusCode == 401) onUnauthorized?.call();
      if (d is Map && d['error'] != null) return ApiException(e.response?.statusCode, d['error'].toString(), d['message']?.toString());
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) return ApiException(null, 'network_error');
      return ApiException(e.response?.statusCode, 'server_error');
    }
    return ApiException(null, 'unknown_error');
  }

  Future<T> _wrap<T>(Future<Response> f) async {
    try {
      final r = await f;
      return r.data as T;
    } catch (e) {
      throw _err(e);
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) => _wrap(dio.get(path, queryParameters: query));
  Future<dynamic> post(String path, [Object? data]) => _wrap(dio.post(path, data: data ?? {}));
  Future<dynamic> put(String path, [Object? data]) => _wrap(dio.put(path, data: data ?? {}));
  Future<dynamic> patch(String path, [Object? data]) => _wrap(dio.patch(path, data: data ?? {}));
  Future<dynamic> delete(String path) => _wrap(dio.delete(path));

  Future<dynamic> upload(String path, {required Map<String, dynamic> fields, Map<String, List<MultipartFile>> files = const {}, String method = 'POST', void Function(double)? onProgress}) {
    final form = FormData();
    fields.forEach((k, v) {
      if (v != null) form.fields.add(MapEntry(k, v.toString()));
    });
    files.forEach((k, list) {
      for (final f in list) {
        form.files.add(MapEntry(k, f));
      }
    });
    return _wrap(dio.request(path,
        data: form,
        options: Options(method: method),
        onSendProgress: onProgress == null ? null : (s, t) => onProgress(t > 0 ? s / t : 0)));
  }
}

final apiProvider = Provider<Api>((ref) => Api());
