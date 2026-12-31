// Public client configuration. Provider secrets belong only in Edge Functions.
const endpoint = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://aqylkezhehqsfmhimegg.supabase.co',
);
const key = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'sb_publishable_jUlD_iTi8SrIv0G8XtXwqA_baNz-ri5',
);
