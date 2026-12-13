import '../network/api_client.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import '../network/remote_ticket_service.dart';
import '../constants/ticket_constants.dart';
import '../models/ticket.dart';
import '../services/password_service.dart';
import '../services/ticket_service.dart';

class TicketListProvider extends ChangeNotifier {
  TicketListProvider(this.service) {
    if (service is RemoteTicketService)
      (service as RemoteTicketService).api.liveRevision.addListener(
        _liveChanged,
      );
  }
  Timer? _liveTimer;
  void _liveChanged() {
    if (_disposed) return;
    final api = (service as RemoteTicketService).api;
    if ({'notifications', 'knowledge', 'ai'}.contains(api.liveResource)) return;
    if (api.liveResource == 'access') {
      _request++;
      page = const TicketPage([], 0);
      options = null;
      notifyListeners();
    }
    _liveTimer?.cancel();
    _liveTimer = Timer(const Duration(milliseconds: 250), () {
      if ({
        'catalog',
        'administration',
        'access',
        'reconnect',
      }.contains(api.liveResource))
        options = null;
      if (_fetching) {
        _queued = true;
      } else {
        load();
      }
    });
  }

  final TicketService service;
  TicketQuery query = const TicketQuery();
  TicketPage page = const TicketPage([], 0);
  TicketOptions? options;
  bool loading = false,
      _disposed = false,
      _fetching = false,
      _queued = false,
      _loaded = false;
  String? error;
  int _request = 0;
  Future<void> load([TicketQuery? next]) async {
    if (_disposed) return;
    if (next != null) {
      query = next;
      if (_fetching) _queued = true;
    }
    if (_fetching) return;
    _fetching = true;
    final request = ++_request, snapshot = query;
    loading = !_loaded;
    error = null;
    notifyListeners();
    try {
      final result = await service.list(snapshot),
          choices = options ?? await service.options();
      if (!_disposed && request == _request && identical(snapshot, query)) {
        _loaded = true;
        page = result;
        options = choices;
      }
    } on AccountFailure catch (failure) {
      if (!_disposed && request == _request) {
        error = failure.message;
        if (failure is ApiFailure && {401, 403, 404}.contains(failure.status)) {
          page = const TicketPage([], 0);
          options = null;
        }
      }
    } catch (_) {
      if (!_disposed && request == _request) error = TicketLabels.failed;
    } finally {
      _fetching = false;
      if (!_disposed) {
        loading = false;
        notifyListeners();
        if (_queued) {
          _queued = false;
          load();
        }
      }
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    if (service is RemoteTicketService)
      (service as RemoteTicketService).api.liveRevision.removeListener(
        _liveChanged,
      );
    _disposed = true;
    _request++;
    super.dispose();
  }
}
