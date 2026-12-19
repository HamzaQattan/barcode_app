import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../models/attendance_entry.dart';
import '../models/attendance_record.dart';
import '../models/attendance_visit.dart';
import '../models/auth_result.dart';
import '../models/group_attendance_table.dart';
import '../models/lecture_session.dart';
import '../models/subject_attendance.dart';
import '../models/qr_data.dart';
import '../models/student_options.dart';
import '../models/user.dart';
import '../models/semester_schedule.dart';
import '../utils/validators.dart';
import 'api_exception.dart';
import 'attendance_api.dart';
import 'campus_boundary.dart';
import 'demo_student_roster.dart';

typedef _MockAccount = ({User user, Mac verifier});
typedef _AttendanceAttempt = (String, String, String, DateTime);

class MockAttendanceApi implements AttendanceApi {
  MockAttendanceApi({
    DateTime Function()? clock,
    this._campus,
    DateTime? firstSunday,
    String demoSubjectName = 'تقانات انترنت',
  }) : _clock = clock ?? DateTime.now,
       _semesterStart = firstSunday,
       _availableTeacherCodes = {
         'DEMO-COURSE-01': demoSubjectName,
         demoTeacherEnrollmentCode: demoSubjectName,
       };

  static const demoTeacherEnrollmentCode = '1215225';

  final DateTime Function() _clock;
  DateTime? _semesterStart;
  final _skipped = <String, Set<String>>{};
  final _random = Random.secure();
  // Demo accounts exist only in this process. Never retain their raw password.
  final _demoKey = SecretKeyData.random(length: 32);
  Mac _verifier(User user, String password) =>
      DartHmac.sha256().calculateMacSync(
        utf8.encode(jsonEncode([user.id, password])),
        secretKeyData: _demoKey,
        nonce: const [],
      );
  final CampusBoundary? _campus;
  final _sessions = <int, _MockLecture>{};

  final _accountsByEmail = <String, _MockAccount>{};
  final _teacherCodeVerifiers = <String, Mac>{};
  final Map<String, String> _availableTeacherCodes;
  final _studentAccounts = <String, _MockAccount>{};
  final _studentDevices = <String, String>{};

  @override
  Future<AuthResult> loginTeacher({
    required String email,
    required String password,
  }) async {
    final identity = email.trim().toLowerCase();
    final account =
        _accountsByEmail[identity] ??
        _accountsByEmail.values
            .where((entry) => entry.user.username == identity)
            .firstOrNull;

    if (account == null ||
        account.verifier != _verifier(account.user, password)) {
      throw const ApiException(
        message: 'البريد الإلكتروني أو كلمة المرور غير صحيحة',
        code: 'invalidCredentials',
      );
    }

    return _resultFor(account.user);
  }

  @override
  Future<AuthResult> registerTeacher({
    required String fullName,
    required String email,
    required String password,
    required String username,
    required String enrollmentCode,
  }) async {
    final emailKey = email.trim().toLowerCase();
    final usernameKey = username.trim().toLowerCase();
    final code = enrollmentCode.trim();

    if (_accountsByEmail.containsKey(emailKey)) {
      throw const ApiException(
        message: 'هذا البريد مسجّل مسبقاً',
        code: 'emailTaken',
      );
    }

    final subject = _availableTeacherCodes[code];
    if (subject == null) throw _invalidTeacherCode;
    if (Validators.newUsername(usernameKey) != null ||
        Validators.newPassword(password) != null) {
      throw const ApiException(
        message: 'تحقّق من اسم المستخدم وكلمة المرور.',
        code: 'invalidCredentials',
      );
    }
    _requireAvailableTeacherUsername(usernameKey);
    final user = User(
      id: 'teacher-${_randomIdentifier()}',
      email: emailKey,
      username: usernameKey,
      fullName: fullName.trim(),
      subjectName: subject,
      studyYear: '2',
    );

    _accountsByEmail[emailKey] = (
      user: user,
      verifier: _verifier(user, password),
    );
    _teacherCodeVerifiers[user.id] = _verifier(user, code);
    _availableTeacherCodes.remove(code);

    return _resultFor(user);
  }

  @override
  Future<AuthResult> loginStudent({
    required String username,
    required String password,
    required String deviceId,
  }) async {
    final login = Validators.studentLoginIdentifier(username).toLowerCase();
    final account = _studentAccounts[login];
    if (account == null ||
        account.verifier != _verifier(account.user, password)) {
      throw const ApiException(
        message: 'بيانات الدخول غير صحيحة.',
        code: 'invalidCredentials',
      );
    }
    if (_studentDevices[account.user.id] != deviceId) {
      throw const ApiException(
        message: 'الحساب مرتبط بجهاز آخر. راجع إدارة القسم لنقل الحساب.',
        code: 'studentDeviceMismatch',
      );
    }
    return _resultFor(account.user);
  }

  @override
  bool get canRegisterStudents => true;

  @override
  Future<AuthResult> registerStudent({
    required String universityNumber,
    required String password,
    required String deviceId,
  }) async {
    final passwordError = Validators.newPassword(password);
    if (passwordError != null) {
      throw ApiException(message: passwordError, code: 'invalidNewPassword');
    }
    final number = Validators.normalizeUniversityNumber(universityNumber);
    final official = demoStudentRoster[number];
    if (official == null ||
        _studentAccounts.containsKey(number) ||
        deviceId.trim().isEmpty) {
      throw const ApiException(
        message: 'تعذّر إنشاء الحساب بهذا الرقم في القائمة التجريبية.',
        code: 'studentRegistrationRejected',
      );
    }

    final user = User(
      id: 'student-${_randomIdentifier()}',
      role: UserRole.student,
      fullName: official.fullName,
      universityNumber: number,
      studyYear: official.studyYear,
      groupNumber: official.groupNumber,
      studentStatus: official.studentStatus,
    );
    _studentAccounts[number] = (
      user: user,
      verifier: _verifier(user, password),
    );
    _studentDevices[user.id] = deviceId;
    return _resultFor(user);
  }

  @override
  Future<User> updateProfile({
    required User user,
    required String fullName,
  }) async {
    if (user.role == UserRole.student) {
      throw const ApiException(
        message: 'يحدّث القسم أسماء الطلاب في القائمة الرسمية.',
        code: 'officialNameReadOnly',
      );
    }
    final error = Validators.fullName(fullName);
    if (error != null) {
      throw ApiException(message: error, code: 'invalidProfileData');
    }

    final (accounts, key, account) = _findAccount(user);
    final updated = account.user.withFullName(fullName.trim());
    accounts[key] = (user: updated, verifier: account.verifier);
    return updated;
  }

  @override
  Future<void> changePassword({
    required User user,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (user.role == UserRole.teacher) throw _invalidTeacherCode;
    final (accounts, key, account) = _findAccount(user);
    if (account.verifier != _verifier(account.user, currentPassword)) {
      throw const ApiException(
        message: 'كلمة المرور الحالية غير صحيحة.',
        code: 'incorrectCurrentPassword',
      );
    }
    final error = Validators.newPassword(newPassword);
    if (error != null) {
      throw ApiException(message: error, code: 'invalidNewPassword');
    }
    if (newPassword == currentPassword) {
      throw const ApiException(
        message: 'اختر كلمة مرور مختلفة عن الحالية.',
        code: 'unchangedPassword',
      );
    }
    accounts[key] = (
      user: account.user,
      verifier: _verifier(account.user, newPassword),
    );
  }

  static const _invalidTeacherCode = ApiException(
    message: 'رمز المدرّس غير صالح لهذه العملية.',
    code: 'invalidEnrollmentCode',
  );

  void _requireAvailableTeacherUsername(String username, {String? ownId}) {
    if (_accountsByEmail.values.any(
      (account) =>
          account.user.username == username && account.user.id != ownId,
    )) {
      throw const ApiException(
        message: 'اسم المستخدم مستخدم مسبقاً.',
        code: 'usernameTaken',
      );
    }
  }

  @override
  Future<User> updateTeacherCredentials({
    required User teacher,
    required String currentPassword,
    required String enrollmentCode,
    String? newUsername,
    String? newPassword,
  }) async {
    _requireTeacher(teacher);
    final (accounts, key, account) = _findAccount(teacher);
    if (_teacherCodeVerifiers[teacher.id] !=
        _verifier(account.user, enrollmentCode.trim())) {
      throw _invalidTeacherCode;
    }
    if (account.verifier != _verifier(account.user, currentPassword)) {
      throw const ApiException(
        message: 'كلمة المرور الحالية غير صحيحة.',
        code: 'incorrectCurrentPassword',
      );
    }
    var updated = account.user;
    if (newUsername != null) {
      final username = newUsername.trim().toLowerCase();
      final message = Validators.newUsername(username);
      if (message != null) {
        throw ApiException(message: message, code: 'invalidUsername');
      }
      _requireAvailableTeacherUsername(username, ownId: updated.id);
      updated = updated.withUsername(username);
    }
    if (newPassword != null) {
      final message = Validators.newPassword(newPassword);
      if (message != null) {
        throw ApiException(message: message, code: 'invalidNewPassword');
      }
      if (newPassword == currentPassword) {
        throw const ApiException(
          message: 'اختر كلمة مرور مختلفة عن الحالية.',
          code: 'unchangedPassword',
        );
      }
    }
    accounts[key] = (
      user: updated,
      verifier: newPassword == null
          ? account.verifier
          : _verifier(updated, newPassword),
    );
    return updated;
  }

  (Map<String, _MockAccount>, String, _MockAccount) _findAccount(User user) {
    final isTeacher = user.role == UserRole.teacher;
    final accounts = isTeacher ? _accountsByEmail : _studentAccounts;
    final key = isTeacher ? user.email : user.universityNumber ?? user.username;
    final account = accounts[key];
    if (key == null || account == null || account.user.id != user.id) {
      throw const ApiException(
        message: 'الحساب التجريبي غير متاح في هذه التشغيلـة. سجّل الخروج وأنشئ حساباً تجريبياً جديداً.',
        code: 'demoAccountUnavailable',
      );
    }
    return (accounts, key, account);
  }

  @override
  Future<void> syncPendingLectures({required User teacher}) async {}

  @override
  Future<SemesterSchedule> getCachedSemesterSchedule({
    required User teacher,
  }) async => _semesterSchedule(teacher);

  @override
  Future<SemesterSchedule> getSemesterSchedule({required User teacher}) async =>
      _semesterSchedule(teacher);

  SemesterSchedule _semesterSchedule(User teacher) {
    _requireTeacher(teacher);
    const offset = Duration(hours: 3);
    final now = _clock().toUtc().add(offset);
    final today = DateTime.utc(now.year, now.month, now.day);
    final start = _semesterStart ??= today.subtract(
      Duration(days: today.weekday % 7),
    );
    final year = teacher.studyYear ?? '2';
    final started = {
      for (final item in _sessions.values)
        if (item.teacherId == teacher.id)
          for (final group in item.current.groups)
            _plannedId(
              group,
              item.current.weekNumber,
              item.current.kind,
              item.current.lectureNumber,
            ),
    };
    return SemesterSchedule(
      subjectName: teacher.subjectName ?? 'تقانات انترنت',
      studyYear: year,
      firstSunday: start,
      campusUtcOffset: offset,
      lectures: [
        for (var week = 1; week <= 14; week++)
          for (final group
              in StudentOptions.groupsByYear[year] ?? const <String>[])
            for (final kind in LectureKind.values)
              for (
                var number = 1;
                number <= (kind == LectureKind.practical ? 2 : 1);
                number++
              )
                _plannedLecture(teacher, group, (
                  weekNumber: week,
                  kind: kind,
                  lectureNumber: number,
                ), started),
      ],
    );
  }

  String _plannedId(String group, int week, LectureKind kind, int number) =>
      '$group-$week-${kind.name}-$number';

  PlannedLecture _plannedLecture(
    User teacher,
    String group,
    LectureSlot slot,
    Set<String> started,
  ) {
    final id = _plannedId(
      group,
      slot.weekNumber,
      slot.kind,
      slot.lectureNumber,
    );
    return PlannedLecture(
      id: id,
      group: group,
      slot: slot,
      status: started.contains(id)
          ? PlannedLectureStatus.started
          : _skipped[teacher.id]?.contains(id) == true
          ? PlannedLectureStatus.skipped
          : PlannedLectureStatus.planned,
    );
  }

  // Serializes the lookup and mutation so duplicate taps cannot take one slot twice.
  Future<void> _scheduleChanges = Future.value();

  Future<T> _changeSchedule<T>(Future<T> Function() change) {
    final next = _scheduleChanges.then((_) => change());
    _scheduleChanges = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  PlannedLecture _findPlannedLecture(SemesterSchedule plan, String id) {
    final lecture = plan.lectures.where((item) => item.id == id).firstOrNull;
    if (lecture == null || lecture.status != PlannedLectureStatus.planned) {
      throw const ApiException(
        message: 'هذه المحاضرة لم تعد متاحة.',
        code: 'lectureUnavailable',
      );
    }
    return lecture;
  }

  @override
  Future<LectureSession> startPlannedLecture({
    required User teacher,
    required String lectureId,
  }) => _changeSchedule(() async {
    final plan = _semesterSchedule(teacher);
    final lecture = _findPlannedLecture(plan, lectureId);
    final slot = lecture.slot;
    final now = _clock();
    final currentMatch = plan
        .nextLecture(now, group: lecture.group, kind: slot.kind)
        ?.id;
    final earlyMatch = plan
        .nextPlannedLecture(now, group: lecture.group, kind: slot.kind)
        ?.id;
    if (currentMatch != lectureId && earlyMatch != lectureId) {
      throw const ApiException(
        message: 'هذه المحاضرة ليست التالية في جدول الفصل.',
        code: 'lectureUnavailable',
      );
    }
    return createSession(
      teacher: teacher,
      studyYear: plan.studyYear,
      groups: [lecture.group],
      weekNumber: slot.weekNumber,
      kind: slot.kind,
      lectureNumber: slot.lectureNumber,
    );
  });

  @override
  Future<void> skipPlannedLecture({
    required User teacher,
    required String lectureId,
  }) => _changeSchedule(() async {
    final plan = await getSemesterSchedule(teacher: teacher);
    _findPlannedLecture(plan, lectureId);
    _skipped.putIfAbsent(teacher.id, () => {}).add(lectureId);
  });

  Future<LectureSession> createSession({
    required User teacher,
    required String studyYear,
    required List<String> groups,
    required int weekNumber,
    required LectureKind kind,
    required int lectureNumber,
  }) async {
    _requireTeacher(teacher);
    final available = StudentOptions.groupsByYear[studyYear];
    if (available == null ||
        groups.isEmpty ||
        groups.any((group) => !available.contains(group)) ||
        weekNumber <= 0 ||
        lectureNumber <= 0) {
      throw const ApiException(
        message: 'تحقق من السنة والفئات ورقمي الأسبوع والمحاضرة',
        code: 'invalidSessionData',
      );
    }

    var id = _random.nextInt(1 << 31);
    while (id == 0 || _sessions.containsKey(id)) {
      id = _random.nextInt(1 << 31);
    }
    final now = _currentSecond();
    final session = LectureSession(
      id: id,
      studyYear: studyYear,
      groups: available.where(groups.contains),
      weekNumber: weekNumber,
      kind: kind,
      lectureNumber: lectureNumber,
      createdAt: now,
      qr: _newQr(id, now),
    );
    _sessions[id] = _MockLecture(
      teacher.id,
      teacher.subjectName ?? 'تقانات انترنت',
      session,
      now,
    );
    return session;
  }

  @override
  Future<LectureSession> renewSession({
    required User teacher,
    required int sessionId,
  }) async {
    final lecture = _ownedLecture(teacher, sessionId);
    if (lecture.current.isEnded) {
      throw const ApiException(
        message: 'انتهت المحاضرة.',
        code: 'sessionEnded',
      );
    }
    final now = _currentSecond();
    if (!lecture.current.qr.isExpiredAt(now)) {
      throw const ApiException(
        message: 'انتظر انتهاء الرمز الحالي.',
        code: 'qrStillActive',
      );
    }
    final updated = lecture.current.withQr(_newQr(sessionId, now));
    lecture.versions.add((session: updated, issuedAt: now));
    return updated;
  }

  @override
  Future<LectureSession> endSession({
    required User teacher,
    required LectureSession session,
  }) async {
    final lecture = _ownedLecture(teacher, session.id);
    lecture.endedAt ??= _clock().toUtc();
    return lecture.current;
  }

  @override
  Future<List<LectureSession>> getSessions({required User teacher}) async {
    _requireTeacher(teacher);
    return _sessions.values
        .where((lecture) => lecture.teacherId == teacher.id)
        .map((lecture) => lecture.current)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<LectureSession?> getActiveSession({required User teacher}) async {
    final sessions = await getSessions(teacher: teacher);
    for (final session in sessions) {
      if (!session.isEnded) return session;
    }
    return null;
  }

  @override
  Future<List<AttendanceRecord>> getAttendance({
    required User teacher,
    required int sessionId,
  }) async {
    final lecture = _ownedLecture(teacher, sessionId);
    return lecture.attendance.values.toList()..sort((a, b) {
      final aTime = a.scannedAt;
      final bTime = b.scannedAt;
      if (aTime == null) {
        return bTime == null ? a.fullName.compareTo(b.fullName) : 1;
      }
      return bTime == null ? -1 : aTime.compareTo(bTime);
    });
  }

  @override
  Future<GroupAttendanceTable> getGroupAttendance({
    required User teacher,
    required String studyYear,
    required String groupNumber,
  }) async {
    _requireTeacher(teacher);
    if (!(StudentOptions.groupsByYear[studyYear]?.contains(groupNumber) ??
        false)) {
      throw const ApiException(
        message: 'اختر سنة وفئة صالحتين.',
        code: 'invalidGroup',
      );
    }
    final students = _studentRoster(studyYear)
        .where((student) => student.groupNumber == groupNumber)
        .toList();
    final studentIds = students.map((student) => student.id).toSet();
    final slots = <LectureSlot, ({bool scheduled, Set<String> present})>{};
    if (teacher.subjectName != null) {
      final plan = await getSemesterSchedule(teacher: teacher);
      if (plan.studyYear != studyYear) {
        throw const ApiException(
          message: 'هذه السنة خارج نطاق المادة.',
          code: 'invalidGroup',
        );
      }
      for (final lecture in plan.lectures) {
        if (lecture.group == groupNumber &&
            lecture.status != PlannedLectureStatus.skipped) {
          slots[lecture.slot] = (scheduled: true, present: <String>{});
        }
      }
    }
    for (final lecture in _sessions.values) {
      final session = lecture.current;
      if (lecture.teacherId != teacher.id || session.studyYear != studyYear) {
        continue;
      }

      final scheduled = session.groups.contains(groupNumber);
      final present = lecture.attendance.keys
          .where(studentIds.contains)
          .toSet();
      if (!scheduled && present.isEmpty) continue;

      final slot = (
        weekNumber: session.weekNumber,
        kind: session.kind,
        lectureNumber: session.lectureNumber,
      );
      final previous = slots[slot];
      slots[slot] = (
        scheduled: scheduled || (previous?.scheduled ?? false),
        present: {...?previous?.present, ...present},
      );
    }

    final orderedSlots = slots.keys.toList()
      ..sort((a, b) {
        final week = a.weekNumber.compareTo(b.weekNumber);
        if (week != 0) return week;
        final kind = a.kind.index.compareTo(b.kind.index);
        return kind != 0 ? kind : a.lectureNumber.compareTo(b.lectureNumber);
      });
    return GroupAttendanceTable(
      studyYear: studyYear,
      groupNumber: groupNumber,
      students: students,
      columns: [
        for (final slot in orderedSlots)
          GroupAttendanceColumn(
            slot: slot,
            scheduledForGroup: slots[slot]!.scheduled,
            presentStudentIds: slots[slot]!.present,
          ),
      ],
    );
  }

  @override
  Future<List<AttendanceVisit>> getAttendanceVisits({
    required User teacher,
  }) async {
    _requireTeacher(teacher);
    return [
      for (final lecture in _sessions.values)
        if (lecture.teacherId == teacher.id)
          for (final student in lecture.pendingVisits.values)
            AttendanceVisit(
              sessionId: lecture.current.id,
              lectureTitle: lecture.current.title,
              student: student,
              originalGroupNumber: student.groupNumber,
              attendedGroupNumber: lecture.current.groups.length == 1
                  ? lecture.current.groups.single
                  : null,
              weekNumber: lecture.current.weekNumber,
              lectureDate: lecture.current.createdAt,
            ),
    ];
  }

  @override
  Future<void> reviewAttendanceVisit({
    required User teacher,
    required int sessionId,
    required String studentId,
    required bool accept,
  }) async {
    final lecture = _ownedLecture(teacher, sessionId);
    final visit = lecture.pendingVisits.remove(studentId);
    if (visit == null) {
      throw const ApiException(
        message: 'هذا الطلب غير متاح للمراجعة.',
        code: 'visitUnavailable',
      );
    }
    if (accept) {
      lecture.attendance[studentId] = visit;
    } else {
      lecture.rejectedVisits.add(studentId);
    }
  }

  List<AttendanceRosterStudent> _studentRoster(String studyYear) {
    return [
      for (final account in _studentAccounts.values)
        if (account.user.studyYear == studyYear &&
            account.user.groupNumber != null)
          AttendanceRosterStudent(
            id: account.user.id,
            fullName:
                account.user.fullName ??
                account.user.username ??
                account.user.id,
            groupNumber: account.user.groupNumber!,
          ),
    ]..sort((a, b) => a.fullName.compareTo(b.fullName));
  }

  _MockLecture _ownedLecture(User teacher, int sessionId) {
    _requireTeacher(teacher);
    final lecture = _sessions[sessionId];
    if (lecture == null || lecture.teacherId != teacher.id) {
      throw const ApiException(
        message: 'المحاضرة غير موجودة',
        code: 'sessionNotFound',
      );
    }
    return lecture;
  }

  void _requireTeacher(User teacher) {
    if (teacher.role == UserRole.teacher) return;
    throw const ApiException(
      message: 'يلزم حساب مدرّس لإدارة المحاضرات',
      code: 'unauthorized',
    );
  }

  DateTime _currentSecond() => DateTime.fromMillisecondsSinceEpoch(
    _clock().millisecondsSinceEpoch ~/ 1000 * 1000,
    isUtc: true,
  );

  QrData _newQr(int sessionId, DateTime now) {
    return QrData(
      sessionId: sessionId,
      token: _randomIdentifier(),
      expiresAt: now.add(const Duration(minutes: 15)),
    );
  }

  @override
  Future<void> markAttendance({
    required User student,
    required AttendanceRequest request,
  }) async {
    final scan = request.scan;
    if (student.role != UserRole.student) {
      throw const ApiException(
        message: 'يلزم حساب طالب لتسجيل الحضور',
        code: 'unauthorized',
      );
    }
    final session = _sessions[scan.sessionId];
    if (session == null) {
      throw const ApiException(
        message: 'المحاضرة غير موجودة في الخادم التجريبي',
        code: 'sessionNotFound',
      );
    }

    final attendance = session.attendance;
    if (session.rejectedVisits.contains(student.id)) {
      throw const ApiException(
        message: 'رفض المدرّس طلب الحضور مع فئة أخرى.',
        code: 'visitRejected',
      );
    }
    if (attendance.containsKey(student.id)) return;
    if (session.pendingVisits.containsKey(student.id)) throw _awaitingApproval;

    final attempt = (
      student.id,
      request.deviceId,
      scan.token,
      scan.scannedAt.toUtc(),
    );
    if (session.refusedAttempts[attempt] case final refusal?
        when request.deliveryDelayed) {
      throw refusal;
    }
    try {
      _markWithPolicy(session, student, request);
    } on ApiException catch (error) {
      if (!request.scannedOffline && error.code != 'awaitingApproval') {
        session.refusedAttempts.putIfAbsent(attempt, () => error);
      }
      rethrow;
    }
  }

  void _markWithPolicy(
    _MockLecture session,
    User student,
    AttendanceRequest request,
  ) {
    final scan = request.scan;
    final version = session.versions
        .where((version) => version.session.qr.token == scan.token)
        .firstOrNull;
    if (version == null) {
      throw const ApiException(
        message: 'رمز الحضور غير صالح',
        code: 'invalidToken',
      );
    }

    final now = _clock().toUtc();
    final time = request.scannedOffline || request.deliveryDelayed
        ? scan.scannedAt
        : now;
    final endedAt = session.endedAt;
    if (time.isBefore(version.issuedAt) ||
        (endedAt != null && !time.isBefore(endedAt)) ||
        version.session.qr.isExpiredAt(time) ||
        time.isAfter(now.add(const Duration(seconds: 5)))) {
      throw const ApiException(
        message: 'كان رمز الحضور خارج مدة الصلاحية',
        code: 'sessionExpired',
      );
    }
    if (student.studyYear != version.session.studyYear) {
      throw const ApiException(
        message: 'المحاضرة مخصصة لسنة دراسية أخرى',
        code: 'wrongYear',
      );
    }

    _validateLocation(request);
    final deviceOwner = session.deviceOwners[request.deviceId];
    if (deviceOwner != null && deviceOwner != student.id) {
      throw const ApiException(
        message: 'سجّل هذا الجهاز حضور حساب آخر لهذه المحاضرة',
        code: 'deviceAlreadyUsed',
      );
    }
    final record = AttendanceRecord(
      studentId: student.id,
      fullName: student.fullName ?? student.username ?? student.id,
      studyYear: student.studyYear,
      groupNumber: student.groupNumber,
      scannedAt: time,
    );
    session.deviceOwners[request.deviceId] = student.id;
    if (!session.current.groups.contains(student.groupNumber)) {
      session.pendingVisits[student.id] = record;
      throw _awaitingApproval;
    }
    session.attendance[student.id] = record;
  }

  @override
  Future<List<SubjectAttendance>> getStudentAttendanceSummary({
    required User student,
  }) async {
    if (student.role != UserRole.student) {
      throw const ApiException(
        message: 'يلزم حساب طالب لعرض ملخص الحضور.',
        code: 'unauthorized',
      );
    }
    final totals = <String, int>{};
    for (final lecture in _sessions.values) {
      if (lecture.attendance.containsKey(student.id)) {
        totals.update(
          lecture.subjectName,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    return [
      for (final subject in totals.keys)
        SubjectAttendance(
          subjectId: subject,
          subjectName: subject,
          confirmedCount: totals[subject]!,
        ),
    ]..sort((a, b) => a.subjectName.compareTo(b.subjectName));
  }

  static const _awaitingApproval = ApiException(
    message: 'طلب الحضور بانتظار موافقة المدرّس.',
    code: 'awaitingApproval',
  );

  void _validateLocation(AttendanceRequest request) {
    final location = request.location;
    if (location == null || !location.isValid) {
      if (request.scannedOffline) return;
      throw const ApiException(
        message: 'تعذّر تحديد موقعك. فعّل الموقع وحاول المسح مرة أخرى.',
        code: 'locationRequired',
      );
    }

    final campus = _campus;
    final distance = campus?.distanceFrom(location);
    if (campus != null &&
        distance! - location.accuracyMeters > campus.radiusMeters) {
      throw const ApiException(
        message: 'موقعك خارج نطاق الحضور',
        code: 'outsideCampus',
      );
    }
    if (!request.scannedOffline &&
        (location.accuracyMeters > 150 ||
            (campus != null && distance! > campus.radiusMeters))) {
      throw const ApiException(
        message: 'قراءة الموقع غير كافية. اقترب من المبنى وأعد المسح.',
        code: 'inaccurateLocation',
      );
    }
  }

  String _randomIdentifier() =>
      base64UrlEncode(List.generate(16, (_) => _random.nextInt(256)));

  AuthResult _resultFor(User user) {
    return AuthResult(
      token: 'demo-${user.id}',
      user: user,
    );
  }
}

class _MockLecture {
  _MockLecture(
    this.teacherId,
    this.subjectName,
    LectureSession session,
    DateTime issuedAt,
  ) : versions = [(session: session, issuedAt: issuedAt)];

  final String teacherId;
  final String subjectName;
  final List<({LectureSession session, DateTime issuedAt})> versions;
  final attendance = <String, AttendanceRecord>{};
  final deviceOwners = <String, String>{};
  final pendingVisits = <String, AttendanceRecord>{};
  final rejectedVisits = <String>{};
  final refusedAttempts = <_AttendanceAttempt, ApiException>{};
  DateTime? endedAt;

  LectureSession get current => switch (endedAt) {
    final end? => versions.last.session.withEnd(end),
    null => versions.last.session,
  };
}
