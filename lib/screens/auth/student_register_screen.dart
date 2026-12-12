import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../services/demo_student_roster.dart';
import '../../utils/validators.dart';
import '../../widgets/account_form_section.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/password_field.dart';

typedef StudentRegistration = Future<void> Function({
  required String universityNumber,
  required String password,
});

class StudentRegisterScreen extends StatefulWidget {
  const StudentRegisterScreen({
    super.key,
    required this.onRegister,
    required this.demo,
  });

  final StudentRegistration onRegister;
  final bool demo;

  @override
  State<StudentRegisterScreen> createState() => _StudentRegisterScreenState();
}

class _StudentRegisterScreenState extends State<StudentRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _universityNumber = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _universityNumber.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);

    try {
      await widget.onRegister(
        universityNumber: _universityNumber.text,
        password: _password.text,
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
              AppScreenHeader(
                title: widget.demo ? 'إنشاء حساب طالب تجريبي' : 'إنشاء حساب طالب',
              ),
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
                          spacing: 16,
                          children: [
                            AccountFormSection(
                              title: 'القيد الجامعي',
                              children: [
                                Text(
                                  'يعتمد حسابك الاسم والسنة والفئة من قائمة إدارة القسم.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                TextFormField(
                                  controller: _universityNumber,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.next,
                                  textDirection: TextDirection.ltr,
                                  decoration: const InputDecoration(
                                    labelText: 'الرقم الجامعي',
                                  ),
                                  validator: Validators.universityNumber,
                                ),
                                if (widget.demo)
                                  Text(
                                    'جرّب الرقم ${demoStudentRoster.keys.first} من القائمة التجريبية.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            AccountFormSection(
                              title: 'بيانات الدخول',
                              children: [
                                PasswordField(
                                  controller: _password,
                                  validator: Validators.newPassword,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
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
