import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:stok_anandam/core/auth/current_user_store.dart';
import '../routing/app_router.dart';
import '../../injection.dart';
import '../../token_storage.dart';

class AuthRefreshInterceptor extends QueuedInterceptor {
  AuthRefreshInterceptor(this._dio);
  final Dio _dio;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final status = err.response?.statusCode;
    final responseData = err.response?.data;
    final requestOptions = err.requestOptions;
    final path = requestOptions.uri.path;
    final isAuthEndpoint =
        path.contains('auth/refresh') || path.contains('auth/login');

    // Akun dinonaktifkan (403). Pesan bisa berada di top-level atau di dalam
    // wrapper `data` — backend memakai keduanya pada endpoint berbeda.
    final message = _extractMessage(responseData)?.toLowerCase() ?? '';
    final isDeactivated = status == 403 &&
        (message.contains('dinonaktifkan') ||
            message.contains('deactivated') ||
            message.contains('disabled'));

    if (isDeactivated) {
      await _forceLogout(toAccessDenied: true);
      return handler.reject(err);
    }

    // Jangan logout karena 401 dari endpoint auth itu sendiri:
    // - login 401 = kredensial salah (ditampilkan oleh AuthBloc),
    // - refresh 401 = sesi memang sudah berakhir (ditangani pemanggil).
    if (isAuthEndpoint) {
      return handler.next(err);
    }

    // 2. Cek apakah ini token expired / tidak valid.
    // Backend membalas: {"code":"TOKEN_EXPIRED",
    //                    "message":"Sesi habis atau token tidak valid"}.
    final isTokenExpired = status == 401 && _isTokenExpired(responseData);

    if (!isTokenExpired) {
      if (status == 401) {
        await _forceLogout();
      }
      return handler.next(err);
    }

    // 4. Ambil Refresh Token
    final refreshToken = getIt<TokenStorage>().refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      await _forceLogout();
      return handler.next(err);
    }

    try {
      // Gunakan Dio terpisah tanpa interceptor agar tidak loop
      final refreshDio = Dio(BaseOptions(
        baseUrl: _dio.options.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        headers: {'Accept': 'application/json'},
      ));

      final refreshResponse = await refreshDio.post(
        '/api/v1/auth/refresh',
        data: {'refreshToken': refreshToken},
      );

      final data = refreshResponse.data['data'];
      final newAccess = data['accessToken']?.toString();
      final newRefresh = data['refreshToken']?.toString();

      if (newAccess != null && newAccess.isNotEmpty) {
        await getIt<TokenStorage>().setTokens(
          accessToken: newAccess,
          refreshToken: newRefresh ?? refreshToken,
        );

        final opts = requestOptions.copyWith(
          headers: Map<String, dynamic>.from(requestOptions.headers)
            ..['Authorization'] = 'Bearer $newAccess',
        );

        final response = await _dio.fetch(opts);
        return handler.resolve(response);
      }
    } catch (e) {
      debugPrint('[AuthRefresh] Refresh failed: $e');
      await _forceLogout();
      return handler.reject(err);
    }

    return handler.next(err);
  }

  /// Ambil pesan dari response error. Mendukung wrapper
  /// `{message, data:{message}}` maupun body datar.
  static String? _extractMessage(dynamic body) {
    if (body is String) return body;
    if (body is! Map) return null;
    final message = body['message']?.toString();
    if (message != null && message.trim().isNotEmpty) return message.trim();
    final data = body['data'];
    if (data is Map) {
      final nested = data['message']?.toString();
      if (nested != null && nested.trim().isNotEmpty) return nested.trim();
    }
    return null;
  }

  /// Deteksi token kedaluwarsa/tidak valid.
  ///
  /// Backend mengirim `{"code":"TOKEN_EXPIRED","message":"Sesi habis atau
  /// token tidak valid"}` (bisa juga dibungkus `data`).
  static bool _isTokenExpired(dynamic body) {
    if (body is Map) {
      final code = body['code']?.toString().toUpperCase();
      if (code == 'TOKEN_EXPIRED' || code == 'TOKEN_INVALID') return true;

      final data = body['data'];
      if (data is Map) {
        final nestedCode = data['code']?.toString().toUpperCase();
        if (nestedCode == 'TOKEN_EXPIRED' || nestedCode == 'TOKEN_INVALID') {
          return true;
        }
      }
    }

    final message = _extractMessage(body)?.toLowerCase() ?? '';
    return message.contains('token expired') ||
        message.contains('token tidak valid') ||
        message.contains('sesi habis');
  }

  /// Force logout: invalidasi sesi di backend terlebih dahulu, lalu bersihkan local storage.
  /// Menggunakan Dio terpisah (tanpa interceptor) untuk menghindari loop 401.
  Future<void> _forceLogout({bool toAccessDenied = false}) async {
    // 1. Coba invalidasi sesi di backend (best effort)
    try {
      final token = getIt<TokenStorage>().token;
      final refreshToken = getIt<TokenStorage>().refreshToken;

      if (token != null || refreshToken != null) {
        final logoutDio = Dio(BaseOptions(
          baseUrl: _dio.options.baseUrl,
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          headers: {
            'Accept': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ));

        await logoutDio.post('/api/v1/auth/logout', data: {
          if (refreshToken != null) 'refreshToken': refreshToken,
        });
        debugPrint('[AuthRefresh] Backend logout berhasil saat force-logout.');
      }
    } catch (e) {
      // Abaikan error — mungkin token sudah expired, tapi tetap bersihkan local
      debugPrint('[AuthRefresh] Backend logout gagal (expected): $e');
    }

    // 2. Clear local storage
    await getIt<TokenStorage>().clear();
    getIt<CurrentUserStore>().clear();

    // 3. Redirect ke login/access-denied
    appRouter.go(toAccessDenied ? AppRoutes.accessDenied : AppRoutes.login);
  }
}
