import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/profile_draft.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/usecases/get_profile_use_case.dart';
import '../../domain/usecases/update_profile_use_case.dart';
import 'profile_state.dart';

/// Loads and updates the signed-in user's profile.
///
/// It is the single place that knows how the backend behaves: that a save is
/// followed by a re-read (the API answers `data: ""` and ignores a changed
/// `email`), and that a load failure must never be mistaken for a rejected
/// edit.
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    required GetProfileUseCase getProfileUseCase,
    required UpdateProfileUseCase updateProfileUseCase,
  })  : _getProfileUseCase = getProfileUseCase,
        _updateProfileUseCase = updateProfileUseCase,
        super(const ProfileState.initial());

  final GetProfileUseCase _getProfileUseCase;
  final UpdateProfileUseCase _updateProfileUseCase;

  /// Reads the profile. Concurrent calls collapse into one request, and a
  /// refresh keeps the previously loaded profile on screen instead of
  /// blanking it.
  Future<void> load() async {
    // This cubit is a singleton in the composition root, but the routes that
    // provide it wrap it in a `BlocProvider` that closes it when the route is
    // popped. Guarding here means a second visit re-uses the same instance
    // instead of throwing on the first `emit`.
    if (isClosed || state.isLoading) {
      return;
    }

    emit(
      state.copyWith(
        status: ProfileStatus.loading,
        clearFailure: true,
      ),
    );

    try {
      final profile = await _getProfileUseCase();
      if (!isClosed) {
        emit(
          state.copyWith(
            status: ProfileStatus.ready,
            profile: profile,
            clearFailure: true,
          ),
        );
      }
    } on FailureException catch (error) {
      if (!isClosed) {
        emit(_loadFailureState(error.failure));
      }
    } catch (_) {
      if (!isClosed) {
        // Never surface the raw error text.
        emit(
          _loadFailureState(
            const Failure(
              FailureCode.unknown,
              debugMessage: 'Profile could not be loaded',
            ),
          ),
        );
      }
    }
  }

  /// Replaces the editable fields and then re-reads the profile.
  ///
  /// The re-read is not optional: the backend reports success without echoing
  /// the stored record and silently ignores a changed `email`, so the only
  /// honest "updated" state is the one the server returns afterwards. When the
  /// stored email differs from the submitted one, [ProfileState
  /// .emailChangeIgnored] is raised so the UI can say so instead of claiming a
  /// change that did not happen.
  Future<void> update(ProfileDraft draft) async {
    if (state.isSaving) {
      return;
    }

    emit(
      state.copyWith(
        isSaving: true,
        clearSaveFailure: true,
        clearEmailChangeIgnored: true,
      ),
    );

    try {
      await _updateProfileUseCase(draft: draft);

      final profile = await _getProfileUseCase();
      if (!isClosed) {
        final submittedEmail = draft.email.trim();
        final storedEmail = profile.verifiedEmail;
        final emailIgnored = submittedEmail.isNotEmpty &&
            storedEmail != null &&
            storedEmail != submittedEmail;

        emit(
          state.copyWith(
            status: ProfileStatus.ready,
            profile: profile,
            isSaving: false,
            clearSaveFailure: true,
            emailChangeIgnored: emailIgnored,
          ),
        );
      }
    } on FailureException catch (error) {
      if (!isClosed) {
        emit(_saveFailureState(error.failure));
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          _saveFailureState(
            const Failure(
              FailureCode.unknown,
              debugMessage: 'Profile could not be updated',
            ),
          ),
        );
      }
    }
  }

  /// Applies a profile obtained elsewhere — the edit screen pops the
  /// authoritative record back so the account tab does not re-fetch it.
  void showProfile(UserProfile profile) {
    if (isClosed) {
      return;
    }
    emit(
      state.copyWith(
        status: ProfileStatus.ready,
        profile: profile,
        clearFailure: true,
      ),
    );
  }

  void clearSaveFailure() {
    if (isClosed || !state.hasSaveFailure) {
      return;
    }
    emit(state.copyWith(clearSaveFailure: true));
  }

  /// Drops everything known about the account.
  ///
  /// Called when the session is cleared so a profile can never outlive the
  /// credentials it belongs to.
  void reset() {
    if (isClosed) {
      return;
    }
    emit(const ProfileState.initial());
  }

  ProfileState _loadFailureState(Failure failure) {
    return state.copyWith(
      status: ProfileStatus.failure,
      failure: failure,
    );
  }

  ProfileState _saveFailureState(Failure failure) {
    return state.copyWith(
      isSaving: false,
      saveFailure: failure,
    );
  }
}
