-- =============================================================================
-- GNZ MVP — Complete Supabase Schema, Triggers, Storage, RLS & Cron
-- File: supabase/migrations/001_gnz_init.sql
-- =============================================================================

-- Required extensions
create extension if not exists "pgcrypto";
create extension if not exists "pg_net";
create extension if not exists "pg_cron";

-- =============================================================================
-- 1. ENUMS
-- =============================================================================
create type public.user_tier as enum ('basic', 'premium', 'pro');
create type public.billing_provider as enum ('paystack', 'flutterwave');
create type public.sub_status as enum ('active', 'past_due', 'cancelled', 'expired');
create type public.number_country as enum ('US', 'UK', 'CA');
create type public.number_status as enum ('active', 'suspended', 'released');
create type public.chat_type as enum ('direct', 'group', 'secret', 'genesis_ai');
create type public.member_role as enum ('owner', 'admin', 'member');
create type public.sms_direction as enum ('inbound', 'outbound');
create type public.call_mode as enum ('webrtc', 'twilio_voip');
create type public.call_status as enum ('ringing', 'active', 'completed', 'missed', 'failed');

-- =============================================================================
-- 2. TABLES
-- =============================================================================

-- User profiles (mirrors auth.users)
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  phone text unique,
  username text unique check (username is null or username ~ '^[a-z0-9_]{3,24}$'),
  display_name text not null default 'GNZ User',
  avatar_url text,
  fcm_token text,
  tier public.user_tier not null default 'basic',
  is_verified boolean not null default false,
  is_admin boolean not null default false,
  hide_read_receipts boolean not null default false,
  theme_key text not null default 'default',
  profile_views_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Public identity keys for X25519 End-to-End Encryption (private keys stay in Android Keystore)
create table public.device_identity_keys (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  device_id text not null,
  algorithm text not null default 'X25519',
  public_key_b64 text not null,
  signed_prekey_b64 text,
  key_fingerprint text not null,
  created_at timestamptz not null default now(),
  rotated_at timestamptz not null default now(),
  unique (user_id, device_id)
);

-- Billing subscriptions (Paystack / Flutterwave)
create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  provider public.billing_provider not null,
  reference text not null unique,
  plan_code text not null default 'gnz_premium_monthly',
  amount_ngn integer not null check (amount_ngn >= 0),
  status public.sub_status not null default 'active',
  renews_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Twilio virtual numbers (US, UK/GB, CA)
create table public.virtual_numbers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  twilio_sid text not null unique,
  e164_number text not null unique,
  country public.number_country not null,
  status public.number_status not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Only one active virtual number per user
create unique index idx_virtual_numbers_one_active_per_user
  on public.virtual_numbers (user_id)
  where status = 'active';

-- Chats (direct, group, secret E2EE, genesis_ai)
create table public.chats (
  id uuid primary key default gen_random_uuid(),
  type public.chat_type not null default 'direct',
  title text,
  disappear_seconds integer check (disappear_seconds is null or disappear_seconds >= 5),
  max_members integer not null default 100 check (max_members between 2 and 500),
  is_e2ee boolean not null default false,
  key_epoch integer not null default 1,
  created_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint secret_chat_requires_e2ee check (type <> 'secret' or is_e2ee = true),
  constraint secret_chat_requires_disappear check (
    type <> 'secret' or (disappear_seconds is not null and disappear_seconds >= 5)
  )
);

-- Chat membership
create table public.chat_members (
  chat_id uuid not null references public.chats (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role public.member_role not null default 'member',
  wrapped_chat_key_b64 text,
  joined_at timestamptz not null default now(),
  primary key (chat_id, user_id)
);

-- Messages (plaintext body is NULL for E2EE secret chats; ciphertext holds AES-256-GCM payload)
create table public.messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.chats (id) on delete cascade,
  sender_id uuid references public.profiles (id) on delete set null,
  is_ai boolean not null default false,
  body text,
  is_encrypted boolean not null default false,
  encryption_version integer,
  ciphertext_b64 text,
  nonce_b64 text,
  mac_b64 text,
  sender_pub_key_b64 text,
  media_url text,
  media_type text,
  media_size_bytes bigint check (media_size_bytes is null or media_size_bytes <= 2147483648), -- 2GB max (Pro ready)
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  constraint encrypted_message_no_plaintext check (
    is_encrypted = false or (
      body is null
      and ciphertext_b64 is not null
      and nonce_b64 is not null
      and mac_b64 is not null
    )
  )
);

create index idx_messages_chat_created on public.messages (chat_id, created_at desc);
create index idx_messages_expires_at on public.messages (expires_at) where expires_at is not null;

-- Virtual number SMS logs
create table public.virtual_sms_logs (
  id uuid primary key default gen_random_uuid(),
  virtual_number_id uuid not null references public.virtual_numbers (id) on delete cascade,
  direction public.sms_direction not null,
  peer_number text not null,
  body text not null,
  twilio_message_sid text unique,
  created_at timestamptz not null default now()
);

create index idx_sms_logs_number_created on public.virtual_sms_logs (virtual_number_id, created_at desc);

-- VoIP & WebRTC call logs
create table public.call_logs (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid references public.chats (id) on delete set null,
  virtual_number_id uuid references public.virtual_numbers (id) on delete set null,
  caller_id uuid references public.profiles (id) on delete set null,
  callee_id uuid references public.profiles (id) on delete set null,
  peer_number text,
  mode public.call_mode not null default 'webrtc',
  direction public.sms_direction not null default 'outbound',
  status public.call_status not null default 'ringing',
  twilio_call_sid text unique,
  duration_seconds integer not null default 0,
  started_at timestamptz not null default now(),
  ended_at timestamptz
);

create index idx_call_logs_caller on public.call_logs (caller_id, started_at desc);
create index idx_call_logs_callee on public.call_logs (callee_id, started_at desc);

-- GENESIS AI daily usage ledger (enforces tier-based quotas)
create table public.genesis_usage_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  chat_id uuid references public.chats (id) on delete set null,
  prompt_tokens integer not null default 0,
  response_ms integer not null default 0,
  created_at timestamptz not null default now()
);

create index idx_genesis_usage_user_day on public.genesis_usage_logs (user_id, created_at desc);

-- =============================================================================
-- 3. HELPER FUNCTIONS
-- =============================================================================

create or replace function public.is_chat_member(_chat_id uuid, _user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.chat_members cm
    where cm.chat_id = _chat_id and cm.user_id = _user_id
  );
$$;

create or replace function public.is_admin_user(_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select is_admin from public.profiles where id = _user_id), false);
$$;

-- =============================================================================
-- 4. TRIGGERS
-- =============================================================================

-- 4a. Auto-create profile when auth.users row is inserted
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, phone, display_name)
  values (
    new.id,
    new.phone,
    coalesce(new.raw_user_meta_data ->> 'display_name', split_part(coalesce(new.email, 'GNZ User'), '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 4b. Sync tier, verified badge & virtual number suspension on subscription change
create or replace function public.handle_subscription_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.updated_at := now();

  if new.status = 'active' then
    update public.profiles
    set
      tier = case when new.amount_ngn >= 8500 then 'pro'::public.user_tier else 'premium'::public.user_tier end,
      is_verified = true,
      updated_at = now()
    where id = new.user_id;

    -- Reactivate previously suspended virtual numbers
    update public.virtual_numbers
    set status = 'active', updated_at = now()
    where user_id = new.user_id and status = 'suspended';
  else
    -- Only downgrade if user has no other active subscription
    if not exists (
      select 1 from public.subscriptions s
      where s.user_id = new.user_id and s.status = 'active' and s.id <> new.id
    ) then
      update public.profiles
      set
        tier = 'basic'::public.user_tier,
        is_verified = false,
        updated_at = now()
      where id = new.user_id;

      update public.virtual_numbers
      set status = 'suspended', updated_at = now()
      where user_id = new.user_id and status = 'active';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists on_subscription_change on public.subscriptions;
create trigger on_subscription_change
  before insert or update on public.subscriptions
  for each row execute function public.handle_subscription_change();

-- 4c. Auto-compute expires_at for messages in disappearing/secret chats
create or replace function public.handle_message_expiration()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_disappear integer;
begin
  select disappear_seconds into v_disappear
  from public.chats where id = new.chat_id;

  if v_disappear is not null and new.expires_at is null then
    new.expires_at := now() + make_interval(secs => v_disappear);
  end if;
  return new;
end;
$$;

drop trigger if exists before_message_set_expiry on public.messages;
create trigger before_message_set_expiry
  before insert on public.messages
  for each row execute function public.handle_message_expiration();

-- 4d. Invoke push-dispatch Edge Function for offline recipients
create or replace function public.handle_message_push_dispatch()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_url text := current_setting('app.settings.edge_function_base_url', true);
  v_key text := current_setting('app.settings.service_role_key', true);
begin
  if v_url is not null and v_key is not null then
    perform net.http_post(
      url := v_url || '/push-dispatch',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      body := jsonb_build_object(
        'message_id', new.id,
        'chat_id', new.chat_id,
        'sender_id', new.sender_id,
        'is_ai', new.is_ai,
        'is_encrypted', new.is_encrypted,
        'preview', case when new.is_encrypted then 'Encrypted Secret Message' else left(coalesce(new.body, 'New media attachment'), 120) end
      )
    );
  end if;
  return new;
end;
$$;

drop trigger if exists on_message_created on public.messages;
create trigger on_message_created
  after insert on public.messages
  for each row execute function public.handle_message_push_dispatch();

-- 4e. Prevent non-service-role users from mutating privileged profile columns
create or replace function public.guard_profile_privileged_fields()
returns trigger
language plpgsql
as $$
begin
  if current_setting('request.jwt.claim.role', true) = 'authenticated' then
    if new.tier is distinct from old.tier
       or new.is_verified is distinct from old.is_verified
       or new.is_admin is distinct from old.is_admin then
      raise exception 'Cannot modify privileged profile fields (tier, is_verified, is_admin)';
    end if;

    if new.username is distinct from old.username and old.tier not in ('premium', 'pro') then
      raise exception 'Exclusive @username requires Premium or Pro tier';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_guard_profile_fields on public.profiles;
create trigger trg_guard_profile_fields
  before update on public.profiles
  for each row execute function public.guard_profile_privileged_fields();

-- =============================================================================
-- 5. STORAGE BUCKET: chat-media (Private, Signed URLs only)
-- =============================================================================
insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-media', 'chat-media', false, 2147483648)
on conflict (id) do nothing;

-- Object path convention: {chat_id}/{sender_id}/{filename}
create policy "Members can read chat-media"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'chat-media'
    and public.is_chat_member((storage.foldername(name))[1]::uuid, auth.uid())
  );

create policy "Members can upload chat-media"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'chat-media'
    and public.is_chat_member((storage.foldername(name))[1]::uuid, auth.uid())
    and (storage.foldername(name))[2] = auth.uid()::text
  );

create policy "Senders can delete own chat-media"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'chat-media'
    and (storage.foldername(name))[2] = auth.uid()::text
  );

-- =============================================================================
-- 6. ROW LEVEL SECURITY (RLS)
-- =============================================================================
alter table public.profiles enable row level security;
alter table public.device_identity_keys enable row level security;
alter table public.subscriptions enable row level security;
alter table public.virtual_numbers enable row level security;
alter table public.chats enable row level security;
alter table public.chat_members enable row level security;
alter table public.messages enable row level security;
alter table public.virtual_sms_logs enable row level security;
alter table public.call_logs enable row level security;
alter table public.genesis_usage_logs enable row level security;

-- profiles
create policy "Authenticated users read profiles"
  on public.profiles for select to authenticated using (true);
create policy "Users update own profile"
  on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- device_identity_keys (public keys readable for X25519 key exchange)
create policy "Authenticated users read public identity keys"
  on public.device_identity_keys for select to authenticated using (true);
create policy "Users upsert own identity keys"
  on public.device_identity_keys for insert to authenticated
  with check (user_id = auth.uid());
create policy "Users rotate own identity keys"
  on public.device_identity_keys for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- subscriptions
create policy "Users read own subscriptions"
  on public.subscriptions for select to authenticated
  using (user_id = auth.uid() or public.is_admin_user(auth.uid()));

-- virtual_numbers
create policy "Users read own virtual numbers"
  on public.virtual_numbers for select to authenticated
  using (user_id = auth.uid() or public.is_admin_user(auth.uid()));

-- chats
create policy "Members read chats"
  on public.chats for select to authenticated
  using (public.is_chat_member(id, auth.uid()) or public.is_admin_user(auth.uid()));
create policy "Users create standard or premium secret chats"
  on public.chats for insert to authenticated
  with check (
    created_by = auth.uid()
    and (
      type <> 'secret'
      or exists (
        select 1 from public.profiles p
        where p.id = auth.uid() and p.tier in ('premium', 'pro')
      )
    )
  );
create policy "Chat owners update chat settings"
  on public.chats for update to authenticated
  using (
    exists (
      select 1 from public.chat_members cm
      where cm.chat_id = id and cm.user_id = auth.uid() and cm.role in ('owner', 'admin')
    )
  );

-- chat_members
create policy "Members read chat roster"
  on public.chat_members for select to authenticated
  using (public.is_chat_member(chat_id, auth.uid()));
create policy "Chat creators and admins manage members"
  on public.chat_members for insert to authenticated
  with check (
    exists (
      select 1 from public.chats c where c.id = chat_id and c.created_by = auth.uid()
    )
    or exists (
      select 1 from public.chat_members cm
      where cm.chat_id = chat_id and cm.user_id = auth.uid() and cm.role in ('owner', 'admin')
    )
  );

-- messages (filters expired disappearing messages)
create policy "Members read non-expired messages"
  on public.messages for select to authenticated
  using (
    public.is_chat_member(chat_id, auth.uid())
    and (expires_at is null or expires_at > now())
  );
create policy "Members send messages in own chats"
  on public.messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and is_ai = false
    and public.is_chat_member(chat_id, auth.uid())
  );

-- virtual_sms_logs
create policy "Owners read own virtual SMS logs"
  on public.virtual_sms_logs for select to authenticated
  using (
    exists (
      select 1 from public.virtual_numbers vn
      where vn.id = virtual_number_id and vn.user_id = auth.uid()
    )
    or public.is_admin_user(auth.uid())
  );

-- call_logs
create policy "Participants read own call logs"
  on public.call_logs for select to authenticated
  using (
    caller_id = auth.uid()
    or callee_id = auth.uid()
    or public.is_admin_user(auth.uid())
  );
create policy "Participants insert call logs"
  on public.call_logs for insert to authenticated
  with check (caller_id = auth.uid());
create policy "Participants update own call logs"
  on public.call_logs for update to authenticated
  using (caller_id = auth.uid() or callee_id = auth.uid());

-- genesis_usage_logs
create policy "Users or admins read GENESIS usage"
  on public.genesis_usage_logs for select to authenticated
  using (user_id = auth.uid() or public.is_admin_user(auth.uid()));

-- =============================================================================
-- 7. REALTIME & PG_CRON EXPIRATION CLEANUP
-- =============================================================================
alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.virtual_sms_logs;
alter publication supabase_realtime add table public.call_logs;

-- Schedule 1-minute purge of expired disappearing messages
select cron.schedule(
  'gnz-purge-expired-messages',
  '* * * * *',
  $$delete from public.messages where expires_at is not null and expires_at <= now();$$
);
