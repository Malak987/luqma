import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/core/network/api_constants.dart';
import 'package:luqma_app/core/network/dio_client.dart';
import 'package:luqma_app/core/storage/secure_storage_service.dart';
import 'package:luqma_app/features/account/data/datasources/profile_remote_data_source.dart';
import 'package:luqma_app/features/account/data/models/update_profile_request_model.dart';

Map<String, dynamic> _profileJson() => <String, dynamic>{
      'id': '794d908f-8939-4c37-a568-4377294cf60b',
      'name': 'luqma_probe_120986',
      'email': 'someone@example.test',
      'phoneNumber': '+20349378080',
      'address': '1 Probe Street',
      'role': 'User',
      'emailConfirmed': true,
      'phoneNumberConfirmed': false,
      'isArchived': false,
      'createAt': '2026-11-28T15:56:05.416757Z',
      'updateAt': '0001-01-01T00:00:00',
    };

Map<String, dynamic> _envelope({
  Object? data,
  bool isSucceeded = true,
  String message = 'تم جلب الملف الشخصي بنجاح',
}) =>
    <String, dynamic>{
      'message': message,
      'data': data ?? _profileJson(),
      'isSucceeded': isSucceeded,
      'timestamp': '2026-11-28T15:57:29.2481322Z',
    };

class _Harness {
  _Harness({
    Object? responseData,
    int statusCode = 200,
    DioExceptionType? failureType,
    Object? responseBody,
  })  : _responseData = responseData,
        _statusCode = statusCode,
        _failureType = failureType,
        _responseBody = responseBody,
        storage = _FakeSecureStorageService(token: 'profile-test-token') {
    dio = Dio(BaseOptions(baseUrl: ApiConstants.baseUrl));
    client = DioClient(storage, dio: dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          request = options;
          final failure = _failureType;
          if (failure != null) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: failure,
                response: _statusCode == 200
                    ? null
                    : Response<dynamic>(
                        requestOptions: options,
                        statusCode: _statusCode,
                        data: _responseBody,
                      ),
              ),
            );
            return;
          }
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: _statusCode,
              data: _responseData,
            ),
          );
        },
      ),
    );
    dataSource = ProfileRemoteDataSourceImpl(client);
  }

  final Object? _responseData;
  final int _statusCode;
  final DioExceptionType? _failureType;
  final Object? _responseBody;

  late final Dio dio;
  late final DioClient client;
  late final ProfileRemoteDataSource dataSource;
  final _FakeSecureStorageService storage;
  RequestOptions? request;
}

void main() {
  group('ProfileRemoteDataSourceImpl.getProfile', () {
    test('sends an authenticated GET to GetProfile', () async {
      final harness = _Harness(responseData: _envelope());

      final profile = await harness.dataSource.getProfile();

      expect(profile.email, 'someone@example.test');
      expect(harness.request?.method, 'GET');
      expect(harness.request?.path, ApiConstants.getProfile);
      expect(
        harness.request?.extra[DioClient.requiresAuthenticationExtraKey],
        isTrue,
      );
      expect(harness.request?.headers['Authorization'],
          'Bearer profile-test-token');
      expect(harness.storage.tokenReadCount, 1);
    });

    test('treats isSucceeded false as a validation failure', () async {
      final harness = _Harness(
        responseData: _envelope(
          data: null,
          isSucceeded: false,
          message: 'الجلسة منتهية',
        ),
      );

      await expectLater(
        harness.dataSource.getProfile(),
        throwsA(
          isA<RemoteException>()
              .having((error) => error.code, 'code', FailureCode.validation)
              .having((error) => error.message, 'message', 'الجلسة منتهية'),
        ),
      );
    });

    test('treats a non-object data payload as a parsing failure', () async {
      await expectLater(
        _Harness(responseData: _envelope(data: 'nope')).dataSource.getProfile(),
        throwsA(
          isA<RemoteException>()
              .having((error) => error.code, 'code', FailureCode.unknown),
        ),
      );
    });

    test('surfaces the backend message from a rejected response', () async {
      final harness = _Harness(
        failureType: DioExceptionType.badResponse,
        statusCode: 400,
        responseBody: <String, dynamic>{
          'message': 'المستخدم غير موجود',
          'data': null,
          'isSucceeded': false,
        },
      );

      await expectLater(
        harness.dataSource.getProfile(),
        throwsA(
          isA<RemoteException>()
              .having((error) => error.code, 'code', FailureCode.validation)
              .having((error) => error.message, 'message', 'المستخدم غير موجود'),
        ),
      );
    });

    test('maps 401 to invalid credentials and a socket error to network',
        () async {
      await expectLater(
        _Harness(
          failureType: DioExceptionType.badResponse,
          statusCode: 401,
        ).dataSource.getProfile(),
        throwsA(isA<RemoteException>().having(
            (error) => error.code, 'code', FailureCode.invalidCredentials)),
      );

      await expectLater(
        _Harness(failureType: DioExceptionType.connectionError)
            .dataSource
            .getProfile(),
        throwsA(isA<RemoteException>()
            .having((error) => error.code, 'code', FailureCode.network)),
      );
    });
  });

  group('ProfileRemoteDataSourceImpl.updateProfile', () {
    test('sends an authenticated PUT with all four fields', () async {
      final harness = _Harness(responseData: _envelope(data: ''));

      await harness.dataSource.updateProfile(
        const UpdateProfileRequestModel(
          userName: 'name',
          email: 'someone@example.test',
          phoneNumber: '+20349378080',
          address: '1 Probe Street',
        ),
      );

      expect(harness.request?.method, 'PUT');
      expect(harness.request?.path, ApiConstants.updateProfile);
      expect(
        harness.request?.extra[DioClient.requiresAuthenticationExtraKey],
        isTrue,
      );
      expect(
        harness.request?.data,
        <String, dynamic>{
          'userName': 'name',
          'email': 'someone@example.test',
          'phoneNumber': '+20349378080',
          'address': '1 Probe Street',
        },
      );
    });

    test('accepts the success envelope whose data is an empty string',
        () async {
      final harness = _Harness(
        responseData: _envelope(data: '', message: 'تم تحديث الملف الشخصي بنجاح'),
      );

      await expectLater(
        harness.dataSource.updateProfile(
          const UpdateProfileRequestModel(
            userName: 'name',
            email: 'someone@example.test',
            phoneNumber: '',
            address: '',
          ),
        ),
        completes,
      );
    });

    test('treats isSucceeded false as a validation failure', () async {
      final harness = _Harness(
        responseData: _envelope(
          data: null,
          isSucceeded: false,
          message: 'تعذر تحديث الملف الشخصي',
        ),
      );

      await expectLater(
        harness.dataSource.updateProfile(
          const UpdateProfileRequestModel(
            userName: 'name',
            email: 'someone@example.test',
            phoneNumber: '',
            address: '',
          ),
        ),
        throwsA(
          isA<RemoteException>()
              .having((error) => error.code, 'code', FailureCode.validation)
              .having(
                (error) => error.message,
                'message',
                'تعذر تحديث الملف الشخصي',
              ),
        ),
      );
    });

    test('reads a ProblemDetails message from a rejected response', () async {
      final harness = _Harness(
        failureType: DioExceptionType.badResponse,
        statusCode: 400,
        responseBody: <String, dynamic>{
          'title': 'One or more validation errors occurred.',
          'errors': <String, dynamic>{
            '\$.userName': <String>['The UserName field is required.'],
          },
        },
      );

      await expectLater(
        harness.dataSource.updateProfile(
          const UpdateProfileRequestModel(
            userName: '',
            email: 'someone@example.test',
            phoneNumber: '',
            address: '',
          ),
        ),
        throwsA(
          isA<RemoteException>().having(
            (error) => error.message,
            'message',
            contains('The UserName field is required.'),
          ),
        ),
      );
    });
  });
}

class _FakeSecureStorageService extends SecureStorageService {
  _FakeSecureStorageService({required this.token}) : super(const FlutterSecureStorage());

  final String token;
  int tokenReadCount = 0;

  @override
  Future<String?> getToken() async {
    tokenReadCount++;
    return token;
  }
}
