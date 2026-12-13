import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../services/attachment_service.dart';
import '../services/ticket_service.dart';
import 'api_client.dart';

class RemoteAttachmentService extends AttachmentService {
  RemoteAttachmentService(TicketService tickets, String root, this.api)
    : super(tickets, root);
  final ApiClient api;
  @override
  Future<void> add(
    String id,
    int version,
    List<AttachmentInput> inputs, {
    bool internal = false,
    String? commentId,
  }) => coordinator.attachment(() async {
    if (inputs.isEmpty) return;
    if (inputs.length > 5)
      throw const TicketFailure('Choose at most five files.');
    final boundary = 'TicketFlow${const Uuid().v4()}',
        builder = BytesBuilder(copy: false);
    void field(String name, String value) => builder.add(
      utf8.encode(
        '--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n',
      ),
    );
    field('version', '$version');
    field('internal', internal ? '1' : '0');
    if (commentId != null) field('comment_id', commentId);
    for (final input in inputs) {
      final name = AttachmentService.safeName(input.name),
          bytes = BytesBuilder(copy: false);
      var count = 0;
      await for (final chunk in input.read()) {
        count += chunk.length;
        if (count > 10 * 1024 * 1024)
          throw const TicketFailure('Each attachment must be at most 10 MiB.');
        bytes.add(chunk);
      }
      final content = bytes.takeBytes();
      if (content.isEmpty)
        throw const TicketFailure('Empty files are not supported.');
      final mime = AttachmentService.contentType(name, content);
      builder.add(
        utf8.encode(
          '--$boundary\r\nContent-Disposition: form-data; name="files[]"; filename="$name"\r\nContent-Type: $mime\r\n\r\n',
        ),
      );
      builder.add(content);
      builder.add(utf8.encode('\r\n'));
    }
    builder.add(utf8.encode('--$boundary--\r\n'));
    await api.bytes(
      'POST',
      'tickets/$id/attachments',
      multipart: builder.takeBytes(),
      contentType: 'multipart/form-data; boundary=$boundary',
    );
    tickets.changed();
  });
  @override
  Future<void> open(String id) => coordinator.attachment(() async {
    final bytes = await api.bytes(
      'GET',
      'attachments/$id',
      limit: 10 * 1024 * 1024,
    );
    // Infer a safe permitted extension; no server-supplied path is trusted.
    final extension = bytes.length >= 4 && bytes[0] == 37 && bytes[1] == 80
        ? 'pdf'
        : bytes.length >= 4 && bytes[0] == 137 && bytes[1] == 80
        ? 'png'
        : bytes.length >= 3 && bytes[0] == 255 && bytes[1] == 216
        ? 'jpg'
        : 'txt';
    AttachmentService.contentType('download.$extension', bytes);
    await Directory(root).create(recursive: true);
    final file = File(p.join(root, '${const Uuid().v4()}.$extension'));
    await file.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(file.path);
    if (result.type != ResultType.done)
      throw const TicketFailure(
        'No associated viewer could open this attachment.',
      );
  });
  @override
  Future<void> save(String id) => coordinator.attachment(() async {
    final bytes = await api.bytes(
          'GET',
          'attachments/$id',
          limit: 10 * 1024 * 1024,
        ),
        output = await FilePicker.platform.saveFile(
          fileName: 'ticketflow-attachment',
          bytes: Platform.isAndroid ? bytes : null,
        );
    if (output != null && Platform.isWindows) {
      final appRoot = p.dirname(root);
      if (p.equals(p.normalize(appRoot), p.normalize(output)) ||
          p.isWithin(p.normalize(appRoot), p.normalize(output)))
        throw const TicketFailure('Save outside application storage.');
      await File(output).writeAsBytes(bytes, flush: true);
    }
  });
}
