create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Replace the cron-secret placeholder with the same random value stored as
-- REMINDER_CRON_SECRET in the Edge Function secrets.
do $$
declare
  v_secret_id uuid;
  v_cron_secret text := 'REPLACE_WITH_THE_SAME_RANDOM_CRON_SECRET';
begin
  if v_cron_secret like 'REPLACE_%' then
    raise exception 'Replace v_cron_secret with the matching Edge Function secret';
  end if;

  select id into v_secret_id
  from vault.decrypted_secrets
  where name = 'malaab_project_url';
  if v_secret_id is null then
    perform vault.create_secret(
      'https://hctwopcpjkkldirgvetu.supabase.co',
      'malaab_project_url'
    );
  else
    perform vault.update_secret(
      v_secret_id,
      'https://hctwopcpjkkldirgvetu.supabase.co',
      'malaab_project_url',
      'Malaab Al Dawr reminder function URL'
    );
  end if;

  select id into v_secret_id
  from vault.decrypted_secrets
  where name = 'malaab_reminder_cron_secret';
  if v_secret_id is null then
    perform vault.create_secret(
      v_cron_secret,
      'malaab_reminder_cron_secret'
    );
  else
    perform vault.update_secret(
      v_secret_id,
      v_cron_secret,
      'malaab_reminder_cron_secret',
      'Malaab Al Dawr reminder function authentication'
    );
  end if;
end $$;

select cron.unschedule(jobid)
from cron.job
where jobname = 'malaab-send-booking-reminders';

select cron.schedule(
  'malaab-send-booking-reminders',
  '* * * * *',
  $$
    select net.http_post(
      url := (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'malaab_project_url'
      ) || '/functions/v1/send-booking-reminders',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-cron-secret', (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'malaab_reminder_cron_secret'
        )
      ),
      body := '{}'::jsonb
    );
  $$
);
