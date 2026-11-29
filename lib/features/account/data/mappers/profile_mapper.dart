import '../../domain/entities/user_profile.dart';
import '../models/profile_model.dart';

abstract final class ProfileMapper {
  static UserProfile toDomain(ProfileModel model) => model.toDomain();
}
