-- Schedulr one-time Windows device pairing codes.
-- Run after migrations 001-005. The Windows agent never receives a user password.
begin;

create table schedulr_monitor_private.device_pairing_codes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  code_hash bytea not null unique check (octet_length(code_hash) = 32),
  device_name text not null check (char_length(device_name) between 1 and 80),
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  check (expires_at > created_at)
);

alter table schedulr_monitor_private.device_pairing_codes enable row level security;
revoke all on schedulr_monitor_private.device_pairing_codes from public, anon, authenticated;
create index device_pairing_codes_user_created_idx
  on schedulr_monitor_private.device_pairing_codes(user_id, created_at desc);

-- The signed-in app creates a 16-hex-character code (64 bits of entropy).
-- Only the SHA-256 digest is stored. A new code invalidates older unused codes.
-- Issuance is limited to one code per account every 30 seconds; codes expire in 5 minutes.
create function public.create_monitoring_pairing_code(p_device_name text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  clean_name text := trim(coalesce(p_device_name, ''));
  pairing_code text;
  pairing_hash bytea;
  issued_at timestamptz := clock_timestamp();
  attempt integer;
begin
  if uid is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;

  if char_length(clean_name) not between 1 and 80 or clean_name ~ '[[:cntrl:]]' then
    raise exception 'Enter a device name of 1 to 80 characters' using errcode = '22023';
  end if;

  if exists (
    select 1 from schedulr_monitor_private.device_pairing_codes c
    where c.user_id = uid and c.created_at > issued_at - interval '30 seconds'
  ) then
    raise exception 'Please wait 30 seconds before generating another pairing code' using errcode = 'P0001';
  end if;

  -- Remove stale rows and invalidate any previous unused code for this account.
  delete from schedulr_monitor_private.device_pairing_codes
    where expires_at < issued_at - interval '1 day'
       or (consumed_at is not null and consumed_at < issued_at - interval '1 day');
  delete from schedulr_monitor_private.device_pairing_codes
    where user_id = uid and consumed_at is null;

  pairing_code := null;
  pairing_hash := null;
  for attempt in 1..5 loop
    pairing_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 16));
    pairing_hash := sha256(convert_to(pairing_code, 'UTF8'));
    exit when not exists (
      select 1 from schedulr_monitor_private.device_pairing_codes c
      where c.code_hash = pairing_hash
    );
  end loop;

  if pairing_code is null or pairing_hash is null or exists (
    select 1 from schedulr_monitor_private.device_pairing_codes c
    where c.code_hash = pairing_hash
  ) then
    raise exception 'Could not generate a unique pairing code. Try again.' using errcode = 'P0001';
  end if;

  insert into schedulr_monitor_private.device_pairing_codes
    (user_id, code_hash, device_name, created_at, expires_at)
  values
    (uid, pairing_hash, clean_name, issued_at, issued_at + interval '5 minutes');

  return jsonb_build_object(
    'pairing_code', pairing_code,
    'device_name', clean_name,
    'expires_at', issued_at + interval '5 minutes'
  );
end;
$$;

-- Called by the Windows agent using only the publishable API key and the code.
-- The code is single-use. Redeeming it rotates the device token and replaces
-- any previously paired Windows computer for this account.
create function public.exchange_monitoring_pairing_code(p_pairing_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  normalized_code text := upper(replace(replace(trim(coalesce(p_pairing_code, '')), '-', ''), ' ', ''));
  code_digest bytea;
  pairing_row schedulr_monitor_private.device_pairing_codes%rowtype;
  did uuid;
  token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if normalized_code !~ '^[0-9A-F]{16}$' then
    raise exception 'Invalid or expired pairing code' using errcode = '42501';
  end if;

  code_digest := sha256(convert_to(normalized_code, 'UTF8'));
  select * into pairing_row
    from schedulr_monitor_private.device_pairing_codes c
    where c.code_hash = code_digest
      and c.consumed_at is null
      and c.expires_at > clock_timestamp()
    for update;

  if not found then
    raise exception 'Invalid or expired pairing code' using errcode = '42501';
  end if;

  update schedulr_monitor_private.device_pairing_codes
    set consumed_at = clock_timestamp()
    where id = pairing_row.id and consumed_at is null;

  if not found then
    raise exception 'Invalid or expired pairing code' using errcode = '42501';
  end if;

  insert into public.monitoring_devices (user_id, device_name)
    values (pairing_row.user_id, pairing_row.device_name)
    on conflict (user_id) do update set
      device_name = excluded.device_name,
      connected = true,
      paired_at = clock_timestamp(),
      last_seen_at = null,
      snapshot = null
    returning id into did;

  insert into schedulr_monitor_private.device_credentials (device_id, token_hash)
    values (did, sha256(convert_to(token, 'UTF8')))
    on conflict (device_id) do update set token_hash = excluded.token_hash;

  -- Other outstanding codes for this account must no longer be usable.
  delete from schedulr_monitor_private.device_pairing_codes
    where user_id = pairing_row.user_id and id <> pairing_row.id and consumed_at is null;

  return jsonb_build_object(
    'device_id', did,
    'device_token', token,
    'device_name', pairing_row.device_name
  );
end;
$$;

-- Disconnect also invalidates any outstanding pairing code.
create or replace function public.disconnect_monitoring_device()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  did uuid;
begin
  if uid is null then
    raise exception 'Sign in required' using errcode = '42501';
  end if;

  update public.monitoring_devices
    set connected = false, snapshot = null, last_seen_at = null
    where user_id = uid
    returning id into did;

  if did is not null then
    delete from schedulr_monitor_private.device_credentials where device_id = did;
  end if;

  delete from schedulr_monitor_private.device_pairing_codes
    where user_id = uid and consumed_at is null;
end;
$$;

revoke all on function public.create_monitoring_pairing_code(text) from public, anon, authenticated;
revoke all on function public.exchange_monitoring_pairing_code(text) from public, anon, authenticated;
revoke all on function public.disconnect_monitoring_device() from public, anon, authenticated;
grant execute on function public.create_monitoring_pairing_code(text) to authenticated;
grant execute on function public.exchange_monitoring_pairing_code(text) to anon;
grant execute on function public.disconnect_monitoring_device() to authenticated;

commit;
