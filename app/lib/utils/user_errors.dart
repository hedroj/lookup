import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Maps internal failures to short, user-safe copy. Never surfaces stack traces
/// or library-specific exception text in the UI.
String userErrorMessage(
  Object? error, {
  String fallback = 'Something went wrong. Try again.',
}) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return 'That took too long. Try again in a moment.';
      case DioExceptionType.connectionError:
        return "Couldn't connect right now. Check your internet connection and try again.";
      case DioExceptionType.badResponse:
        final code = error.response?.statusCode;
        if (code != null && code >= 500) {
          return 'Something went wrong. Try again in a moment.';
        }
        return fallback;
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return fallback;
    }
  }

  return fallback;
}

void logAppError(String label, Object error, [StackTrace? stackTrace]) {
  if (!kDebugMode) return;
  debugPrint('[$label] $error');
  if (stackTrace != null) {
    debugPrintStack(stackTrace: stackTrace);
  }
}
