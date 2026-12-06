import 'dart:math';

import '../models/attendance_entry.dart';

class CampusBoundary {
  const CampusBoundary({
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
  });

  final double latitude;
  final double longitude;
  final double radiusMeters;

  static CampusBoundary? fromEnvironment() {
    final latitude = double.tryParse(
      const String.fromEnvironment('CAMPUS_LAT'),
    );
    final longitude = double.tryParse(
      const String.fromEnvironment('CAMPUS_LNG'),
    );
    final radius = double.tryParse(
      const String.fromEnvironment('CAMPUS_RADIUS_METERS'),
    );
    if (latitude == null ||
        latitude < -90 ||
        latitude > 90 ||
        !latitude.isFinite ||
        longitude == null ||
        longitude < -180 ||
        longitude > 180 ||
        !longitude.isFinite ||
        radius == null ||
        !radius.isFinite ||
        radius <= 0) {
      return null;
    }
    return CampusBoundary(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radius,
    );
  }

  double distanceFrom(AttendanceLocation location) {
    const radiusOfEarthMeters = 6371000.0;
    const degreesToRadians = pi / 180;
    final latitudeDifference =
        (location.latitude - latitude) * degreesToRadians;
    final longitudeDifference =
        (location.longitude - longitude) * degreesToRadians;
    final sinLatitude = sin(latitudeDifference / 2);
    final sinLongitude = sin(longitudeDifference / 2);
    final a =
        sinLatitude * sinLatitude +
        cos(latitude * degreesToRadians) *
            cos(location.latitude * degreesToRadians) *
            sinLongitude *
            sinLongitude;
    return 2 * radiusOfEarthMeters * asin(sqrt(a.clamp(0, 1)));
  }
}
