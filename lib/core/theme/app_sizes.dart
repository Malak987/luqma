abstract final class AppSizes {
  /// Widest the auth column grows on tablets / desktop / web.
  static const double authContentMaxWidth = 420;
  static const double formContentMaxWidth = 560;
  static const double pageContentMaxWidth = 720;
  static const double authFieldHeight = 48;
  static const double authButtonHeight = 48;
  static const double authLinkHeight = 44;
  static const double socialButtonSize = 48;

  /// Upper bound of the logo width. The logo itself scales down on narrow or
  /// short screens (see `AppLogo`).
  static const double logoMaxWidth = 300;
  static const double iconSmall = 16;
  static const double iconMedium = 20;
  static const double iconLarge = 24;
  static const double touchTarget = 48;

  /// Layout breakpoints (logical pixels).
  static const double compactWidth = 360;
  static const double mediumWidth = 600;
}
