import 'package:flutter/material.dart';

import '../../utils/validators.dart';
import '../../widgets/password_field.dart';
import '../../services/api_exception.dart';
import 'login_layout.dart';
import 'student_register_screen.dart';

class StudentLoginScreen extends StatefulWidget {
  const StudentLoginScreen({
    super.key,
    required this.onSignIn,
    this.onRegister,
    this.demo = false,
  });

  final StudentRegistration? onRegister;
  final bool demo;

  final Future<void> Function({
    required String username,
    required String password,
  })
  onSignIn;

  @override
  State<StudentLoginScreen> createState() => _StudentLoginScreenState();
}

class _StudentLoginScreenState extends State<StudentLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    try {
      await widget.onSignIn(username: _username.text, password: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } catch (_) {
      if (!mounted) return;
      _showMessage('تعذّر تسجيل الدخول. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final register = widget.onRegister;
    return LoginLayout(
      title: 'دخول الطالب',
      formKey: _formKey,
      children: [
        TextFormField(
          controller: _username,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'الرقم الجامعي أو اسم المستخدم',
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'أدخل الرقم الجامعي أو اسم المستخدم'
              : null,
        ),
        const SizedBox(height: 16),
        PasswordField(
          controller: _password,
          validator: Validators.loginPassword,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: const Icon(Icons.login),
          label: const Text('تسجيل الدخول'),
        ),
        if (register != null)
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (context) => StudentRegisterScreen(
                        onRegister: register,
                        demo: widget.demo,
                      ),
                    ),
                  ),
            child: Text(
              widget.demo ? 'إنشاء حساب طالب تجريبي' : 'إنشاء حساب طالب',
            ),
          ),
        if (register == null)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'استخدم الحساب الذي خصّصه لك القسم.',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
