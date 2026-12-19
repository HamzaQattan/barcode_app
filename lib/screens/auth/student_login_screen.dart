import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../utils/validators.dart';
import '../../widgets/glass_auth_scaffold.dart';
import '../../widgets/password_field.dart';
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

class _StudentLoginScreenState extends State<StudentLoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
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
    _username.dispose();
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
      await widget.onSignIn(username: _username.text, password: _password.text);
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
    final register = widget.onRegister;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final identifier = _username.text.trim();

    return GlassAuthScaffold(
      title: 'مرحباً بعودتك',
      subtitle: 'دخول الطالب · سجّل دخولك لمسح رمز الحضور',
      formKey: _formKey,
      submitLabel: 'تسجيل الدخول',
      onSubmit: _submit,
      phase: _phase,
      celebration: _celebration,
      errorMessage: _error,
      shakeTick: _shakeTick,
      welcomeTitle: identifier.isEmpty ? 'مرحباً بك' : 'مرحباً، $identifier',
      welcomeSubtitle: 'تم التحقق من حساب الطالب بنجاح · جارٍ فتح التطبيق…',
      welcomeRoleLabel: 'الطالب',
      onFinishNow: _completeNavigation,
      formFields: [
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
        const SizedBox(height: 14),
        PasswordField(
          controller: _password,
          validator: Validators.loginPassword,
        ),
        GlassPasswordMeter(controller: _password),
      ],
      footer: register != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const GlassAuthDivider(text: 'أو المتابعة عبر'),
                const SizedBox(height: 12),
                GlassPillButton(
                  label: widget.demo
                      ? 'إنشاء حساب طالب تجريبي'
                      : 'إنشاء حساب طالب',
                  onPressed: _phase != GlassAuthPhase.idle
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (context) => StudentRegisterScreen(
                              onRegister: register,
                              demo: widget.demo,
                            ),
                          ),
                        ),
                ),
              ],
            )
          : Text(
              'استخدم الحساب الذي خصّصه لك القسم.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
    );
  }
}
