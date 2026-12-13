import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../constants/app_constants.dart';
import '../constants/database_constants.dart';
import '../storage/workspace_location.dart';

class AppPaths {
  const AppPaths(this.root, {this.workspace});
  final String? workspace;
  String get dataRoot => workspace ?? root;
  final String root;
  String get databaseDirectory => p.join(dataRoot, 'database');
  String get databaseFile =>
      p.join(databaseDirectory, DatabaseConstants.filename);
  String get attachments => p.join(dataRoot, 'attachments');
  String get logs => p.join(root, 'logs');
  String get settings => p.join(root, 'settings');
  String get settingsFile =>
      p.join(settings, DatabaseConstants.settingsFilename);
}

class PathService {
  Future<AppPaths> initialize() async {
    final String root;
    if (Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'];
      if (base == null || base.isEmpty || !p.isAbsolute(base)) {
        throw const FileSystemException('LOCALAPPDATA unavailable');
      }
      root = p.join(base, AppConstants.identifier);
    } else if (Platform.isAndroid) {
      root = p.join(
        (await getApplicationSupportDirectory()).path,
        AppConstants.identifier,
      );
    } else {
      throw UnsupportedError('TicketFlow supports Windows and Android');
    }
    final paths = AppPaths(
      root,
      workspace: await WorkspaceLocation.resolve(root),
    );
    for (final directory in [
      paths.databaseDirectory,
      paths.attachments,
      paths.logs,
      paths.settings,
    ]) {
      await Directory(directory).create(recursive: true);
    }
    return paths;
  }
}
