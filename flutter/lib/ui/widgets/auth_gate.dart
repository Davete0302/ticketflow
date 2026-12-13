import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/auth_constants.dart';
import '../../core/constants/auth_labels.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/auth_service.dart';
import '../screens/auth/sign_in_screen.dart';
import '../screens/auth/change_password_screen.dart';
import 'app_error_view.dart';
import 'app_loading_view.dart';

/// The guard is rebuilt on every auth change, including direct named routes.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.child,
    this.adminOnly = false,
    this.requiredPermission = Permissions.manageUsers,
  });
  final String requiredPermission;
  final Widget child;
  final bool adminOnly;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return switch (auth.status) {
      AuthStatus.initializing => const Scaffold(body: AppLoadingView()),
      AuthStatus.setupRequired => const SignInScreen(setup: true),
      AuthStatus.signedOut => const SignInScreen(),
      AuthStatus.passwordRequired => const ChangePasswordScreen(
        requiredChange: true,
      ),
      AuthStatus.recovery => const Scaffold(
        body: AppErrorView(
          title: AuthLabels.recovery,
          message: AuthLabels.recoveryDetail,
        ),
      ),
      AuthStatus.authenticated =>
        adminOnly &&
                (auth.currentUser!.role != UserRole.administrator ||
                    !auth.hasPermission(requiredPermission))
            ? Scaffold(
                appBar: AppBar(),
                body: const AppErrorView(
                  title: AuthLabels.users,
                  message: AuthLabels.denied,
                ),
              )
            : child,
    };
  }
}
