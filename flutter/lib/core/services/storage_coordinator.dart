import 'password_service.dart';

/// Coordinates filesystem work that spans more than one SQLite transaction.
class StorageCoordinator {
  int _attachments = 0;
  bool _maintenance = false, _retired = false;
  Future<T> attachment<T>(Future<T> Function() work) async {
    if (_maintenance || _retired)
      throw const AccountFailure(
        'Storage maintenance is active. Please try again later.',
      );
    _attachments++;
    try {
      return await work();
    } finally {
      _attachments--;
    }
  }

  Future<T> maintenance<T>(Future<T> Function() work) async {
    if (_maintenance || _retired || _attachments != 0)
      throw const AccountFailure(
        'Wait for active attachment operations to finish before maintenance.',
      );
    _maintenance = true;
    try {
      return await work();
    } finally {
      _maintenance = false;
    }
  }

  void retire() {
    _retired = true;
  }
}
