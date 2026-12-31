-- Optional activation only after testing and approval. Needs pg_cron,
-- pg_net, and a Vault secret called gymsetu_job matching JOB_SECRET.
-- An empty Vault result causes no HTTP request.
select cron.schedule('gymsetu-daily', '30 3 * * *', $job$
 select net.http_post(
 url := 'https://aqylkezhehqsfmhimegg.supabase.co/functions/v1/gymsetu',
 headers := jsonb_build_object('Authorization','Bearer '||decrypted_secret,'Content-Type','application/json'),
 body := '{}'::jsonb,timeout_milliseconds := 30000
 ) from vault.decrypted_secrets where name='gymsetu_job';
$job$);
