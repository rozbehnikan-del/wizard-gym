/// Shared layout and motion values used across the existing themes.
abstract final class AppSpacing {
  static const small = 8.0;
  static const medium = 16.0;
  static const large = 20.0;
}

abstract final class AppRadius {
  static const artwork = 12.0;
  static const control = 16.0;
  static const panel = 20.0;
  static const sheet = 28.0;
}

abstract final class AppLayout {
  static const desktopBreakpoint = 1000.0;
  static const sidebarWidth = 252.0;
  static const readingWidth = 760.0;
  static const flowWidth = 1600.0;
}

abstract final class AppMotion {
  static const feedback = Duration(milliseconds: 140);
  static const transition = Duration(milliseconds: 320);
}
