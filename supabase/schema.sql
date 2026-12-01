create extension if not exists pgcrypto;

do $$ begin
  create type booking_status as enum ('confirmed', 'cancelled');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type booking_type as enum ('individual', 'team', 'manual', 'online');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type reminder_status as enum ('pending', 'sent', 'failed');
exception when duplicate_object then null;
end $$;

create table if not exists public.stadium_settings (
  id smallint primary key default 1
    constraint stadium_settings_singleton check (id = 1),
  hourly_price numeric(10,2) not null default 250
    constraint hourly_price_nonnegative check (hourly_price >= 0),
  opening_hour smallint not null default 8
    constraint opening_hour_range check (opening_hour between 0 and 23),
  closing_hour smallint not null default 23
    constraint closing_hour_range check (closing_hour between 0 and 23),
  is_open_24_hours boolean not null default false,
  instructions text not null default '',
  weekly_hours jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.stadium_settings
add column if not exists weekly_hours jsonb not null default '{}'::jsonb;

insert into public.stadium_settings (id)
values (1)
on conflict (id) do nothing;

create table if not exists public.contact_phones (
  id uuid primary key default gen_random_uuid(),
  phone text not null,
  label text not null default 'اتصال',
  is_active boolean not null default true,
  display_order smallint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.contact_phones (phone, label, is_active, display_order)
select seed.phone, seed.label, true, seed.display_order
from (
  values
    ('07890088524', 'الحجز', 0),
    ('07770007426', 'الشكاوى', 1)
) as seed(phone, label, display_order)
where not exists (
  select 1
  from public.contact_phones existing
  where existing.phone = seed.phone
);

create table if not exists public.teams (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text,
  notes text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists teams_name_unique_idx
on public.teams (lower(name));

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  booking_date date not null,
  booking_hour smallint not null
    constraint booking_hour_range check (booking_hour between 0 and 23),
  customer_name text not null,
  customer_phone text,
  note text,
  team_id uuid references public.teams(id) on delete set null,
  team_name text,
  booking_type booking_type not null default 'individual',
  status booking_status not null default 'confirmed',
  whatsapp_opt_in boolean not null default false,
  price numeric(10,2) not null
    constraint booking_price_nonnegative check (price >= 0),
  created_via text not null default 'online',
  created_by uuid references auth.users(id),
  cancelled_at timestamptz,
  cancellation_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.bookings
add column if not exists whatsapp_opt_in boolean not null default false;

create unique index if not exists bookings_one_confirmed_slot_idx
on public.bookings (booking_date, booking_hour)
where status = 'confirmed';

create index if not exists bookings_date_status_idx
on public.bookings (booking_date, status);

create index if not exists bookings_customer_search_idx
on public.bookings (customer_name, customer_phone);

create table if not exists public.public_slot_events (
  booking_date date not null,
  booking_hour smallint not null
    constraint public_slot_hour_range check (booking_hour between 0 and 23),
  is_booked boolean not null,
  updated_at timestamptz not null default now(),
  constraint public_slot_events_date_hour_unique_idx
    primary key (booking_date, booking_hour)
);

alter table public.public_slot_events
  add column if not exists booking_date date,
  add column if not exists booking_hour smallint,
  add column if not exists is_booked boolean not null default false,
  add column if not exists updated_at timestamptz not null default now();

create unique index if not exists public_slot_events_date_hour_unique_idx
on public.public_slot_events (booking_date, booking_hour);

alter table public.public_slot_events enable row level security;

drop policy if exists "Public can read slot status"
on public.public_slot_events;
create policy "Public can read slot status"
on public.public_slot_events for select using (true);

grant select on public.public_slot_events to anon, authenticated;

create or replace function public.sync_public_slot_events()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    if old.status = 'confirmed' then
      insert into public.public_slot_events (
        booking_date, booking_hour, is_booked, updated_at
      )
      values (old.booking_date, old.booking_hour, false, now())
      on conflict (booking_date, booking_hour)
      do update set is_booked = false, updated_at = now();
    end if;
    return old;
  end if;

  if tg_op = 'UPDATE'
     and old.status = 'confirmed'
     and (
       old.booking_date <> new.booking_date
       or old.booking_hour <> new.booking_hour
     ) then
    insert into public.public_slot_events (
      booking_date, booking_hour, is_booked, updated_at
    )
    values (old.booking_date, old.booking_hour, false, now())
    on conflict (booking_date, booking_hour)
    do update set is_booked = false, updated_at = now();
  end if;

  insert into public.public_slot_events (
    booking_date, booking_hour, is_booked, updated_at
  )
  values (
    new.booking_date,
    new.booking_hour,
    new.status = 'confirmed',
    now()
  )
  on conflict (booking_date, booking_hour)
  do update set
    is_booked = excluded.is_booked,
    updated_at = now();

  return new;
end;
$$;

drop trigger if exists bookings_sync_public_slot_events
on public.bookings;
create trigger bookings_sync_public_slot_events
after insert or update or delete on public.bookings
for each row execute function public.sync_public_slot_events();

insert into public.public_slot_events (
  booking_date, booking_hour, is_booked, updated_at
)
select booking_date, booking_hour, true, now()
from public.bookings
where status = 'confirmed'
on conflict (booking_date, booking_hour)
do update set is_booked = true, updated_at = now();

create table if not exists public.schedule_exceptions (
  id uuid primary key default gen_random_uuid(),
  exception_date date not null,
  from_hour smallint
    constraint exception_from_hour_range
    check (from_hour is null or from_hour between 0 and 23),
  to_hour smallint
    constraint exception_to_hour_range
    check (to_hour is null or to_hour between 0 and 23),
  is_closed_all_day boolean not null default false,
  reason text,
  created_at timestamptz not null default now()
);

create table if not exists public.recurring_rules (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  weekday smallint not null
    constraint recurring_weekday_range check (weekday between 0 and 6),
  booking_hour smallint not null
    constraint recurring_hour_range check (booking_hour between 0 and 23),
  start_date date not null,
  end_date date not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint recurring_rule_date_order check (end_date >= start_date)
);

alter table public.bookings
add column if not exists recurring_rule_id uuid
references public.recurring_rules(id) on delete set null;

create table if not exists public.admin_notifications (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid references public.bookings(id) on delete cascade,
  title text not null,
  message text not null,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.booking_reminders (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  reminder_kind text not null default '24h'
    constraint booking_reminder_kind_valid
    check (reminder_kind in ('24h', '1h')),
  scheduled_at timestamptz not null,
  status reminder_status not null default 'pending',
  attempt_count smallint not null default 0,
  locked_at timestamptz,
  next_attempt_at timestamptz,
  error_message text,
  created_at timestamptz not null default now()
);

alter table public.booking_reminders
  add column if not exists reminder_kind text not null default '24h',
  add column if not exists attempt_count smallint not null default 0,
  add column if not exists locked_at timestamptz,
  add column if not exists next_attempt_at timestamptz;

create table if not exists public.admin_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  is_admin boolean not null default false,
  created_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.admin_profiles
    where user_id = auth.uid()
      and is_admin = true
  );
$$;

create or replace function public.get_day_slots(p_date date)
returns table (
  booking_hour smallint,
  status text,
  customer_name text,
  booking_type booking_type
)
language sql
stable
security definer
set search_path = public
as $$
  select
    h.hour as booking_hour,
    case
      when b.id is not null then 'booked'
      when exists (
        select 1
        from public.schedule_exceptions e
        where e.exception_date = p_date
          and (
            e.is_closed_all_day
            or (
              e.from_hour is not null
              and e.to_hour is not null
              and e.from_hour <= h.hour
              and h.hour <= e.to_hour
            )
          )
      ) then 'closed'
      when coalesce(
        (
          s.weekly_hours
          -> (extract(dow from p_date)::integer)::text
          ->> 'closed'
        )::boolean,
        false
      ) then 'closed'
      when s.is_open_24_hours = false
        and (
          h.hour < coalesce(
            (
              s.weekly_hours
              -> (extract(dow from p_date)::integer)::text
              ->> 'open'
            )::smallint,
            s.opening_hour
          )
          or h.hour >= coalesce(
            (
              s.weekly_hours
              -> (extract(dow from p_date)::integer)::text
              ->> 'close'
            )::smallint,
            s.closing_hour
          )
        )
        then 'closed'
      else 'available'
    end as status,
    null::text as customer_name,
    null::booking_type as booking_type
  from generate_series(0, 23) h(hour)
  cross join public.stadium_settings s
  left join public.bookings b
    on b.booking_date = p_date
   and b.booking_hour = h.hour
   and b.status = 'confirmed'
  where s.id = 1
  order by h.hour;
$$;

drop function if exists public.create_booking(
  date, smallint, text, text, text, uuid, public.booking_type, text
);

create or replace function public.create_booking(
  p_booking_date date,
  p_booking_hour smallint,
  p_customer_name text,
  p_customer_phone text default null,
  p_note text default null,
  p_team_id uuid default null,
  p_booking_type booking_type default 'individual',
  p_created_via text default 'online',
  p_whatsapp_opt_in boolean default false
)
returns public.bookings
language plpgsql
security definer
set search_path = public
as $$
declare
  v_settings public.stadium_settings%rowtype;
  v_day_settings jsonb;
  v_opening_hour smallint;
  v_closing_hour smallint;
  v_team public.teams%rowtype;
  v_booking public.bookings%rowtype;
begin
  if btrim(coalesce(p_customer_name, '')) = '' then
    raise exception 'customer_name_required';
  end if;
  if p_whatsapp_opt_in
     and nullif(btrim(coalesce(p_customer_phone, '')), '') is null then
    raise exception 'whatsapp_phone_required';
  end if;

  if not public.is_admin()
     and (
       p_booking_type not in ('individual', 'online')
       or p_created_via <> 'online'
       or p_team_id is not null
     ) then
    raise exception 'not_authorized';
  end if;

  if p_booking_date < (now() at time zone 'Asia/Baghdad')::date
     or (
       not public.is_admin()
       and p_booking_date > (now() at time zone 'Asia/Baghdad')::date + 7
     ) then
    raise exception 'booking_out_of_allowed_range';
  end if;

  select * into v_settings
  from public.stadium_settings
  where id = 1;

  v_day_settings :=
    v_settings.weekly_hours
    -> (extract(dow from p_booking_date)::integer)::text;
  if coalesce((v_day_settings ->> 'closed')::boolean, false) then
    raise exception 'day_closed';
  end if;

  v_opening_hour := coalesce(
    (v_day_settings ->> 'open')::smallint,
    v_settings.opening_hour
  );
  v_closing_hour := coalesce(
    (v_day_settings ->> 'close')::smallint,
    v_settings.closing_hour
  );

  if not v_settings.is_open_24_hours
     and v_opening_hour >= v_closing_hour then
    raise exception 'working_hours_not_configured';
  end if;

  if not v_settings.is_open_24_hours
     and (p_booking_hour < v_opening_hour
       or p_booking_hour >= v_closing_hour) then
    raise exception 'booking_outside_working_hours';
  end if;

  if exists (
    select 1
    from public.schedule_exceptions
    where exception_date = p_booking_date
      and (
        is_closed_all_day
        or (
          from_hour is not null
          and to_hour is not null
          and from_hour <= p_booking_hour
          and p_booking_hour <= to_hour
        )
      )
  ) then
    raise exception 'slot_closed';
  end if;

  if p_team_id is not null then
    select * into v_team
    from public.teams
    where id = p_team_id
      and is_active = true;
  end if;

  insert into public.bookings (
    booking_date,
    booking_hour,
    customer_name,
    customer_phone,
    note,
    team_id,
    team_name,
    booking_type,
    status,
    whatsapp_opt_in,
    price,
    created_via,
    created_by
  )
  values (
    p_booking_date,
    p_booking_hour,
    btrim(p_customer_name),
    nullif(btrim(coalesce(p_customer_phone, '')), ''),
    nullif(btrim(coalesce(p_note, '')), ''),
    p_team_id,
    v_team.name,
    p_booking_type,
    'confirmed',
    p_whatsapp_opt_in,
    v_settings.hourly_price,
    p_created_via,
    auth.uid()
  )
  returning * into v_booking;

  insert into public.admin_notifications (
    booking_id, title, message
  )
  values (
    v_booking.id,
    'حجز جديد',
    format(
      'حجز جديد باسم %s بتاريخ %s الساعة %s:00',
      v_booking.customer_name,
      to_char(v_booking.booking_date, 'DD/MM/YYYY'),
      lpad(v_booking.booking_hour::text, 2, '0')
    )
  );

  if v_booking.whatsapp_opt_in then
    insert into public.booking_reminders (
      booking_id, reminder_kind, scheduled_at
    )
    values
      (
        v_booking.id,
        '24h',
        make_timestamptz(
          extract(year from v_booking.booking_date)::integer,
          extract(month from v_booking.booking_date)::integer,
          extract(day from v_booking.booking_date)::integer,
          v_booking.booking_hour,
          0,
          0,
          'Asia/Baghdad'
        ) - interval '24 hours'
      ),
      (
        v_booking.id,
        '1h',
        make_timestamptz(
          extract(year from v_booking.booking_date)::integer,
          extract(month from v_booking.booking_date)::integer,
          extract(day from v_booking.booking_date)::integer,
          v_booking.booking_hour,
          0,
          0,
          'Asia/Baghdad'
        ) - interval '1 hour'
      );
  end if;

  return v_booking;
exception
  when unique_violation then
    raise exception 'slot_already_booked';
end;
$$;

create or replace function public.cancel_booking(p_booking_id uuid)
returns public.bookings
language plpgsql
security definer
set search_path = public
as $$
declare
  v_booking public.bookings%rowtype;
begin
  if not public.is_admin() then
    raise exception 'not_authorized';
  end if;

  update public.bookings
  set status = 'cancelled',
      cancelled_at = now(),
      updated_at = now()
  where id = p_booking_id
    and status = 'confirmed'
  returning * into v_booking;

  if v_booking.id is null then
    raise exception 'booking_not_found';
  end if;

  update public.booking_reminders
  set status = 'failed',
      error_message = 'booking_cancelled',
      locked_at = null,
      next_attempt_at = null
  where booking_id = v_booking.id
    and status <> 'sent';

  return v_booking;
end;
$$;

create or replace function public.generate_recurring_bookings(p_rule_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rule public.recurring_rules%rowtype;
  v_team public.teams%rowtype;
  v_booking public.bookings%rowtype;
  v_date date;
  v_count integer := 0;
begin
  if not public.is_admin() then
    raise exception 'not_authorized';
  end if;

  select * into v_rule
  from public.recurring_rules
  where id = p_rule_id
    and is_active = true;

  if v_rule.id is null then
    raise exception 'recurring_rule_not_found';
  end if;

  select * into v_team
  from public.teams
  where id = v_rule.team_id
    and is_active = true;

  if v_team.id is null then
    raise exception 'team_not_found';
  end if;

  v_date := v_rule.start_date;
  while v_date <= v_rule.end_date loop
    if extract(dow from v_date)::smallint = v_rule.weekday then
      begin
        v_booking := public.create_booking(
          v_date,
          v_rule.booking_hour,
          v_team.name,
          v_team.phone,
          'حجز دوري للفريق',
          v_team.id,
          'team',
          'recurring'
        );
        update public.bookings
        set recurring_rule_id = v_rule.id
        where id = v_booking.id;
        v_count := v_count + 1;
      exception
        when raise_exception then
          if sqlerrm not in ('slot_already_booked', 'slot_closed') then
            raise;
          end if;
      end;
    end if;
    v_date := v_date + 1;
  end loop;

  return v_count;
end;
$$;

create or replace function public.cancel_recurring_rule(p_rule_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cancelled integer;
begin
  if not public.is_admin() then
    raise exception 'not_authorized';
  end if;

  update public.recurring_rules
  set is_active = false
  where id = p_rule_id;

  update public.bookings
  set status = 'cancelled',
      cancelled_at = now(),
      cancellation_reason = 'إلغاء الحجز الدوري للفريق',
      updated_at = now()
  where recurring_rule_id = p_rule_id
    and status = 'confirmed'
    and booking_date >= (now() at time zone 'Asia/Baghdad')::date;

  get diagnostics v_cancelled = row_count;

  update public.booking_reminders
  set status = 'failed',
      error_message = 'booking_cancelled',
      locked_at = null,
      next_attempt_at = null
  where booking_id in (
    select id
    from public.bookings
    where recurring_rule_id = p_rule_id
      and status = 'cancelled'
  )
    and status <> 'sent';

  return v_cancelled;
end;
$$;

create or replace function public.claim_due_booking_reminders(p_limit integer default 50)
returns table (
  reminder_id uuid,
  booking_id uuid,
  reminder_kind text,
  scheduled_at timestamptz,
  attempt_count smallint,
  customer_name text,
  customer_phone text,
  booking_date date,
  booking_hour smallint,
  price numeric
)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  with candidates as (
    select r.id
    from public.booking_reminders r
    join public.bookings b on b.id = r.booking_id
    where r.status in ('pending', 'failed')
      and r.attempt_count < 5
      and r.scheduled_at <= now()
      and (r.next_attempt_at is null or r.next_attempt_at <= now())
      and (r.locked_at is null or r.locked_at < now() - interval '5 minutes')
      and b.status = 'confirmed'
      and b.whatsapp_opt_in = true
    order by r.scheduled_at
    limit greatest(1, least(coalesce(p_limit, 50), 100))
    for update of r skip locked
  ),
  claimed as (
    update public.booking_reminders r
    set locked_at = now(),
        attempt_count = r.attempt_count + 1
    from candidates c
    where r.id = c.id
    returning
      r.id,
      r.booking_id,
      r.reminder_kind,
      r.scheduled_at,
      r.attempt_count
  )
  select
    c.id,
    c.booking_id,
    c.reminder_kind,
    c.scheduled_at,
    c.attempt_count,
    b.customer_name,
    b.customer_phone,
    b.booking_date,
    b.booking_hour,
    b.price
  from claimed c
  join public.bookings b on b.id = c.booking_id;
end;
$$;

revoke execute on function public.cancel_booking(uuid)
from public, anon, authenticated;

grant execute on function public.cancel_booking(uuid)
to authenticated;

alter table public.stadium_settings enable row level security;
alter table public.contact_phones enable row level security;
alter table public.teams enable row level security;
alter table public.bookings enable row level security;
alter table public.schedule_exceptions enable row level security;
alter table public.recurring_rules enable row level security;
alter table public.admin_notifications enable row level security;
alter table public.booking_reminders enable row level security;
alter table public.admin_profiles enable row level security;

drop policy if exists "Public can read settings" on public.stadium_settings;
create policy "Public can read settings"
on public.stadium_settings for select using (true);

drop policy if exists "Public can read active phones" on public.contact_phones;
create policy "Public can read active phones"
on public.contact_phones for select using (is_active = true);

drop policy if exists "Public can read active teams" on public.teams;
create policy "Public can read active teams"
on public.teams for select using (is_active = true);

drop policy if exists "Public can read schedule exceptions" on public.schedule_exceptions;
create policy "Public can read schedule exceptions"
on public.schedule_exceptions for select using (true);

drop policy if exists "Admin can manage settings" on public.stadium_settings;
create policy "Admin can manage settings"
on public.stadium_settings for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage phones" on public.contact_phones;
create policy "Admin can manage phones"
on public.contact_phones for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage teams" on public.teams;
create policy "Admin can manage teams"
on public.teams for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage bookings" on public.bookings;
create policy "Admin can manage bookings"
on public.bookings for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage exceptions" on public.schedule_exceptions;
create policy "Admin can manage exceptions"
on public.schedule_exceptions for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage recurring rules" on public.recurring_rules;
create policy "Admin can manage recurring rules"
on public.recurring_rules for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage notifications" on public.admin_notifications;
create policy "Admin can manage notifications"
on public.admin_notifications for all
using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Admin can manage reminders" on public.booking_reminders;
create policy "Admin can manage reminders"
on public.booking_reminders for all
using (public.is_admin()) with check (public.is_admin());

do $$
declare
  v_table text;
begin
  foreach v_table in array array[
    'stadium_settings',
    'contact_phones',
    'bookings',
    'schedule_exceptions',
    'admin_notifications',
    'teams',
    'recurring_rules',
    'public_slot_events'
  ] loop
    begin
      execute format(
        'alter publication supabase_realtime add table public.%I',
        v_table
      );
    exception when duplicate_object then
      null;
    end;
  end loop;
end $$;

grant select on public.stadium_settings,
  public.contact_phones,
  public.teams,
  public.schedule_exceptions
to anon, authenticated;

grant select, insert, update, delete on
  public.stadium_settings,
  public.contact_phones,
  public.teams,
  public.bookings,
  public.schedule_exceptions,
  public.recurring_rules,
  public.admin_notifications,
  public.booking_reminders
to authenticated;

grant execute on function public.is_admin()
to anon, authenticated;

grant execute on function public.get_day_slots(date)
to anon, authenticated;

grant execute on function public.create_booking(
  date, smallint, text, text, text, uuid, public.booking_type, text, boolean
)
to anon, authenticated;

revoke execute on function public.generate_recurring_bookings(uuid)
from public, anon;

grant execute on function public.generate_recurring_bookings(uuid)
to authenticated;

revoke execute on function public.cancel_recurring_rule(uuid)
from public, anon;

grant execute on function public.cancel_recurring_rule(uuid)
to authenticated;

revoke execute on function public.claim_due_booking_reminders(integer)
from public, anon, authenticated;

grant execute on function public.claim_due_booking_reminders(integer)
to service_role;
