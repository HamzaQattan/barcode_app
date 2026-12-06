import 'package:flutter/material.dart';

import '../../utils/validators.dart';
import '../../widgets/password_field.dart';
import '../../services/api_exception.dart';
import 'login_layout.dart';
import 'teacher_register_screen.dart';

class TeacherLoginScreen extends StatefulWidget {
  const TeacherLoginScreen({
    super.key,
    required this.onSignIn,
    required this.onRegister,
    required this.demo,
  });

  final TeacherRegistration onRegister;
  final bool demo;

  final Future<void> Function({required String email, required String password})
  onSignIn;

  @override
  State<TeacherLoginScreen> createState() => _TeacherLoginScreenState();
}

class _TeacherLoginScreenState extends State<TeacherLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _email.dispose();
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
      await widget.onSignIn(email: _email.text, password: _password.text);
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
    return LoginLayout(
      title: 'دخول المدرّس',
      formKey: _formKey,
      children: [
        TextFormField(
          controller: _email,
          textInputAction: TextInputAction.next,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'البريد الإلكتروني أو اسم المستخدم',
          ),
          validator: Validators.username,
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
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (context) => TeacherRegisterScreen(
                      onRegister: widget.onRegister,
                      demo: widget.demo,
                    ),
                  ),
                ),
          child: const Text('إنشاء حساب مدرس'),
        ),
        if (!widget.demo)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'تحتاج إلى رمز من القسم عند إنشاء حساب المدرّس.',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
