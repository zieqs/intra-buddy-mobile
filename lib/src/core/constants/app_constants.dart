class AppConstants {
  AppConstants._();

  static const String appName = 'INTRA Buddy';
  static const String supabaseUrlKey = 'SUPABASE_URL';
  static const String supabaseAnonKeyKey = 'SUPABASE_ANON_KEY';
  static const String coordinatorContactKey = 'COORDINATOR_CONTACT';
  static const int uploadMaxBytes = 5 * 1024 * 1024;
  static const String studentEmailDomain = '@s.unikl.edu.my';
  static const int studentIdLength = 11;
  static const int minPasswordLength = 8;
  static const int passwordResetCodeLength = 6;
}
