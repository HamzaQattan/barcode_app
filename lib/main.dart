import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'models/user.dart';
import 'screens/account/profile_screen.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/app_chrome.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/student/student_home_screen.dart';
import 'screens/teacher/teacher_home_screen.dart';
import 'services/api_service.dart';
import 'services/attendance_api.dart';
import 'services/secure_session_store.dart';
import 'services/auth_controller.dart';
import 'services/attendance_device.dart';
import 'services/attendance_sync.dart';
import 'services/authenticated_attendance_api.dart';
import 'services/teacher_visit_push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Migrate old accounts even if their owners are currently signed out.
  unawaited(
    prepareAttendanceStorage().catchError((Object error) {
      debugPrint('Attendance storage unavailable: ${error.runtimeType}');
    }),
  );
  try {
    final api = attendanceApi;
    final visitPush = api is AuthenticatedAttendanceApi
        ? await initializeTeacherVisitPush()
        : null;
    runApp(MyApp(api: api, visitPush: visitPush));
  } on FormatException {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'عنوان الخادم غير صالح. تحقّق من إعدادات الاتصال.',
              textDirection: TextDirection.rtl,
            ),
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.api,
    this.sessionVault = const SecureSessionStore(),
    this.createAttendanceSync,
    this.readDeviceId,
    this.visitPush,
  });

  final AttendanceApi? api;
  final SessionVault sessionVault;
  final AttendanceSync Function(User)? createAttendanceSync;
  final Future<String> Function()? readDeviceId;
  final TeacherVisitPush? visitPush;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _obscureSensitiveScreens = false;
  late final AttendanceApi _api;
  late final AuthController _auth;
  var _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _theme = ThemeController();

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? attendanceApi;
    _auth = AuthController(
      _api,
      vault: widget.sessionVault,
      readDeviceId: widget.readDeviceId,
    );
    WidgetsBinding.instance.addObserver(this);
    _auth.addListener(_handleExpiredSession);
    _auth.restore();
    _theme.restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth.dispose();
    _theme.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final obscure = state != AppLifecycleState.resumed;
    if (_obscureSensitiveScreens != obscure) {
      setState(() => _obscureSensitiveScreens = obscure);
    }
  }

  void _handleExpiredSession() {
    if (!_auth.sessionExpired || !mounted) return;
    // Dispose routes containing cached personal data without a pop animation.
    setState(() => _navigator = GlobalKey<NavigatorState>());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_auth.sessionExpired) return;
      _messenger.currentState
        ?..removeCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('انتهت الجلسة. سجّل الدخول مجدداً.')),
        );
    });
  }

  void _openProfile(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ProfileScreen(auth: _auth, theme: _theme),
      ),
    );
  }

  void _openThemePicker(BuildContext context) {
    unawaited(showThemePackPicker(context, _theme));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _theme,
      builder: (context, child) => MaterialApp(
        title: 'مكافح الغائبين',
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigator,
        builder: (context, navigator) => ListenableBuilder(
          listenable: _auth,
          child: navigator,
          builder: (context, child) => Visibility(
            visible:
                !_obscureSensitiveScreens ||
                _auth.isDemo ||
                _auth.user?.role != UserRole.teacher,
            maintainState: true,
            replacement: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
            ),
            child: child!,
          ),
        ),
        scaffoldMessengerKey: _messenger,
        locale: Locale('ar'),
        supportedLocales: [Locale('ar')],
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.build(_theme.pack, Brightness.light),
        darkTheme: AppTheme.build(_theme.pack, Brightness.dark),
        themeMode: _theme.mode,
        home: ListenableBuilder(
          listenable: _auth,
          builder: (context, child) {
            if (_auth.isRestoring) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final user = _auth.user;
            if (user == null) {
              return WelcomeScreen(auth: _auth);
            }
            return switch (user.role) {
              UserRole.teacher => TeacherHomeScreen(
                key: ValueKey(user.id),
                user: user,
                visitPush: widget.visitPush,
                api: _api,
                onSignOut: _auth.signOut,
                onOpenProfile: () => _openProfile(context),
                onOpenThemePicker: () => _openThemePicker(context),
              ),
              UserRole.student => StudentHomeScreen(
                key: ValueKey(user.id),
                user: user,
                loadAttendanceSummary: () =>
                    _api.getStudentAttendanceSummary(student: user),
                onSignOut: _auth.signOut,
                onOpenProfile: () => _openProfile(context),
                onOpenThemePicker: () => _openThemePicker(context),
                createAttendanceSync:
                    widget.createAttendanceSync ??
                    (student) =>
                        createStudentAttendanceSync(student, api: _api),
              ),
            };
          },
        ),
      ),
    );
  }
}
