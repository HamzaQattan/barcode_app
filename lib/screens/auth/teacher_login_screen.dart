import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../utils/validators.dart';
import '../../widgets/glass_auth_scaffold.dart';
import '../../widgets/password_field.dart';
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

class _TeacherLoginScreenState extends State<TeacherLoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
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
    _password.dispose();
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
      await widget.onSignIn(email: _email.text, password: _password.text);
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
        _error = 'تعذّر تسجيل الدخول. حاول مرة أخرى.';
        _shakeTick++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final identifier = _email.text.trim();
    return GlassAuthScaffold(
      title: 'مرحباً بعودتك',
      subtitle: 'دخول المدرّس · إدارة المحاضرات ومتابعة الحضور',
      formKey: _formKey,
      submitLabel: 'تسجيل الدخول',
      onSubmit: _submit,
      phase: _phase,
      celebration: _celebration,
      errorMessage: _error,
      shakeTick: _shakeTick,
      welcomeTitle: identifier.isEmpty ? 'مرحباً بك' : 'مرحباً، $identifier',
      welcomeSubtitle: 'تم التحقق من حساب المدرّس بنجاح · جارٍ فتح لوحة التحكم…',
      welcomeRoleLabel: 'المدرّس',
      onFinishNow: _completeNavigation,
      formFields: [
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
        GlassPasswordMeter(controller: _password),
      ],
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GlassAuthDivider(text: 'أو المتابعة عبر'),
          const SizedBox(height: 12),
          GlassPillButton(
            label: 'إنشاء حساب مدرس',
            onPressed: _phase != GlassAuthPhase.idle
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (context) => TeacherRegisterScreen(
                        onRegister: widget.onRegister,
                        demo: widget.demo,
                      ),
                    ),
                  ),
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
      ),
    );
  }
}
