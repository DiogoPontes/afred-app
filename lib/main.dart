import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme/alfred_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/notification_service.dart';
import 'services/supabase_service.dart';
import 'services/data_sync_service.dart';
import 'widgets/alfred_brand_header.dart';
import 'app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('ALFRED_DIAGNOSTIC_FLUTTER_ERROR: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    debugPrint('ALFRED_DIAGNOSTIC_PLATFORM_ERROR: $error');
    debugPrintStack(stackTrace: stackTrace);
    return true;
  };

  var stage = 'Inicialização do Supabase';

  try {
    if (!kAlfredRecoveryMode) {
      await SupabaseService.initialize();
    } else {
      debugPrint('ALFRED_RECOVERY_MODE: Supabase desativado; usando somente Hive local.');
    }

    stage = 'Inicialização do armazenamento local (Hive)';
    await Hive.initFlutter();

    const boxes = [
      'alfred_box',
      'alfred_sessions',
      'alfred_modules',
      'alfred_finance_categories',
      'cards',
      'activities',
      'activity_logs',
      'workout_plans',
      'workout_exercises',
      'workout_sessions',
      'alfred_reading_books',
      'alfred_reading_activities',
      'alfred_detect_rules',
      'meal_types',
      'alfred_study_types',
      'alfred_study_activities',
      'alfred_study_schedules',
      'alfred_study_disciplines',
      'investments',
      'investment_categories',
      'alfred_shopping_products',
      'alfred_shopping_list',
      'alfred_shopping_saved',
      'finance_events',
      'finance_invoice_payments',
      'alfred_routine_actions',
      'alfred_routine_items',
      'alfred_daily_notes',
      'alfred_shopping_tombstones',
    ];

    for (final boxName in boxes) {
      stage = 'Abertura do armazenamento: $boxName';
      await Hive.openBox(boxName, readOnly: kAlfredRecoveryMode);
    }

    stage = 'Configuração de idioma e datas';
    await initializeDateFormatting('pt_BR');

    if (!kAlfredRecoveryMode) {
      stage = 'Inicialização das notificações';
      await NotificationService.init();

      stage = 'Agendamento das notificações de estudo';
      await NotificationService.rescheduleStudyNotifications();
    }

    debugPrint('ALFRED_DIAGNOSTIC: inicialização concluída');
    runApp(const AlfredApp());
  } catch (error, stackTrace) {
    debugPrint('ALFRED_DIAGNOSTIC_FAILURE_STAGE: $stage');
    debugPrint('ALFRED_DIAGNOSTIC_FAILURE: $error');
    debugPrintStack(stackTrace: stackTrace);
    runApp(StartupErrorApp(stage: stage, error: error));
  }
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({
    super.key,
    required this.stage,
    required this.error,
  });

  final String stage;
  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 48, color: Colors.deepOrange),
                  const SizedBox(height: 16),
                  const Text(
                    'O Alfred não conseguiu iniciar',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  const Text('Etapa em que ocorreu a falha:'),
                  const SizedBox(height: 4),
                  SelectableText(stage, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  const Text('Detalhes técnicos:'),
                  const SizedBox(height: 4),
                  SelectableText(error.toString()),
                  const SizedBox(height: 20),
                  const Text(
                    'Envie uma captura desta tela para a equipe de suporte.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AlfredApp extends StatelessWidget {
  const AlfredApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Alfred',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('pt', 'BR'),
      ],
      locale: const Locale('pt', 'BR'),
      theme: alfredTheme,
      builder: (context, child) => SafeArea(
        top: true,
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Chrome/Flutter Web pode reportar 1x1 durante mudanças
            // transitórias do viewport (ex.: DevTools/device emulation).
            // Não tentamos montar o cabeçalho e a tela nesse frame.
            if (!constraints.hasBoundedWidth ||
                !constraints.hasBoundedHeight ||
                constraints.maxWidth < 80 ||
                constraints.maxHeight < 80) {
              return const SizedBox.shrink();
            }

            return Column(
              children: [
                const AlfredBrandHeader(),
                Expanded(child: child ?? const SizedBox.expand()),
              ],
            );
          },
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({Key? key}) : super(key: key);

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _ready = false;
  bool _loggedIn = false;
  StreamSubscription<AuthState>? _authSubscription;

  // Evita hidratações duplicadas quando o Supabase emite mais de um evento
  // relacionado à mesma sessão (INITIAL_SESSION / SIGNED_IN).
  Future<void>? _preparationInProgress;
  String? _preparedUserId;

  @override
  void initState() {
    super.initState();
    if (kAlfredRecoveryMode) {
      // Abre diretamente o dashboard com os dados Hive já existentes.
      // Nenhuma sessão remota, hidratação ou sincronização é iniciada.
      _loggedIn = true;
      _ready = true;
      debugPrint('ALFRED_RECOVERY_MODE: dashboard local liberado.');
      return;
    }

    _loggedIn = SupabaseService.isLoggedIn;

    if (_loggedIn) {
      _prepareData();
    } else {
      _ready = true;
    }

    _authSubscription = SupabaseService.authStateChanges.listen((state) async {
      final loggedIn = state.session?.user != null;

      if (loggedIn && !_loggedIn) {
        if (mounted) {
          setState(() {
            _loggedIn = true;
            _ready = false;
          });
        }
        await _prepareData();
      } else if (!loggedIn && _loggedIn) {
        _preparedUserId = null;
        if (mounted) {
          setState(() {
            _loggedIn = false;
            _ready = true;
          });
        }
      }
    });
  }

  Future<void> _prepareData() async {
    final userId = SupabaseService.currentUserId;
    debugPrint('AuthGate: usuário atual = $userId');

    if (userId == null) {
      debugPrint('AuthGate: sessão ainda não disponível.');
      if (mounted) {
        setState(() {
          _loggedIn = false;
          _ready = true;
        });
      }
      return;
    }

    // Os dados deste usuário já foram hidratados nesta instância do AuthGate.
    if (_preparedUserId == userId) {
      debugPrint('AuthGate: dados de $userId já preparados; ignorando nova hidratação.');
      if (mounted) setState(() => _ready = true);
      return;
    }

    // Se outra chamada já iniciou a preparação, aguarda a mesma operação.
    final runningPreparation = _preparationInProgress;
    if (runningPreparation != null) {
      debugPrint('AuthGate: preparação já em andamento; aguardando operação existente.');
      await runningPreparation;
      return;
    }

    final completer = Completer<void>();
    _preparationInProgress = completer.future;

    try {
      final sync = DataSyncService();
      debugPrint('AuthGate: iniciando hidratação dos dados...');
      await sync.hydrateFromSupabase();

      // Notificações são uma etapa secundária: uma falha aqui não deve
      // impedir a abertura do dashboard nem provocar nova hidratação.
      try {
        await NotificationService.rescheduleStudyNotifications();
      } catch (e, stackTrace) {
        debugPrint('AuthGate: falha ao reagendar notificações: $e');
        debugPrintStack(stackTrace: stackTrace);
      }

      sync.startWatching();
      _preparedUserId = userId;
      debugPrint('AuthGate: preparação concluída para $userId.');
    } catch (e, stackTrace) {
      debugPrint('AuthGate: erro durante preparação dos dados: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _preparationInProgress = null;
      if (!completer.isCompleted) completer.complete();
      if (mounted) setState(() => _ready = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return _loggedIn
        ? const HomeScreen(recoveryMode: kAlfredRecoveryMode)
        : const LoginScreen();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
