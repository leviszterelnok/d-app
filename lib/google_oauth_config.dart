class GoogleOAuthConfig {
  static const androidServerClientId = String.fromEnvironment(
    'GOOGLE_ANDROID_SERVER_CLIENT_ID',
  );
  static const linuxDesktopClientId = String.fromEnvironment(
    'GOOGLE_LINUX_DESKTOP_CLIENT_ID',
    defaultValue:
        '534920409300-fpg3vub9593drvkk06crjff2jb3l5pdn.apps.googleusercontent.com',
  );
  static const linuxDesktopClientSecret = String.fromEnvironment(
    'GOOGLE_LINUX_DESKTOP_CLIENT_SECRET',
  );
}
