/// Payload for `PUT /api/Account/UpdateProfile`.
///
/// All four keys are mandatory **in practice**, even though swagger marks them
/// nullable: the API clears any field that is omitted or empty (verified live),
/// so unchanged values must be sent back rather than dropped.
///
/// The four keys are also the only ones accepted
/// (`additionalProperties: false`), so server-managed values such as `id`,
/// `role`, `isArchived`, `createAt` or `updateAt` are never included — there
/// is deliberately no way to express them here.
final class UpdateProfileRequestModel {
  const UpdateProfileRequestModel({
    required this.userName,
    required this.email,
    required this.phoneNumber,
    required this.address,
  });

  final String userName;
  final String email;
  final String phoneNumber;
  final String address;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'userName': userName,
        'email': email,
        'phoneNumber': phoneNumber,
        'address': address,
      };
}
