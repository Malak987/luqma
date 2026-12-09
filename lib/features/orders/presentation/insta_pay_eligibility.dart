import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/routing/app_routes.dart';
import '../../account/domain/entities/user_profile.dart';
import '../../account/domain/usecases/get_profile_use_case.dart';

/// Lets tests supply the profile instead of the service locator.
@visibleForTesting
Future<UserProfile> Function()? profileLoaderForTest;

/// Reads the profile fresh from the backend. The phone number must be
/// confirmed before any order is placed; InstaPay also needs a confirmed
/// email. Otherwise it explains what is missing and returns false.
Future<bool> ensureOrderEligible(BuildContext context,
    {required bool instaPay}) async {
  final copy = AppLocalizations.of(context).orders;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final loader = profileLoaderForTest;
    final profile =
        loader != null ? await loader() : await sl<GetProfileUseCase>()();
    final needEmail = instaPay && !profile.emailConfirmed;
    if (!needEmail && profile.phoneNumberConfirmed) return true;
    if (!context.mounted) return false;
    final missing = [
      if (needEmail) copy.instaPayEmailNotConfirmed,
      if (!profile.phoneNumberConfirmed) copy.instaPayPhoneNotConfirmed,
    ];
    final edit = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(copy.instaPayVerifyTitle),
        content: Text('${instaPay ? copy.instaPayVerifyBody : copy.phoneVerifyBody}\n\n'
            '${missing.map((m) => '• $m').join('\n')}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(copy.instaPayVerifyClose)),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(copy.instaPayVerifyAction)),
        ],
      ),
    );
    if (edit == true) navigator.pushNamed(AppRoutes.editProfile);
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(copy.instaPayVerifyFailed)));
  }
  return false;
}
