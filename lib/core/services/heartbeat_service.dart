import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:stok_anandam/data/api_new_endpoints.dart';
import 'package:stok_anandam/injection.dart';
import 'package:stok_anandam/token_storage.dart';

/// Heartbeat periodik untuk menjaga status user = ONLINE (plan #13, #14, #37).
///
/// Frontend mengirim POST /api/v1/auth/heartbeat setiap ±25 detik selama ada
/// token login. Respons sukses backend: `{"status":200,"message":"Heartbeat
/// OK","data":"OK"}`. Jika token kedaluwarsa (401 `TOKEN_EXPIRED`),
/// AuthRefreshInterceptor memperbarui token lalu mengulang request. Bila refresh
/// gagal, interceptor melakukan logout. Kegagalan jaringan ditoleransi dan
/// dicoba lagi pada siklus berikutnya.
class HeartbeatService {
  HeartbeatService._internal();

  static final HeartbeatService instance = HeartbeatService._internal();

  static const Duration _interval = Duration(seconds: 25);

  Timer? _timer;
  bool _running = false;
  bool _busy = false;

  bool get isRunning => _running;

  /// Mulai heartbeat periodik (dipanggil dari main() dan setelah login).
  ///
  /// Langsung mengirim satu sinyal bila token sudah tersedia, lalu mengulang
  /// setiap [_interval]. Memanggil `start()` saat sudah berjalan tidak
  /// menggandakan timer.
  void start() {
    if (_running) return;
    _running = true;
    _timer = Timer.periodic(_interval, (_) => _tick());
    debugPrint('[HeartbeatService] started (every ${_interval.inSeconds}s)');
    _tick();
  }

  Future<void> _tick() async {
    if (_busy) return;
    // Hanya kirim bila ada token login yang aktif.
    final token = getIt<TokenStorage>().token;
    if (token == null || token.isEmpty) return;

    _busy = true;
    try {
      await getIt<ApiNewEndpoints>().heartbeat();
    } catch (e) {
      // 401 ditangani oleh interceptor; kegagalan jaringan ditoleransi.
      debugPrint('[HeartbeatService] heartbeat failed: $e');
    } finally {
      _busy = false;
    }
  }

  /// Stop heartbeat (misal saat logout / test).
  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Kirim satu heartbeat segera (misal setelah login).
  Future<void> pingNow() => _tick();
}
