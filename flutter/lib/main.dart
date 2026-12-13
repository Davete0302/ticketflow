import 'ui/widgets/framework_error_view.dart';
import 'core/logging/diagnostics.dart';
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/app_initializer.dart';
import 'core/app_providers.dart';
import 'core/app_routes.dart';
import 'core/constants/app_constants.dart';
import 'core/constants/app_labels.dart';
import 'core/logging/app_logger.dart';
import 'core/providers/settings_provider.dart';
import 'core/providers/auth_provider.dart';
import 'core/network/api_client.dart';
import 'ui/theme/app_theme.dart';
import 'ui/widgets/app_error_view.dart';
import 'ui/widgets/app_loading_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) => AppLogger.log(
    LogCategory.error,
    'Flutter framework error; library=${details.library}; context=${details.context}; application_frame=${details.stack?.toString().split('\n').where((line) => line.contains('package:ticketing_system/') || line.contains('/flutter/lib/')).firstOrNull ?? 'not available'}; widget=${details.informationCollector?.call().take(3).map((node) => node.toString()).join(' | ') ?? 'not available'}',
    error: details.exception,
    stack: details.stack,
  );
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.log(
      LogCategory.error,
      'Unhandled application error',
      error: error,
      stack: stack,
    );
    return true;
  };
  ErrorWidget.builder = buildFrameworkError;
  runApp(const TicketFlowBootstrap());
}

class TicketFlowBootstrap extends StatefulWidget {
  const TicketFlowBootstrap({super.key, this.initialize});
  final Future<AppServices> Function()? initialize;
  @override
  State<TicketFlowBootstrap> createState() => _TicketFlowBootstrapState();
}

class _TicketFlowBootstrapState extends State<TicketFlowBootstrap> {
  late Future<AppServices?> _startup;
  AppServices? _services;
  Object? _startupError;
  StackTrace? _startupStack;
  int _startupEpoch = 0;
  late final AppLifecycleListener _lifecycle;
  @override
  void initState() {
    super.initState();
    _startup = _initialize();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await _services?.close();
        return AppExitResponse.exit;
      },
    );
  }

  Future<AppServices?> _initialize() async {
    _startupError = null;
    _startupStack = null;
    try {
      final services =
          await (widget.initialize ?? AppInitializer().initialize)();
      if (!mounted) {
        await services.close();
      } else {
        _services = services;
        services.onConnectionChanged = (connection) async {
          if (connection.mode.name == 'server') {
            final target = ApiClient(connection.serverUrl);
            try {
              await target.health();
              await target.clearToken();
            } finally {
              target.close();
            }
          }
          try {
            if (services.auth.hasSession) await services.auth.logout();
          } catch (_) {
            // A failed remote logout still clears the local bearer token.
            await services.api?.clearToken();
          }
          await connection.save(services.paths.root);
          await services.close();
          if (!mounted) return;
          setState(() {
            _services = null;
            _startupEpoch++;
            _startup = _initialize();
          });
        };
        services.onWorkspaceRestored = () async {
          await services.close();
          if (!mounted) return;
          setState(() {
            _services = null;
            _startupEpoch++;
            _startup = _initialize();
          });
        };
      }
      return services;
    } catch (error, stack) {
      _startupError = error;
      _startupStack = stack;
      AppLogger.log(
        LogCategory.error,
        'Workspace initialization failed',
        error: error,
        stack: stack,
      );
      return null; // Consumed here so retry failures cannot become unhandled futures.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_services?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AppServices?>(
    key: ValueKey(_startupEpoch),
    future: _startup,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return TicketFlowApp(services: snapshot.requireData!);
      }
      return MaterialApp(
        title: AppConstants.name,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        home: Scaffold(
          body: snapshot.connectionState == ConnectionState.done
              ? AppErrorView(
                  title: AppLabels.startupFailed,
                  message: _startupError == null
                      ? 'Initialization stopped. Retry or copy diagnostics.'
                      : Diagnostics.startup(_startupError!),
                  diagnostics: Diagnostics.sanitize(
                    'Initialization: ${_startupError.runtimeType}\n$_startupError\n$_startupStack',
                  ),
                  onRetry: () {
                    setState(() {
                      _startup = _initialize();
                    });
                  },
                )
              : const AppLoadingView(),
        ),
      );
    },
  );
}

class TicketFlowApp extends StatelessWidget {
  const TicketFlowApp({super.key, required this.services});
  final AppServices services;
  @override
  Widget build(BuildContext context) =>
      AppProviders(services: services, child: const _WorkspaceApp());
}

class _WorkspaceApp extends StatefulWidget {
  const _WorkspaceApp();
  @override
  State<_WorkspaceApp> createState() => _WorkspaceAppState();
}

class _WorkspaceAppState extends State<_WorkspaceApp> {
  final _observer = AppNavigationObserver();
  late final AppLifecycleListener _sessionLifecycle;
  @override
  void initState() {
    super.initState();
    _sessionLifecycle = AppLifecycleListener(
      onResume: () => context.read<AuthProvider>().refreshCurrentUser(),
    );
  }

  @override
  void dispose() {
    _sessionLifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final reduceMotion = context.select<SettingsProvider, bool>(
      (value) => value.reduceMotion,
    );
    return MaterialApp(
      key: ValueKey('${auth.status}-${auth.generation}'),
      title: AppConstants.name,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      initialRoute: AppRoutes.initial,
      onGenerateInitialRoutes: (_) => [
        AppRoutes.generate(const RouteSettings(name: AppRoutes.initial)),
      ],
      onGenerateRoute: (settings) =>
          AppRoutes.generate(settings, reduceMotion: reduceMotion),
      navigatorObservers: [_observer],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations:
              reduceMotion || MediaQuery.of(context).disableAnimations,
        ),
        child: Listener(
          onPointerDown: (_) => auth.touch(),
          onPointerSignal: (_) => auth.touch(),
          child: Focus(
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent) auth.touch();
              return KeyEventResult.ignored;
            },
            child: child!,
          ),
        ),
      ),
    );
  }
}
