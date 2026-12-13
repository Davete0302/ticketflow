import '../network/api_client.dart';
import 'package:flutter/foundation.dart';
import '../models/ticket.dart';
import '../services/administration_service.dart';
import '../services/password_service.dart';
import '../services/report_service.dart';
import '../network/remote_ticket_service.dart';
import 'dart:async';

class ReportProvider extends ChangeNotifier {
  ReportProvider(this.service, {this.dashboard = false}) {
    service.tickets.revision.addListener(_changed);
    if (!dashboard) {
      final now = DateTime.now().toUtc().add(const Duration(hours: 8));
      filter = ReportFilter.days(now.subtract(const Duration(days: 29)), now);
    }
  }
  final ReportService service;
  final bool dashboard;
  ReportFilter filter = const ReportFilter();
  ReportData? data, trendData;
  List<Ticket> recentTickets = [];
  String? recentTicketsError;
  TicketOptions? options;
  bool loading = false, _disposed = false;
  String? error;
  int _request = 0;
  Timer? _refreshTimer;
  bool _fetching = false, _queued = false;
  void _changed() {
    if (service.tickets is RemoteTicketService) {
      final kind = (service.tickets as RemoteTicketService).api.liveResource;
      if ({'catalog', 'access', 'administration', 'reconnect'}.contains(kind))
        options = null;
      if (kind == 'access') {
        _request++;
        data = null;
        recentTickets = [];
        trendData = null;
        notifyListeners();
      }
    }
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 400), () {
      if (_fetching) {
        _queued = true;
      } else {
        load();
      }
    });
  }

  Future<void> load([ReportFilter? next]) async {
    if (_disposed) return;
    if (next != null) {
      filter = next;
      if (_fetching) _queued = true;
    }
    if (_fetching) return;
    _fetching = true;
    final request = ++_request, snapshot = filter;
    loading = data == null;
    error = null;
    notifyListeners();
    try {
      final result = await service.load(snapshot, dashboard: dashboard),
          choices = options ?? await service.tickets.options();
      if (!_disposed && request == _request && identical(snapshot, filter)) {
        data = result;
        options = choices;
        if (dashboard) {
          try {
            final recent = await service.tickets.list(
              const TicketQuery(sort: 'updated'),
            );
            final now = DateTime.now().toUtc().add(const Duration(hours: 8));
            final trend = await service.load(
              ReportFilter.days(now.subtract(const Duration(days: 29)), now),
            );
            if (!_disposed && request == _request) {
              recentTickets = recent.tickets;
              trendData = trend;
              recentTicketsError = null;
            }
          } on AccountFailure catch (e) {
            if (!_disposed && request == _request) {
              recentTicketsError = e.message;
              if (e is ApiFailure && {401, 403, 404}.contains(e.status)) {
                recentTickets = [];
                trendData = null;
              }
            }
          }
        }
      }
    } on AccountFailure catch (failure) {
      if (!_disposed && request == _request) {
        error = failure.message;
        if (failure is ApiFailure && {401, 403, 404}.contains(failure.status)) {
          data = null;
          recentTickets = [];
          trendData = null;
        }
      }
    } catch (_) {
      if (!_disposed && request == _request)
        error = 'Statistics could not be loaded.';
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

  Future<List<int>> export() => service.csv(filter);
  @override
  void dispose() {
    _disposed = true;
    _request++;
    _refreshTimer?.cancel();
    service.tickets.revision.removeListener(_changed);
    data = null;
    options = null;
    super.dispose();
  }
}

class AdministrationProvider extends ChangeNotifier {
  AdministrationProvider(this.service) {
    if (service.tickets is RemoteTicketService)
      (service.tickets as RemoteTicketService).api.liveRevision.addListener(
        _liveChanged,
      );
  }
  Timer? _liveTimer;
  void _liveChanged() {
    final api = (service.tickets as RemoteTicketService).api;
    if (!{
      'administration',
      'access',
      'catalog',
      'reconnect',
    }.contains(api.liveResource))
      return;
    if (api.liveResource == 'access') {
      data = null;
      notifyListeners();
    }
    _liveTimer?.cancel();
    _liveTimer = Timer(const Duration(milliseconds: 350), () {
      if (!working && !_disposed) load();
    });
  }

  final AdministrationService service;
  AdministrationData? data;
  bool working = false, _disposed = false;
  String? error;
  Future<bool> execute(Future<void> Function() action) async {
    if (working || _disposed) return false;
    working = true;
    error = null;
    notifyListeners();
    var success = false;
    try {
      await action();
      final updated = await service.load();
      if (!_disposed) data = updated;
      success = true;
    } on AccountFailure catch (failure) {
      if (!_disposed) error = failure.message;
    } catch (_) {
      if (!_disposed) error = 'Administration operation failed.';
    } finally {
      working = false;
      if (!_disposed) notifyListeners();
    }
    return success;
  }

  Future<void> load() async {
    await execute(() async {});
  }

  @override
  void dispose() {
    _disposed = true;
    data = null;
    _liveTimer?.cancel();
    if (service.tickets is RemoteTicketService)
      (service.tickets as RemoteTicketService).api.liveRevision.removeListener(
        _liveChanged,
      );
    super.dispose();
  }
}
