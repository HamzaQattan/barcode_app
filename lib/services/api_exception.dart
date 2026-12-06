
class ApiException implements Exception {
  final String message;
  final String code;

  const ApiException({
    required this.message,
    required this.code,
  });
}
