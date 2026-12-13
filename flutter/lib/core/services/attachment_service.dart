import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';
import '../constants/auth_constants.dart';
import '../constants/ticket_constants.dart';
import '../logging/app_logger.dart';
import '../models/ticket.dart';
import '../models/user.dart';
import 'ticket_service.dart';
import 'storage_coordinator.dart';
import 'storage_policy.dart';

class AttachmentInput {
  const AttachmentInput(this.name, this.read);
  factory AttachmentInput.file(String path, String name) =>
      AttachmentInput(name, () => File(path).openRead());
  final String name;
  final Stream<List<int>> Function() read;
}

class _StagedFile {
  const _StagedFile(
    this.id,
    this.key,
    this.name,
    this.mime,
    this.bytes,
    this.hash,
  );
  final String id, key, name, mime, hash;
  final Uint8List bytes;
}

class AttachmentService {
  AttachmentService(this.tickets, this.root, {StorageCoordinator? coordinator})
    : coordinator = coordinator ?? StorageCoordinator();
  final StorageCoordinator coordinator;
  final TicketService tickets;
  final String root;
  static const extensions = ['pdf', 'txt', 'png', 'jpg', 'jpeg'];
  Future<List<AttachmentInput>> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      allowMultiple: true,
    );
    if (result == null) return [];
    if (result.files.length > TicketRules.maxFiles) {
      throw const TicketFailure('Choose at most five files.');
    }
    return result.files.map((file) {
      if (file.path == null) {
        throw const TicketFailure('This file cannot be read on this device.');
      }
      return AttachmentInput.file(file.path!, file.name);
    }).toList();
  }

  static String safeName(String input) {
    final name = p.posix
        .basename(input.replaceAll('\\', '/'))
        .replaceAll(RegExp(r'[\x00-\x1f\x7f<>:"|?*]'), '_')
        .trim();
    if (name.isEmpty ||
        name.length > 180 ||
        name == '.' ||
        name == '..' ||
        RegExp(
          r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
          caseSensitive: false,
        ).hasMatch(name)) {
      throw const TicketFailure('Choose a file with a valid filename.');
    }
    return name;
  }

  static String contentType(String name, Uint8List bytes) {
    final ext = p.extension(name).toLowerCase();
    bool starts(List<int> signature) =>
        bytes.length >= signature.length &&
        List.generate(
          signature.length,
          (i) => bytes[i] == signature[i],
        ).every((value) => value);
    if (ext == '.png' &&
        starts([137, 80, 78, 71, 13, 10, 26, 10]) &&
        bytes.length >= 45 &&
        ascii.decode(bytes.sublist(12, 16), allowInvalid: true) == 'IHDR' &&
        ascii.decode(
              bytes.sublist(bytes.length - 8, bytes.length - 4),
              allowInvalid: true,
            ) ==
            'IEND') {
      return 'image/png';
    }
    if ((ext == '.jpg' || ext == '.jpeg') &&
        starts([255, 216, 255]) &&
        bytes.length > 4 &&
        bytes[bytes.length - 2] == 255 &&
        bytes.last == 217) {
      return 'image/jpeg';
    }
    if (ext == '.pdf' &&
        starts([37, 80, 68, 70, 45]) &&
        bytes.length > 10 &&
        latin1
            .decode(
              bytes.sublist(bytes.length > 1024 ? bytes.length - 1024 : 0),
            )
            .contains('%%EOF')) {
      return 'application/pdf';
    }
    if (ext == '.txt') {
      try {
        final text = utf8.decode(bytes);
        if (!text.contains(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]')) &&
            !RegExp(
              r'^\s*(<!doctype\s+html|<html\b|<svg\b|<script\b|<\?xml)',
              caseSensitive: false,
            ).hasMatch(text)) {
          return 'text/plain';
        }
      } on FormatException {
        /* Reject binary/invalid UTF-8. */
      }
    }
    throw const TicketFailure(
      'The file extension and content must match PDF, text, PNG or JPEG.',
    );
  }

  Future<_StagedFile> _prepare(AttachmentInput input) async {
    final name = safeName(input.name), builder = BytesBuilder(copy: false);
    var count = 0;
    await for (final chunk in input.read()) {
      count += chunk.length;
      if (count > TicketRules.maxFileBytes) {
        throw const TicketFailure(
          'Each attachment must be no larger than 10 MiB.',
        );
      }
      builder.add(chunk);
    }
    if (count == 0) throw const TicketFailure('Empty files are not supported.');
    final bytes = builder.takeBytes(),
        mime = contentType(name, bytes),
        id = const Uuid().v4();
    final key = '$id${p.extension(name).toLowerCase()}';
    return _StagedFile(
      id,
      key,
      name,
      mime,
      bytes,
      sha256.convert(bytes).toString(),
    );
  }

  String _path(String key) {
    if (!RegExp(r'^[0-9a-f-]{36}\.(pdf|txt|png|jpg|jpeg)$').hasMatch(key)) {
      throw const TicketFailure('Attachment storage is invalid.');
    }
    final path = p.normalize(p.join(root, key));
    if (!p.isWithin(p.normalize(root), path)) {
      throw const TicketFailure('Invalid attachment path.');
    }
    return path;
  }

  Future<void> _uploadAllowed(
    Transaction db,
    User actor,
    Set<String> grants,
    Ticket ticket,
    bool internal,
    String? commentId,
  ) async {
    tickets.active(ticket);
    final staff = await tickets.staffAccess(db, actor, grants, ticket);
    if (internal) {
      if (!staff) throw const TicketFailure(TicketLabels.unavailable);
      tickets.permission(grants, Permissions.internalNotes);
    } else {
      tickets.permission(
        grants,
        staff ? Permissions.respondTickets : Permissions.replyOwn,
      );
      if (!staff && ticket.requesterId != actor.id) {
        throw const TicketFailure(TicketLabels.unavailable);
      }
    }
    if (commentId != null) {
      final rows = await db.query(
        'comments',
        where: 'id=? AND ticket_id=? AND author_id=? AND visibility=?',
        whereArgs: [
          commentId,
          ticket.id,
          actor.id,
          internal ? 'internal' : 'public',
        ],
      );
      if (rows.isEmpty) {
        throw const TicketFailure(
          'Files must match your comment, ticket and visibility.',
        );
      }
    }
  }

  Future<void> add(
    String id,
    int version,
    List<AttachmentInput> inputs, {
    bool internal = false,
    String? commentId,
  }) => coordinator.attachment(
    () => _add(id, version, inputs, internal: internal, commentId: commentId),
  );
  Future<void> open(String id) => coordinator.attachment(() => _open(id));
  Future<void> save(String id) => coordinator.attachment(() => _save(id));
  Future<int> physicalBytes() async {
    var total = 0;
    for (final directory in [root, p.join(root, '.staging')]) {
      if (!await Directory(directory).exists()) continue;
      await for (final file in Directory(directory).list(followLinks: false)) {
        if (file is File) total += await file.length();
      }
    }
    return total;
  }

  Future<void> _add(
    String id,
    int version,
    List<AttachmentInput> inputs, {
    bool internal = false,
    String? commentId,
  }) async {
    if (inputs.isEmpty) return;
    if (inputs.length > TicketRules.maxFiles) {
      throw const TicketFailure('Choose at most five files.');
    }
    final generation = tickets.auth.generation;
    await tickets.auth.authorizedTransaction((db, actor, grants) async {
      final ticket = await tickets.visible(
        db,
        actor,
        grants,
        id,
        version: version,
      );
      await _uploadAllowed(db, actor, grants, ticket, internal, commentId);
    });
    final staged = <_StagedFile>[];
    var reserved = false, published = false;
    try {
      await Directory(p.join(root, '.staging')).create(recursive: true);
      for (final input in inputs) {
        final file = await _prepare(input);
        staged.add(file);
        await File(
          p.join(root, '.staging', '${file.id}.part'),
        ).writeAsBytes(file.bytes, flush: true);
      }
      await tickets.auth.authorizedTransaction((db, actor, grants) async {
        if (generation != tickets.auth.generation) {
          throw const TicketFailure('Sign in again before attaching files.');
        }
        final ticket = await tickets.visible(
          db,
          actor,
          grants,
          id,
          version: version,
        );
        await _uploadAllowed(db, actor, grants, ticket, internal, commentId);
        final policy = await StoragePolicy.load(db);
        final logical =
            (await db.rawQuery(
                  "SELECT COALESCE(SUM(byte_size),0) n FROM attachments WHERE state IN('ready','staged')",
                )).single['n']
                as int;
        if (logical +
                    staged.fold<int>(
                      0,
                      (sum, file) => sum + file.bytes.length,
                    ) >
                policy.quotaBytes ||
            await physicalBytes() > policy.quotaBytes)
          throw const TicketFailure(
            'Attachment quota reached. Ask an administrator to review storage.',
          );
        for (final file in staged) {
          await db.insert('attachments', {
            'id': file.id,
            'ticket_id': id,
            'comment_id': commentId,
            'uploader_id': actor.id,
            'original_name': file.name,
            'storage_key': file.key,
            'mime_type': file.mime,
            'byte_size': file.bytes.length,
            'sha256': file.hash,
            'visibility': internal ? 'internal' : 'public',
            'state': 'staged',
            'created_at': tickets.now,
            'updated_at': tickets.now,
          });
        }
        await tickets.bump(db, ticket, {});
      });
      reserved = true;
      for (final file in staged) {
        final destination = _path(file.key);
        if (await File(destination).exists()) {
          throw const TicketFailure('Attachment destination already exists.');
        }
        await File(
          p.join(root, '.staging', '${file.id}.part'),
        ).rename(destination);
      }
      await tickets.auth.authorizedTransaction((db, actor, grants) async {
        if (generation != tickets.auth.generation) {
          throw const TicketFailure(
            'Your session changed. Attachments were not published.',
          );
        }
        final ticket = await tickets.visible(db, actor, grants, id);
        await _uploadAllowed(db, actor, grants, ticket, internal, commentId);
        for (final file in staged) {
          final changed = await db.update(
            'attachments',
            {'state': 'ready', 'updated_at': tickets.now},
            where: 'id=? AND uploader_id=? AND state=?',
            whereArgs: [file.id, actor.id, 'staged'],
          );
          if (changed != 1) {
            throw const TicketFailure('Attachment staging failed.');
          }
          await tickets.activity(
            db,
            ticket,
            actor,
            'attachment_added',
            'Attachment added: ${file.name}',
            visibility: internal ? 'internal' : 'public',
            values: {'attachment_id': file.id, 'comment_id': commentId},
          );
        }
        await tickets.bump(db, ticket, {});
      });
      published = true;
      tickets.changed();
      AppLogger.log(LogCategory.success, 'Attachment batch saved');
    } catch (error) {
      if (published) rethrow;
      for (final file in staged) {
        for (final path in [
          p.join(root, '.staging', '${file.id}.part'),
          _path(file.key),
        ]) {
          try {
            if (await File(path).exists()) await File(path).delete();
          } catch (_) {
            /* Only this command's owned files; remain hidden if cleanup fails. */
          }
        }
      }
      if (reserved) {
        try {
          await tickets.auth.authorizedTransaction((db, actor, grants) async {
            for (final file in staged) {
              await db.update(
                'attachments',
                {'state': 'failed', 'updated_at': tickets.now},
                where: 'id=? AND uploader_id=? AND state=?',
                whereArgs: [file.id, actor.id, 'staged'],
              );
            }
          });
        } catch (_) {
          /* Revoked session leaves staged rows hidden for maintenance. */
        }
      }
      AppLogger.log(
        LogCategory.error,
        'Attachment operation failed (${error.runtimeType})',
      );
      if (error is TicketFailure) rethrow;
      throw const TicketFailure(
        'Files could not be saved. Existing ticket data is preserved.',
      );
    }
  }

  Future<(String, String, String, Uint8List)> _ready(String id) =>
      tickets.auth.authorizedTransaction((db, actor, grants) async {
        final rows = await db.query(
          'attachments',
          where: 'id=? AND state=?',
          whereArgs: [id, 'ready'],
        );
        if (rows.isEmpty) throw const TicketFailure(TicketLabels.unavailable);
        final row = rows.single,
            ticket = await tickets.visible(
              db,
              actor,
              grants,
              row['ticket_id'] as String,
            );
        if (row['visibility'] == 'internal' &&
            !await tickets.staffAccess(db, actor, grants, ticket)) {
          throw const TicketFailure(TicketLabels.unavailable);
        }
        if (row['byte_size'] is! int ||
            (row['byte_size'] as int) < 1 ||
            (row['byte_size'] as int) > TicketRules.maxFileBytes) {
          throw const TicketFailure('Attachment metadata is invalid.');
        }
        final path = _path(row['storage_key'] as String);
        if (await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
          throw const TicketFailure('Attachment file is unavailable.');
        }
        final file = File(path);
        if (await file.length() != row['byte_size']) {
          throw const TicketFailure('Attachment integrity check failed.');
        }
        final bytes = await file.readAsBytes();
        if (sha256.convert(bytes).toString() != row['sha256']) {
          throw const TicketFailure('Attachment integrity check failed.');
        }
        return (
          path,
          row['original_name'] as String,
          row['mime_type'] as String,
          bytes,
        );
      });
  Future<void> _open(String id) async {
    final ready = await _ready(id);
    final result = await OpenFilex.open(ready.$1, type: ready.$3);
    if (result.type != ResultType.done) {
      throw const TicketFailure(
        'No application could open this file. Try Save a copy instead.',
      );
    }
  }

  Future<void> _save(String id) async {
    final ready = await _ready(id);
    final output = await FilePicker.platform.saveFile(
      fileName: ready.$2,
      type: FileType.custom,
      allowedExtensions: [p.extension(ready.$2).substring(1)],
      bytes: Platform.isAndroid ? ready.$4 : null,
    );
    if (output != null && Platform.isWindows) {
      if (p.equals(p.normalize(root), p.normalize(output)) ||
          p.isWithin(p.dirname(p.normalize(root)), p.normalize(output))) {
        throw const TicketFailure('Save the copy outside application storage.');
      }
      await File(output).writeAsBytes(ready.$4, flush: true);
    }
  }
}
