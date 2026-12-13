import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/brand_mark.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/auth_labels.dart';
import '../../../core/providers/auth_provider.dart';
import '../../widgets/password_field.dart';
import '../../widgets/mode_settings_card.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.setup = false});
  final bool setup;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _identity = TextEditingController(),
      _mail = TextEditingController(),
      _password = TextEditingController(),
      _confirm = TextEditingController();
  @override
  void dispose() {
    for (final controller in [_name, _identity, _mail, _password, _confirm]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final auth = context.read<AuthProvider>();
    if (auth.loading || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (widget.setup) {
      await auth.setup(
        fullName: _name.text,
        login: _identity.text,
        mail: _mail.text,
        password: _password.text,
      );
    } else {
      await auth.login(_identity.text, _password.text);
    }
    // Password text never survives a completed attempt.
    if (mounted) {
      _password.clear();
      _confirm.clear();
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    bool email = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      autocorrect: false,
      keyboardType: email ? TextInputType.emailAddress : TextInputType.text,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? AuthLabels.required
          : null,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ModeSettingsCard(),
                        const SizedBox(height: 16),
                        const TicketFlowMark(size: 64),
                        const SizedBox(height: 12),
                        Text(
                          AppConstants.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          widget.setup ? AuthLabels.setup : AuthLabels.login,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.setup
                              ? AuthLabels.setupDetail
                              : AuthLabels.loginDetail,
                        ),
                        const SizedBox(height: 24),
                        if (widget.setup) _field(_name, AuthLabels.name),
                        _field(
                          _identity,
                          widget.setup
                              ? AuthLabels.username
                              : AuthLabels.identity,
                        ),
                        if (widget.setup)
                          _field(
                            _mail,
                            AuthLabels.email,
                            required: false,
                            email: true,
                          ),
                        PasswordField(
                          controller: _password,
                          label: AuthLabels.password,
                          onSubmit: widget.setup ? null : _submit,
                          enabled: !auth.loading,
                        ),
                        if (widget.setup) ...[
                          const SizedBox(height: 16),
                          PasswordField(
                            controller: _confirm,
                            label: AuthLabels.confirmPassword,
                            confirm: () => _password.text,
                            onSubmit: _submit,
                            enabled: !auth.loading,
                          ),
                          const SizedBox(height: 12),
                          const Text(AuthLabels.policy),
                        ],
                        if (auth.error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              auth.error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: auth.loading ? null : _submit,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: auth.loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    widget.setup
                                        ? AuthLabels.setup
                                        : AuthLabels.login,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
