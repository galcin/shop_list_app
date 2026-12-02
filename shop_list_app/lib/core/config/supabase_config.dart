/// Supabase project configuration.
///
/// The values below are the project URL and the **publishable/anon key**.
/// The anon key is designed to be embedded in client apps (it is subject to
/// Row Level Security policies on the server) and is safe to commit — never
/// put the `service_role` secret key here or anywhere in the app.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = 'https://tbwgyxwcoyxjbzfrwsbz.supabase.co';
  static const String anonKey =
      'sb_publishable_GP7Dupyx4KSCxcS4lhAs2g_C6GVhnu5';
}
