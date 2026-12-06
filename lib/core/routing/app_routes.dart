abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String verification = '/verification';
  static const String home = '/home';
  static const String myOrders = '/orders';
  static const String orderDetails = '/order-details';
  static const String storeDiscovery = '/stores';
  static const String storeDetails = '/store-details';
  static const String addressSetup = '/address-setup';
  static const String mapPicker = '/map-picker';
  static const String addressDetails = '/address-details';

  /// Edits an existing address (`PUT /api/Address/Update/{id}`); the argument is
  /// the stored `Address` and the route result is the updated one.

  /// Edits the signed-in user's profile (`PUT /api/Account/UpdateProfile`).
  /// Takes no argument — the profile is loaded for the stored token — and pops
  /// the record the server actually stored.
  static const String editProfile = '/profile/edit';

  /// In-app password reset, entered from the authenticated Profile tab.
  ///
  /// Takes no argument on purpose: the email is read from
  /// `GET /api/Account/GetProfile` inside the page, so no caller can inject an
  /// address. The unauthenticated equivalent is [forgotPassword], where the
  /// user types the address themselves.
  static const String changePassword = '/profile/change-password';
}
