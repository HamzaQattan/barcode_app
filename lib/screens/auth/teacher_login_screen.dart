import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../utils/validators.dart';
import '../../widgets/password_field.dart';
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LoginLayout(
      title: 'دخول المدرّس',
      subtitle: 'إدارة المحاضرات ومتابعة الحضور',
      icon: Icons.school_outlined,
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
        const SizedBox(height: 14),
        PasswordField(
          controller: _password,
          validator: Validators.loginPassword,
        ),
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.login_rounded),
          label: const Text('تسجيل الدخول'),
        ),
        const SizedBox(height: 8),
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
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'تحتاج إلى رمز من القسم عند إنشاء حساب المدرّس.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
