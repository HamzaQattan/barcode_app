import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../services/mock_attendance_api.dart';
import '../../utils/validators.dart';
import '../../widgets/glass_auth_scaffold.dart';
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

class _TeacherRegisterScreenState extends State<TeacherRegisterScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  late final _fullName = TextEditingController(
    text: widget.demo ? 'خالد كشميري' : null,
  );
  late final AnimationController _celebration;

  GlassAuthPhase _phase = GlassAuthPhase.idle;
  String? _error;
  int _shakeTick = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _celebration = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
    );
  }

  @override
  void dispose() {
    _celebration.dispose();
    _email.dispose();
    _username.dispose();
    _code.dispose();
    _password.dispose();
    _fullName.dispose();
    super.dispose();
  }

  void _completeNavigation() {
    if (!mounted || _finished) return;
    _finished = true;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _submit() async {
    if (_phase != GlassAuthPhase.idle || !_formKey.currentState!.validate()) {
      if (_phase == GlassAuthPhase.idle) {
        setState(() => _shakeTick++);
      }
      return;
    }

    setState(() {
      _phase = GlassAuthPhase.loading;
      _error = null;
    });

    try {
      await widget.onRegister(
        fullName: _fullName.text,
        email: _email.text,
        username: _username.text,
        password: _password.text,
        enrollmentCode: _code.text.trim(),
      );

      if (!mounted) return;
      setState(() => _phase = GlassAuthPhase.success);
      await _celebration.forward(from: 0);
      _completeNavigation();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = GlassAuthPhase.idle;
        _error = error.message;
        _shakeTick++;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = GlassAuthPhase.idle;
        _error = 'تعذّر إنشاء الحساب. حاول مرة أخرى.';
        _shakeTick++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayName = _fullName.text.trim();

    return GlassAuthScaffold(
      title: 'إنشاء حساب مدرس',
      subtitle: 'فعّل حسابك باستخدام رمز الدعوة الصادر عن القسم',
      formKey: _formKey,
      submitLabel: 'إنشاء الحساب',
      onSubmit: _submit,
      phase: _phase,
      celebration: _celebration,
      errorMessage: _error,
      shakeTick: _shakeTick,
      welcomeTitle: displayName.isEmpty ? 'مرحباً بك' : 'مرحباً، $displayName',
      welcomeSubtitle: 'تم إنشاء حساب المدرّس بنجاح · جارٍ فتح لوحة التحكم…',
      welcomeRoleLabel: 'المدرّس',
      onFinishNow: _completeNavigation,
      maxWidth: 468,
      formFields: [
        TextFormField(
          controller: _fullName,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'الاسم الكامل'),
          validator: Validators.fullName,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _email,
          textInputAction: TextInputAction.next,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
          validator: Validators.email,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _username,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'اسم المستخدم'),
          validator: Validators.newUsername,
        ),
        const SizedBox(height: 12),
        PasswordField(
          controller: _password,
          validator: Validators.newPassword,
        ),
        GlassPasswordMeter(controller: _password),
        const SizedBox(height: 14),
        PasswordField(
          controller: _code,
          label: 'رمز إنشاء حساب المدرّس',
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'أدخل الرمز الذي أصدره القسم'
              : null,
        ),
        if (widget.demo)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'رمز التجربة ${MockAttendanceApi.demoTeacherEnrollmentCode}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GlassAuthDivider(text: 'لديك حساب بالفعل؟'),
          const SizedBox(height: 12),
          GlassPillButton(
            label: 'العودة لتسجيل الدخول',
            onPressed: _phase != GlassAuthPhase.idle
                ? null
                : () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}
