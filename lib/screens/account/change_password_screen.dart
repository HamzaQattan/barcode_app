import 'package:flutter/material.dart';

import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/auth_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/account_form_section.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/password_field.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _username = TextEditingController();
  final _code = TextEditingController();
  bool get _isTeacher => widget.auth.user?.role == UserRole.teacher;
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _username.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (_isTeacher) {
        final username = _username.text.trim();
        final password = _password.text;
        if (username.isEmpty && password.isEmpty) {
          _showError('أدخل اسم مستخدم جديداً أو كلمة مرور جديدة.');
          return;
        }
        await widget.auth.updateTeacherCredentials(
          currentPassword: _current.text,
          enrollmentCode: _code.text.trim(),
          newUsername: username.isEmpty ? null : username,
          newPassword: password.isEmpty ? null : password,
        );
      } else {
        await widget.auth.changePassword(
          currentPassword: _current.text,
          newPassword: _password.text,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (mounted) _showError(error.message);
    } catch (_) {
      if (mounted) _showError('تعذّر تغيير كلمة المرور. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _validateConfirmation(String? value) {
    if (_isTeacher && _password.text.isEmpty && (value ?? '').isEmpty) {
      return null;
    }
    if (value == null || value.isEmpty) return 'أعد كتابة كلمة المرور الجديدة.';
    if (value != _password.text) return 'كلمتا المرور غير متطابقتين.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: barcodeAppBar(),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppScreenHeader(
                title: _isTeacher ? 'تغيير بيانات الدخول' : 'تغيير كلمة المرور',
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Form(
                      key: _formKey,
                      child: SingleChildScrollView(
                        padding: AppTheme.contentPadding,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 16,
                          children: [
                            AccountFormSection(
                              title: 'التحقق الحالي',
                              children: [
                                PasswordField(
                                  controller: _current,
                                  label: 'كلمة المرور الحالية',
                                  validator: Validators.loginPassword,
                                ),
                                if (_isTeacher)
                                  PasswordField(
                                    controller: _code,
                                    label: 'رمز إنشاء حساب المدرّس الأصلي',
                                    validator: (value) =>
                                        (value ?? '').trim().isEmpty
                                        ? 'أدخل رمز إنشاء الحساب الأصلي'
                                        : null,
                                  ),
                              ],
                            ),
                            AccountFormSection(
                              title: _isTeacher
                                  ? 'بيانات الدخول الجديدة'
                                  : 'كلمة المرور الجديدة',
                              children: [
                                if (_isTeacher)
                                  TextFormField(
                                    controller: _username,
                                    autocorrect: false,
                                    textDirection: TextDirection.ltr,
                                    decoration: const InputDecoration(
                                      labelText: 'اسم مستخدم جديد (اختياري)',
                                    ),
                                    validator: (value) =>
                                        (value ?? '').trim().isEmpty
                                        ? null
                                        : Validators.newUsername(value),
                                  ),
                                PasswordField(
                                  controller: _password,
                                  label: _isTeacher
                                      ? 'كلمة مرور جديدة (اختيارية)'
                                      : 'كلمة المرور الجديدة',
                                  validator: (value) =>
                                      _isTeacher && (value ?? '').isEmpty
                                      ? null
                                      : Validators.newPassword(value),
                                ),
                                PasswordField(
                                  controller: _confirmation,
                                  label: 'تأكيد كلمة المرور الجديدة',
                                  validator: _validateConfirmation,
                                ),
                              ],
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
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border(top: BorderSide(color: colors.outlineVariant)),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: const Icon(Icons.lock_outline_rounded),
                      label: Text(
                        _isTeacher ? 'حفظ بيانات الدخول' : 'حفظ كلمة المرور',
                      ),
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
