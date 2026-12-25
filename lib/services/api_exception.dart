/// Exception thrown when a mail request fails. [message] is shown to users.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

/// Text suitable for showing any caught error to the user.
String describeError(Object error) => error is ApiException
    ? error.message
    : 'Something went wrong. Please try again.';
