import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import '../models/attendance_entry.dart';
import '../models/user.dart';
import 'attendance_api.dart';
import 'authenticated_attendance_api.dart';
import 'attendance_store.dart';
import 'attendance_file_vault.dart';
import 'attendance_sync.dart';

final attendanceFileVault = AttendanceFileVault(getApplicationSupportDirectory);
Future<void> prepareAttendanceStorage() async {
  await attendanceFileVault.open();
}

final _stores = <String?, FileAttendanceStore>{};

FileAttendanceStore _storeFor(String? scope) => _stores.putIfAbsent(
  scope,
  () => FileAttendanceStore(attendanceFileVault, namespace: scope),
);

Future<String> studentInstallationId(String? scope) =>
    _storeFor(scope).deviceId();

AttendanceSync createStudentAttendanceSync(
  User student, {
  required AttendanceApi api,
}) {
  final connectivity = Connectivity();
  final scope = api is AuthenticatedAttendanceApi
      ? (api as AuthenticatedAttendanceApi).sessionNamespace
      : null;
  final store = _storeFor(scope);
  return AttendanceSync(
    student: student,
    api: api,
    store: store,
    hasNetwork: () async => _available(await connectivity.checkConnectivity()),
    networkChanges: connectivity.onConnectivityChanged.map(_available),
    readLocation: _readLocation,
  );
}

Future<bool> hasNetworkConnection() async {
  try {
    return _available(await Connectivity().checkConnectivity());
  } catch (_) {
    return true;
  }
}

bool _available(List<ConnectivityResult> results) =>
    results.any((result) => result != ConnectivityResult.none);

Future<AttendanceLocation?> _readLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return null;
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      ),
    );
    final location = AttendanceLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy,
      capturedAt: position.timestamp.toUtc(),
    );
    final age = DateTime.now().toUtc().difference(location.capturedAt);
    return location.isValid &&
            age >= const Duration(seconds: -5) &&
            age <= const Duration(seconds: 20)
        ? location
        : null;
  } catch (_) {
    return null;
  }
}
