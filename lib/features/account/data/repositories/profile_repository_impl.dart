import '../../../../../core/error/failures.dart';
import '../../domain/entities/profile_draft.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/profile_repository.dart';
import '../datasources/profile_remote_data_source.dart';
import '../mappers/profile_mapper.dart';
import '../models/update_profile_request_model.dart';

class ProfileRepositoryImpl implements ProfileRepository {
  const ProfileRepositoryImpl(this._remoteDataSource);

  final ProfileRemoteDataSource _remoteDataSource;

  @override
  Future<UserProfile> getProfile() {
    return _run(
      () async => ProfileMapper.toDomain(await _remoteDataSource.getProfile()),
      'Load profile',
    );
  }

  @override
  Future<void> updateProfile({required ProfileDraft draft}) {
    return _run(
      () => _remoteDataSource.updateProfile(
        UpdateProfileRequestModel(
          // Values are trimmed: they are free-text profile fields, and a
          // trailing space would otherwise be stored verbatim.
          userName: draft.userName.trim(),
          email: draft.email.trim(),
          phoneNumber: draft.phoneNumber.trim(),
          address: draft.address.trim(),
        ),
      ),
      'Update profile',
    );
  }

  Future<T> _run<T>(Future<T> Function() request, String operation) async {
    try {
      return await request();
    } on RemoteException catch (error) {
      throw FailureException(
        Failure(
          error.code,
          debugMessage: error.message,
        ),
      );
    } on FailureException {
      rethrow;
    } catch (_) {
      // Never interpolate the raw error: it can echo the request body.
      throw FailureException(
        Failure(
          FailureCode.unknown,
          debugMessage: '$operation could not be completed',
        ),
      );
    }
  }
}
