import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/auth_labels.dart';
import '../../../core/providers/auth_provider.dart';
import '../../widgets/password_field.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.requiredChange = false});
  final bool requiredChange;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController(),
      _next = TextEditingController(),
      _confirm = TextEditingController();
  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final auth = context.read<AuthProvider>();
    if (auth.loading || !_form.currentState!.validate()) return;
    final success = await auth.changePassword(_current.text, _next.text);
    if (!mounted) return;
    _current.clear();
    _next.clear();
    _confirm.clear();
    if (success && !widget.requiredChange) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(AuthLabels.saved)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 500),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.requiredChange
                      ? AuthLabels.forcePassword
                      : AuthLabels.changePassword,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  widget.requiredChange
                      ? AuthLabels.forceDetail
                      : AuthLabels.policy,
                ),
                const SizedBox(height: 24),
                PasswordField(
                  controller: _current,
                  label: AuthLabels.currentPassword,
                  enabled: !auth.loading,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _next,
                  label: AuthLabels.newPassword,
                  newPassword: true,
                  enabled: !auth.loading,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _confirm,
                  label: AuthLabels.confirmPassword,
                  confirm: () => _next.text,
                  onSubmit: _save,
                  enabled: !auth.loading,
                ),
                if (widget.requiredChange) ...[
                  const SizedBox(height: 12),
                  const Text(AuthLabels.policy),
                ],
                if (auth.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    auth.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: auth.loading ? null : _save,
                  child: Text(
                    auth.loading ? 'Saving…' : AuthLabels.changePassword,
                  ),
                ),
                if (widget.requiredChange)
                  TextButton(
                    onPressed: auth.loading ? null : auth.logout,
                    child: const Text(AuthLabels.logout),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return widget.requiredChange
        ? Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: content,
                ),
              ),
            ),
          )
        : content;
  }
}
