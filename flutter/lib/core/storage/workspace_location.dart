import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

abstract final class WorkspaceLocation {
  static Future<String> resolve(String root) async {
    final pointer = File(p.join(root, 'settings', 'workspace.json'));
    if (!await pointer.exists()) return root;
    if (await pointer.length() > 4096)
      throw const FormatException('Invalid workspace pointer');
    final json =
            jsonDecode(await pointer.readAsString()) as Map<String, dynamic>,
        id = json['generation'];
    if (json['format'] != 1 ||
        id is! String ||
        !RegExp(r'^[0-9a-f-]{36}$').hasMatch(id))
      throw const FormatException('Invalid workspace pointer');
    final target = p.join(root, 'workspaces', id);
    if (!await File(p.join(target, 'ready.json')).exists() ||
        !await File(p.join(target, 'database', 'ticketflow.db')).exists() ||
        !await Directory(p.join(target, 'attachments')).exists())
      throw const FileSystemException('Restored workspace is incomplete');
    return target;
  }

  static Future<void> activate(String root, String id) async {
    if (!RegExp(r'^[0-9a-f-]{36}$').hasMatch(id))
      throw const FormatException('Invalid generation');
    final folder = Directory(p.join(root, 'settings'));
    await folder.create(recursive: true);
    final pointer = File(p.join(folder.path, 'workspace.json'));
    if (await pointer.exists())
      await pointer.copy('${pointer.path}.previous-${const Uuid().v4()}');
    final temporary = File('${pointer.path}.${const Uuid().v4()}.tmp');
    await temporary.writeAsString(
      jsonEncode({'format': 1, 'generation': id}),
      flush: true,
    );
    await temporary.rename(pointer.path); // Same-directory atomic publication.
  }
}
