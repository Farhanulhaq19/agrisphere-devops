import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/business/shared/validators.dart';
import 'package:agrisphere/presentation/auth/widgets/auth_widgets.dart';
import 'package:agrisphere/presentation/auth/widgets/password_strength.dart';
import 'package:agrisphere/business/auth/auth_logic.dart';
import 'package:agrisphere/presentation/auth/screens/forgot_password_screen.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _hide = true;
  bool _loading = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final res = await AuthLogic.api.changePassword(
      currentPassword: _currentCtrl.text,
      newPassword: _newCtrl.text,
    );
    if (!mounted) return;
    setState(() => _loading = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(res.message))));
    if (res.success) Navigator.pop(context);
  }

  /// Don't remember the current password? Reset it with a code sent to the account email.
  Future<void> _forgot() async {
    final me = await AuthLogic.api.session();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: me?.email ?? '', loggedIn: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final eye = IconButton(
      icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
      onPressed: () => setState(() => _hide = !_hide),
    );
    return AuthScaffold(
      title: tr('Change password'),
      subtitle: tr('Use at least 8 characters with a number.'),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            AppTextField(
              label: tr('Current password'),
              hint: tr('Your current password'),
              icon: Icons.lock_outline,
              controller: _currentCtrl,
              obscure: _hide,
              suffix: eye,
              validator: Validators.loginPassword,
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _forgot,
                child: Text(tr('Forgot password?'), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            AppTextField(
              label: tr('New password'),
              hint: tr('New password'),
              icon: Icons.lock_reset,
              controller: _newCtrl,
              obscure: _hide,
              validator: Validators.newPassword,
            ),
            AnimatedBuilder(
              animation: _newCtrl,
              builder: (context, child) => PasswordStrength(_newCtrl.text),
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: tr('Confirm new password'),
              hint: tr('Type it again'),
              icon: Icons.lock_reset,
              controller: _confirmCtrl,
              obscure: _hide,
              validator: Validators.sameAs(() => _newCtrl.text),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: tr('Save new password'),
              icon: Icons.check,
              loading: _loading,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
