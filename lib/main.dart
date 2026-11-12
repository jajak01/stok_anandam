import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:stok_anandam/core/auth/current_user_store.dart';
import 'package:stok_anandam/core/diagnostics/startup_log.dart';
import 'package:stok_anandam/core/routing/app_router.dart';
import 'package:stok_anandam/core/services/heartbeat_service.dart';
import 'package:stok_anandam/core/theme/app_theme.dart';
import 'injection.dart';
import 'features/auth/bloc/auth_bloc.dart';

void main() async {
  StartupLog.init();

  WidgetsFlutterBinding.ensureInitialized();
  StartupLog.log('binding initialized');

  FlutterError.onError = (details) {
    StartupLog.log('FlutterError: ${details.exception}');
    StartupLog.log('stack: ${details.stack}');
    FlutterError.presentError(details);
  };

  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    StartupLog.log('Uncaught async error: $error');
    StartupLog.log('stack: $stack');
    return true;
  };

  ErrorWidget.builder = (details) => _StartupErrorView(
        title: 'Terjadi kesalahan saat menampilkan halaman',
        message: '${details.exception}',
      );

  try {
    await dotenv.load(fileName: '.env', isOptional: true).timeout(
      const Duration(seconds: 5),
    );
    StartupLog.log('dotenv loaded');
  } catch (e) {
    StartupLog.log('dotenv failed (lanjut): $e');
  }

  try {
    await setupLocator().timeout(const Duration(seconds: 15));
    StartupLog.log('setupLocator done');
  } catch (e, s) {
    StartupLog.log('setupLocator FAILED: $e');
    StartupLog.log('stack: $s');
    runApp(_StartupFailureApp(error: e));
    return;
  }

  HeartbeatService.instance.start();
  StartupLog.log('heartbeat started');

  runApp(const MyApp());
  StartupLog.log('runApp called');

  WidgetsBinding.instance.addPostFrameCallback((_) {
    StartupLog.log('first frame rendered (Dart)');
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    StartupLog.log('MyApp.build');
    return MultiProvider(
      providers: [
        BlocProvider(create: (_) => AuthBloc()),
        ChangeNotifierProvider.value(value: getIt<CurrentUserStore>()),
      ],
      child: MaterialApp.router(
        title: 'Movva by Anandam.id',
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.light,
        routerConfig: appRouter,
        scaffoldMessengerKey: messengerKey,
      ),
    );
  }
}

class _StartupFailureApp extends StatelessWidget {
  const _StartupFailureApp({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: _StartupErrorView(
        title: 'Aplikasi gagal memulai',
        message: '$error',
      ),
    );
  }
}

class _StartupErrorView extends StatelessWidget {
  const _StartupErrorView({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 20),
            Text(
              'Log: ${StartupLog.path ?? "-"}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }
}
