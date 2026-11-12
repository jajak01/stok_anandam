import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:stok_anandam/core/auth/current_user_store.dart';
import 'package:stok_anandam/core/diagnostics/startup_log.dart';
import 'package:stok_anandam/core/routing/app_router.dart';
import 'package:stok_anandam/core/widgets/app_version_label.dart';
import 'package:stok_anandam/injection.dart';
import 'package:stok_anandam/token_storage.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  bool _buildLogged = false;

  @override
  void initState() {
    super.initState();
    _bootstrap().catchError((Object e, StackTrace s) {
      StartupLog.log('[Splash] ERROR in _bootstrap: $e\n$s');
    });
  }

  Future<void> _bootstrap() async {
    StartupLog.log('[Splash] bootstrap start');

    // Jeda singkat supaya splash sempat terlihat. Tidak ada animasi logo/teks.
    await Future.delayed(const Duration(milliseconds: 800));
    StartupLog.log('[Splash] delay done');

    if (!mounted) return;

    final tokenStorage = getIt<TokenStorage>();
    final hasToken =
        tokenStorage.token != null && tokenStorage.token!.isNotEmpty;
    StartupLog.log('[Splash] hasToken=$hasToken');

    bool loadSuccess = false;
    bool serverUnavailable = false;

    if (hasToken) {
      try {
        StartupLog.log('[Splash] loading current user...');
        await getIt<CurrentUserStore>().loadFromApi().timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            StartupLog.log('[Splash] loadFromApi timeout after 3s');
            serverUnavailable = true;
          },
        );

        if (!mounted) return;
        loadSuccess = getIt<CurrentUserStore>().userRole != null;
        StartupLog.log(
          '[Splash] user load ${loadSuccess ? 'success' : 'failed'}, '
          'role=${getIt<CurrentUserStore>().userRole}',
        );
      } catch (e) {
        StartupLog.log('[Splash] error loading user: $e');
        if (e is DioException) {
          final type = e.type;
          final status = e.response?.statusCode;
          if (type == DioExceptionType.connectionTimeout ||
              type == DioExceptionType.sendTimeout ||
              type == DioExceptionType.receiveTimeout ||
              type == DioExceptionType.connectionError ||
              status == 502 ||
              status == 503 ||
              status == 504) {
            serverUnavailable = true;
          }
        }
        loadSuccess = false;
      }
    } else {
      StartupLog.log('[Splash] no token');
    }

    if (!mounted) return;

    if (hasToken && serverUnavailable) {
      StartupLog.log(
        '[Splash] navigate -> ${AppRoutes.login} (server unavailable)',
      );
      getIt<CurrentUserStore>().clear();
      context.go(AppRoutes.login);
      return;
    }

    if (hasToken) {
      final userRole = getIt<CurrentUserStore>().userRole?.toUpperCase();
      StartupLog.log('[Splash] token exists, role=$userRole');

      if (userRole == 'TEKNISI' || userRole == 'DELIVERY') {
        StartupLog.log('[Splash] navigate -> ${AppRoutes.pengiriman}');
        context.go(AppRoutes.pengiriman);
      } else if (userRole != null && userRole.contains('NOTA')) {
        StartupLog.log('[Splash] navigate -> ${AppRoutes.memo}');
        context.go(AppRoutes.memo);
      } else if (userRole == 'GUDANG' ||
          (userRole != null && userRole.startsWith('MARKETING'))) {
        StartupLog.log('[Splash] navigate -> ${AppRoutes.stok}');
        context.go(AppRoutes.stok);
      } else if (userRole == 'ADMIN' ||
          (userRole != null && userRole.startsWith('SPV_'))) {
        StartupLog.log('[Splash] navigate -> ${AppRoutes.dashboard}');
        context.go(AppRoutes.dashboard);
      } else {
        if (!loadSuccess) {
          StartupLog.log(
            '[Splash] token exists but user data not loaded -> clear token, login',
          );
          await tokenStorage.clear();
          context.go(AppRoutes.login);
        } else {
          StartupLog.log('[Splash] navigate -> ${AppRoutes.stok}');
          context.go(AppRoutes.stok);
        }
      }
    } else {
      StartupLog.log('[Splash] navigate -> ${AppRoutes.login} (no token)');
      context.go(AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_buildLogged) {
      _buildLogged = true;
      StartupLog.log('[Splash] build (first frame)');
    }
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Logo statis (tanpa scale/rotate).
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: SvgPicture.asset(
                            'assets/images/icon-anandam.svg',
                            width: 72,
                            height: 72,
                          ),
                        ),
                        const SizedBox(height: 28),
                        const Text(
                          'Stok Anandam',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1A1C24),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'INVENTORY MANAGEMENT SYSTEM',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF5A607F),
                            letterSpacing: 1.6,
                          ),
                        ),
                        const SizedBox(height: 40),

                        // Bar progres sederhana (indeterminate, tanpa controller
                        // animasi buatan sendiri).
                        SizedBox(
                          width: 260,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: LinearProgressIndicator(
                              minHeight: 6,
                              backgroundColor: const Color(0xFFE2E8F0),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                primaryColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Memuat aplikasi...',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Versi aplikasi tetap tampil di bagian bawah.
            const Padding(
              padding: EdgeInsets.only(bottom: 14, top: 4),
              child: AppVersionLabel(
                textStyle: TextStyle(
                  fontSize: 11,
                  color: Color(0xFF94A3B8),
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
