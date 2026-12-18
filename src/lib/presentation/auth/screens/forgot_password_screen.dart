import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:flutter/services.dart';
import 'package:agrisphere/business/shared/validators.dart';
import 'package:agrisphere/presentation/auth/widgets/auth_widgets.dart';
import 'package:agrisphere/presentation/auth/screens/reset_password_screen.dart';
import 'package:agrisphere/business/auth/auth_logic.dart';

/// Step 1 of "Forgot password": ask for the email and send a 6-digit code.
class ForgotPasswordScreen extends StatefulWidget {
  final String email;

  /// Opened from "Change password" while logged in: after the reset, go back to the
  /// account screen instead of the login screen.
  final bool loggedIn;
  const ForgotPasswordScreen({super.key, this.email = '', this.loggedIn = false});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.email);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(msg))));
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final email = _emailCtrl.text.trim().toLowerCase();
    final res = await AuthLogic.api.forgotPassword(email);
    if (!mounted) return;
    setState(() => _loading = false);
    _toast(res.message);
    if (res.success) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ResetPasswordScreen(email: email, loggedIn: widget.loggedIn)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: tr('Forgot password?'),
      subtitle: tr('Enter your email and we will send you a 6-digit reset code.'),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            AppTextField(
              label: tr('Email'),
              hint: tr('ali.khan@email.com'),
              icon: Icons.mail_outline,
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
              ],
              validator: Validators.email,
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: tr('Send reset code'),
              icon: Icons.send_outlined,
              loading: _loading,
              onPressed: _send,
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: Text(tr(widget.loggedIn ? 'Back' : 'Back to login')),
            ),
          ],
        ),
      ),
    );
  }
}
