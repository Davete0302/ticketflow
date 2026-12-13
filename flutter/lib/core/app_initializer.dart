import 'dart:io';
import 'logging/app_logger.dart';
import 'services/path_service.dart';
import 'services/settings_service.dart';
import 'storage/database.dart';
import 'services/auth_service.dart';
import 'services/ticket_service.dart';
import 'services/attachment_service.dart';
import 'services/report_service.dart';
import 'services/administration_service.dart';
import 'services/backup_service.dart';
import 'services/attachment_maintenance_service.dart';
import 'network/api_client.dart';
import 'network/connection_settings.dart';
import 'network/remote_auth_service.dart';
import 'network/remote_ticket_service.dart';
import 'network/remote_attachment_service.dart';
import 'network/remote_reporting_services.dart';
import 'package:path/path.dart' as p;

class AppServices {
  AppServices({
    required this.paths,
    required this.settingsService,
    required this.settings,
    required this.database,
    AuthService? auth,
    this.api,
    this.connection = const ConnectionSettings(),
  }) : auth = auth ?? AuthService(database);
  final AppPaths paths;
  final SettingsService settingsService;
  final WorkspaceSettings settings;
  final AppDatabase database;
  final AuthService auth;
  final ApiClient? api;
  final ConnectionSettings connection;
  bool get isServer => connection.mode == WorkspaceMode.server;
  Future<void> Function(ConnectionSettings)? onConnectionChanged;
  Future<void> Function()? onWorkspaceRestored;
  late final ReportService reports = api == null
      ? ReportService(tickets)
      : RemoteReportService(tickets, api!);
  late final AdministrationService administration = api == null
      ? AdministrationService(tickets, attachments)
      : RemoteAdministrationService(tickets, attachments, api!);
  late final BackupService backups = BackupService(
    administration,
    attachments,
    paths,
  );
  late final AttachmentMaintenanceService maintenance =
      AttachmentMaintenanceService(administration, attachments);
  late final TicketService tickets = api == null
      ? TicketService(auth)
      : RemoteTicketService(auth, api!);
  late final AttachmentService attachments = api == null
      ? AttachmentService(tickets, paths.attachments)
      : RemoteAttachmentService(
          tickets,
          p.join(paths.root, 'server_downloads'),
          api!,
        );

  Future<void> close() async {
    await auth.close();
    await database.close();
  }
}

class AppInitializer {
  Future<AppServices> initialize() async {
    AppLogger.log(LogCategory.app, 'TicketFlow initializing');
    final paths = await PathService().initialize();
    final settingsService = SettingsService(File(paths.settingsFile));
    final settings = await settingsService.load();
    final database = AppDatabase(paths.databaseFile);
    final connection = await ConnectionSettings.load(paths.root);
    if (connection.mode == WorkspaceMode.server) {
      final api = ApiClient(connection.serverUrl);
      return AppServices(
        paths: paths,
        settingsService: settingsService,
        settings: settings,
        database: database,
        auth: RemoteAuthService(database, api),
        api: api,
        connection: connection,
      );
    }
    try {
      await database.open();
      AppLogger.log(LogCategory.app, 'Standalone workspace ready');
      return AppServices(
        paths: paths,
        settingsService: settingsService,
        settings: settings,
        database: database,
        connection: connection,
      );
    } catch (_) {
      await database.close();
      rethrow;
    }
  }
}
