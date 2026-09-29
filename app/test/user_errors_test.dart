import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/utils/user_errors.dart';

void main() {
  test('userErrorMessage hides Dio internals for connection errors', () {
    final message = userErrorMessage(
      DioException(
        requestOptions: RequestOptions(path: '/watchers'),
        type: DioExceptionType.connectionError,
        message:
            'The XMLHttpRequest onError callback was called. CORS preflight failed.',
      ),
    );

    expect(message, contains("Couldn't connect"));
    expect(message, isNot(contains('DioException')));
    expect(message, isNot(contains('CORS')));
    expect(message, isNot(contains('backend')));
  });

  test('userErrorMessage maps timeouts to friendly copy', () {
    final message = userErrorMessage(
      DioException(
        requestOptions: RequestOptions(path: '/deals'),
        type: DioExceptionType.receiveTimeout,
      ),
    );

    expect(message, 'That took too long. Try again in a moment.');
  });
}
