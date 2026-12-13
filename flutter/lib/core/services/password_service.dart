import 'dart:convert';
import 'dart:isolate';
import 'package:bcrypt/bcrypt.dart';
import '../constants/auth_constants.dart';
import '../constants/auth_labels.dart';

class AccountFailure implements Exception {
  const AccountFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class PasswordService {
  const PasswordService({this.rounds = AuthConstants.bcryptRounds});
  final int rounds;
  static void validate(String value) {
    if (value.runes.length < AuthConstants.minPasswordLength ||
        utf8.encode(value).length > AuthConstants.maxPasswordBytes ||
        value.contains('\u0000')) {
      throw const AccountFailure(AuthLabels.policy);
    }
  }

  Future<String> hash(String password) async {
    validate(password);
    final cost = rounds;
    return Isolate.run(
      () => BCrypt.hashpw(password, BCrypt.gensalt(logRounds: cost)),
    );
  }

  Future<bool> verify(String password, String hash) async {
    if (utf8.encode(password).length > AuthConstants.maxPasswordBytes ||
        password.contains('\u0000')) {
      return false;
    }
    return Isolate.run(() {
      try {
        return BCrypt.checkpw(password, hash);
      } catch (_) {
        return false;
      }
    });
  }
}
