import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/user_profile.dart';

enum ProfileStatus {
  /// Nothing has been requested yet.
  initial,

  /// The first load is in flight; no profile is known.
  loading,

  /// A profile is available.
  ready,

  /// The load failed. [ProfileState.failure] describes why.
  failure,
}

/// Snapshot of the authenticated user's profile.
///
/// Load failures and save failures are kept apart: a save failure must not
/// discard an already displayed profile, and a load failure must not look like
/// a rejected edit.
class ProfileState extends Equatable {
  const ProfileState({
    this.status = ProfileStatus.initial,
    this.profile,
    this.failure,
    this.isSaving = false,
    this.saveFailure,
    this.emailChangeIgnored = false,
  });

  const ProfileState.initial() : this();

  final ProfileStatus status;

  /// The profile as the backend last reported it.
  final UserProfile? profile;

  /// Set when a load failed.
  final Failure? failure;

  /// True while an update is in flight, so the form can block a second submit.
  final bool isSaving;

  /// Set when the last update was rejected.
  final Failure? saveFailure;

  /// True when the last update was accepted but the backend stored a different
  /// email address than the one submitted. The API is verified to ignore the
  /// `email` field, so this is how the UI avoids claiming a change that did
  /// not happen.
  final bool emailChangeIgnored;

  bool get isLoading => status == ProfileStatus.loading;
  bool get isReady => status == ProfileStatus.ready;
  bool get hasProfile => profile != null;
  bool get isBusy => isLoading || isSaving;
  bool get hasLoadFailure => status == ProfileStatus.failure && failure != null;
  bool get hasSaveFailure => saveFailure != null;

  /// The account email supplied by the backend, or `null` when it is unknown.
  ///
  /// This is the only source the in-app password reset may use; callers must
  /// never fall back to a cached or typed address.
  String? get email => profile?.verifiedEmail;

  ProfileState copyWith({
    ProfileStatus? status,
    UserProfile? profile,
    Failure? failure,
    bool? isSaving,
    Failure? saveFailure,
    bool? emailChangeIgnored,
    bool clearFailure = false,
    bool clearSaveFailure = false,
    bool clearEmailChangeIgnored = false,
  }) {
    return ProfileState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      failure: clearFailure ? null : failure ?? this.failure,
      isSaving: isSaving ?? this.isSaving,
      saveFailure:
          clearSaveFailure ? null : saveFailure ?? this.saveFailure,
      emailChangeIgnored: clearEmailChangeIgnored
          ? false
          : emailChangeIgnored ?? this.emailChangeIgnored,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        status,
        profile,
        failure,
        isSaving,
        saveFailure,
        emailChangeIgnored,
      ];
}
