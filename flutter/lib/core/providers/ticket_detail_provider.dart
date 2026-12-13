import 'package:flutter/foundation.dart';
import 'dart:async';
import '../network/remote_ticket_service.dart';
import '../network/api_client.dart';
import '../constants/app_constants.dart';
import '../constants/ticket_constants.dart';
import '../models/ticket.dart';
import '../services/attachment_service.dart';
import '../services/password_service.dart';
import '../services/ticket_service.dart';

class TicketDetailProvider extends ChangeNotifier {
  TicketDetailProvider(this.service, this.files, this.id) {
    if (service is RemoteTicketService)
      (service as RemoteTicketService).api.liveRevision.addListener(
        _liveChanged,
      );
  }
  bool hasDraft = false, updatesAvailable = false;
  Timer? _liveTimer;
  void _liveChanged() {
    if (_disposed || id == null) return;
    final api = (service as RemoteTicketService).api;
    if ({'notifications', 'knowledge', 'ai'}.contains(api.liveResource)) return;
    if (api.liveResource == 'ticket' &&
        (api.liveTicketId != id ||
            (api.liveTicketVersion != null &&
                detail != null &&
                api.liveTicketVersion! <= detail!.ticket.version)))
      return;
    if ({'catalog', 'administration', 'reconnect'}.contains(api.liveResource))
      options = null;
    if (api.liveResource == 'access') {
      _generation++;
      detail = null;
      options = null;
      notifyListeners();
    } else if (hasDraft || working) {
      updatesAvailable = true;
      notifyListeners();
      return;
    }
    _liveTimer?.cancel();
    _liveTimer = Timer(const Duration(milliseconds: 250), () {
      if (!working && !_disposed) load();
    });
  }

  final TicketService service;
  final AttachmentService files;
  final String? id;
  TicketDetail? detail;
  TicketOptions? options;
  bool loading = false, working = false, conflict = false, _disposed = false;
  bool _fetching = false;
  int _generation = 0;
  String? error;
  Future<void> load() async {
    if (_disposed || working) return;
    updatesAvailable = false;
    if (_fetching) return;
    _fetching = true;
    _liveTimer?.cancel();
    final generation = _generation;
    loading = detail == null;
    error = null;
    conflict = false;
    notifyListeners();
    try {
      final choices = options ?? await service.options(),
          value = id == null ? null : await service.detail(id!);
      if (!_disposed && generation == _generation) {
        options = choices;
        detail = value;
      }
    } on AccountFailure catch (failure) {
      if (!_disposed) {
        error = failure.message;
        if (failure is ApiFailure && {401, 403, 404}.contains(failure.status))
          detail = null;
      }
    } catch (_) {
      if (!_disposed) {
        error = TicketLabels.failed;
      }
    } finally {
      _fetching = false;
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> execute(Future<void> Function(Ticket ticket) operation) async {
    if (working || loading || detail == null || _disposed) return false;
    _generation++;
    _liveTimer?.cancel();
    working = true;
    error = null;
    conflict = false;
    notifyListeners();
    var success = false;
    try {
      await operation(detail!.ticket);
      final refreshed = await service.detail(id!);
      _liveTimer?.cancel();
      if (!_disposed) detail = refreshed;
      success = true;
    } on AccountFailure catch (failure) {
      if (!_disposed) {
        error = failure.message;
        conflict = failure is TicketFailure && failure.conflict;
      }
    } catch (_) {
      if (!_disposed) error = TicketLabels.failed;
    } finally {
      if (!_disposed) {
        working = false;
        notifyListeners();
      }
    }
    return success;
  }

  Future<Ticket?> create({
    required String title,
    required String description,
    required TicketType type,
    required String categoryId,
    required TicketPriority priority,
    String? requesterId,
    String? assigneeId,
    String? teamId,
    List<AttachmentInput> attachments = const [],
  }) async {
    if (working || _disposed) return null;
    working = true;
    error = null;
    notifyListeners();
    Ticket? created;
    try {
      created = await service.create(
        title: title,
        description: description,
        type: type,
        categoryId: categoryId,
        priority: priority,
        requesterId: requesterId,
        assigneeId: assigneeId,
        teamId: teamId,
      );
      if (attachments.isNotEmpty) {
        await files.add(created.id, created.version, attachments);
      }
    } on AccountFailure catch (failure) {
      if (!_disposed) error = failure.message;
    } catch (_) {
      if (!_disposed) error = TicketLabels.failed;
    } finally {
      if (!_disposed) {
        working = false;
        notifyListeners();
      }
    }
    return created; // A file failure never makes the UI retry an already-created ticket.
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    if (service is RemoteTicketService)
      (service as RemoteTicketService).api.liveRevision.removeListener(
        _liveChanged,
      );
    _disposed = true;
    detail = null;
    options = null;
    super.dispose();
  }
}
