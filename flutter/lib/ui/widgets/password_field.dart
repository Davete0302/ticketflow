import 'package:flutter/material.dart';
import '../../core/constants/auth_labels.dart';

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.onSubmit,
    this.confirm,
    this.newPassword = false,
    this.enabled = true,
  });
  final TextEditingController controller;
  final String label;
  final String? Function()? confirm;
  final VoidCallback? onSubmit;
  final bool newPassword;
  final bool enabled;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    enabled: widget.enabled,
    enableSuggestions: false,
    autocorrect: false,
    autofillHints: const [],
    textInputAction: widget.onSubmit == null
        ? TextInputAction.next
        : TextInputAction.done,
    decoration: InputDecoration(
      labelText: widget.label,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() {
          _hidden = !_hidden;
        }),
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    ),
    validator: (value) {
      if (value == null || value.isEmpty) return AuthLabels.required;
      if (widget.confirm != null && value != widget.confirm!()) {
        return AuthLabels.passwordMismatch;
      }
      return null;
    },
    onFieldSubmitted: (_) => widget.onSubmit?.call(),
  );
}
