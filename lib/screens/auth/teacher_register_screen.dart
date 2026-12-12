import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../services/mock_attendance_api.dart';
import '../../utils/validators.dart';
import '../../widgets/account_form_section.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/password_field.dart';

typedef TeacherRegistration = Future<void> Function({
  required String fullName,
  required String email,
  required String password,
  required String username,
  required String enrollmentCode,
});

class TeacherRegisterScreen extends StatefulWidget {
  const TeacherRegisterScreen({
    super.key,
    required this.onRegister,
    required this.demo,
  });

  final TeacherRegistration onRegister;
  final bool demo;

  @override
  State<TeacherRegisterScreen> createState() => _TeacherRegisterScreenState();
}

class _TeacherRegisterScreenState extends State<TeacherRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  late final _fullName = TextEditingController(
    text: widget.demo ? 'خالد كشميري' : null,
  );
  bool _submitting = false;

  @override
  void dispose() {
    _email.dispose();
    _username.dispose();
    _code.dispose();
    _password.dispose();
    _fullName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);

    try {
      await widget.onRegister(
        fullName: _fullName.text,
        email: _email.text,
        username: _username.text,
        password: _password.text,
        enrollmentCode: _code.text.trim(),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('تعذّر إنشاء الحساب. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        appBar: barcodeAppBar(),
        body: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppScreenHeader(title: 'إنشاء حساب مدرس'),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Form(
                      key: _formKey,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AccountFormSection(
                              title: 'البيانات الشخصية',
                              children: [
                                TextFormField(
                                  controller: _fullName,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'الاسم الكامل',
                                  ),
                                  validator: Validators.fullName,
                                ),
                                TextFormField(
                                  controller: _email,
                                  textInputAction: TextInputAction.next,
                                  keyboardType: TextInputType.emailAddress,
                                  textDirection: TextDirection.ltr,
                                  decoration: const InputDecoration(
                                    labelText: 'البريد الإلكتروني',
                                  ),
                                  validator: Validators.email,
                                ),
                                TextFormField(
                                  controller: _username,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  textDirection: TextDirection.ltr,
                                  decoration: const InputDecoration(
                                    labelText: 'اسم المستخدم',
                                  ),
                                  validator: Validators.newUsername,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            AccountFormSection(
                              title: 'بيانات الدخول',
                              children: [
                                PasswordField(
                                  controller: _password,
                                  validator: Validators.newPassword,
                                ),
                                PasswordField(
                                  controller: _code,
                                  label: 'رمز إنشاء حساب المدرّس',
                                  validator: (value) =>
                                      (value ?? '').trim().isEmpty
                                      ? 'أدخل الرمز الذي أصدره القسم'
                                      : null,
                                ),
                                if (widget.demo)
                                  Text(
                                    'رمز التجربة ${MockAttendanceApi.demoTeacherEnrollmentCode}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            FilledButton(
                              onPressed: _submitting ? null : _submit,
                              child: const Text('إنشاء الحساب'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
