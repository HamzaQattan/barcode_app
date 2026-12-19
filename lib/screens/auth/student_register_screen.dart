import 'package:flutter/material.dart';

import '../../services/api_exception.dart';
import '../../services/demo_student_roster.dart';
import '../../utils/validators.dart';
import '../../widgets/glass_auth_scaffold.dart';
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

class _StudentRegisterScreenState extends State<StudentRegisterScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _universityNumber = TextEditingController();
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
    _universityNumber.dispose();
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
      await widget.onRegister(
        universityNumber: _universityNumber.text,
        password: _password.text,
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
    final uniNum = _universityNumber.text.trim();

    return GlassAuthScaffold(
      title: widget.demo ? 'إنشاء حساب طالب تجريبي' : 'إنشاء حساب طالب',
      subtitle: 'يعتمد حسابك الاسم والسنة والفئة من قائمة إدارة القسم',
      formKey: _formKey,
      submitLabel: 'إنشاء الحساب',
      onSubmit: _submit,
      phase: _phase,
      celebration: _celebration,
      errorMessage: _error,
      shakeTick: _shakeTick,
      welcomeTitle: uniNum.isEmpty ? 'مرحباً بك' : 'مرحباً، $uniNum',
      welcomeSubtitle: 'تم إنشاء حساب الطالب وربط جهازك بنجاح · جارٍ فتح التطبيق…',
      welcomeRoleLabel: 'الطالب',
      onFinishNow: _completeNavigation,
      formFields: [
        TextFormField(
          controller: _universityNumber,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'الرقم الجامعي'),
          validator: Validators.universityNumber,
        ),
        if (widget.demo)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'جرّب الرقم ${demoStudentRoster.keys.first} من القائمة التجريبية.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        const SizedBox(height: 14),
        PasswordField(
          controller: _password,
          validator: Validators.newPassword,
        ),
        GlassPasswordMeter(controller: _password),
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
