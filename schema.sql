-- LOOP database. Run once in Supabase: SQL Editor > New query > paste > Run.

create table colleges (
  id serial primary key,
  name text not null unique,
  email_domain text unique,           -- null = any email may join
  created_at timestamptz not null default now()
);
insert into colleges (name) values ('My College');

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(full_name) between 2 and 80),
  college_id int not null references colleges(id),
  role text not null default 'student' check (role in ('student','admin')),
  suspended boolean not null default false,
  created_at timestamptz not null default now()
);

create table private_contacts (
  user_id uuid primary key references profiles(id) on delete cascade,
  whatsapp text check (whatsapp is null or whatsapp ~ '^[0-9]{10,15}$'),
  allow_whatsapp boolean not null default false
);

create table categories (
  id serial primary key,
  name text not null unique check (char_length(name) between 2 and 40),
  active boolean not null default true
);
insert into categories (name) values
 ('ID cards'),('Books & notebooks'),('Wallets'),('Phones'),('Earphones'),
 ('Keys'),('Bags'),('Water bottles'),('Electronics'),('Other');

create sequence item_code_seq;
create table items (
  id uuid primary key default gen_random_uuid(),
  code text not null unique default '',
  user_id uuid not null references profiles(id) on delete cascade,
  college_id int not null references colleges(id),
  item_type text not null check (item_type in ('lost','found')),
  name text not null check (char_length(trim(name)) between 2 and 80),
  category_id int not null references categories(id),
  description text not null check (char_length(description) between 5 and 1000),
  location text not null check (char_length(trim(location)) between 2 and 120),
  event_date date not null,
  image_path text,
  contact_pref text not null default 'claim_only' check (contact_pref in ('whatsapp','claim_only')),
  status text not null default 'active'
    check (status in ('active','claim_pending','claim_approved','handed_over','recovered','closed')),
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index items_no_duplicates on items
  (user_id, item_type, lower(trim(name)), lower(trim(location)), event_date) where status <> 'closed';
create index items_college_idx on items (college_id, created_at desc);

-- Private identifying details live apart from the public listing.
create table item_secrets (
  item_id uuid primary key references items(id) on delete cascade,
  details text not null check (char_length(details) <= 500)
);

create table claims (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references items(id) on delete cascade,
  claimant_id uuid not null references profiles(id) on delete cascade,
  proof text not null check (char_length(proof) between 10 and 1000),
  status text not null default 'pending' check (status in ('pending','approved','rejected','withdrawn')),
  created_at timestamptz not null default now()
);
create unique index claims_one_live on claims (item_id, claimant_id) where status in ('pending','approved');
create unique index claims_one_approved on claims (item_id) where status = 'approved';

create table activity (
  id bigserial primary key,
  item_id uuid not null references items(id) on delete cascade,
  user_id uuid references profiles(id) on delete set null,
  previous_status text,
  new_status text not null,
  note text not null,
  claim_snapshot jsonb,               -- claim states before the change, for undo
  undoable boolean not null default false,
  created_at timestamptz not null default now()
);

create table flags (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references items(id) on delete cascade,
  reporter_id uuid not null references profiles(id) on delete cascade,
  reason text not null check (char_length(reason) between 5 and 300),
  resolved boolean not null default false,
  created_at timestamptz not null default now(),
  unique (item_id, reporter_id)
);

create table contact_reveals (
  user_id uuid not null references profiles(id) on delete cascade,
  target_id uuid not null references profiles(id) on delete cascade,
  item_id uuid not null references items(id) on delete cascade,
  created_at timestamptz not null default now()
);

---------------- helpers
create function my_college() returns int language sql stable security definer set search_path = public as
$$ select college_id from profiles where id = auth.uid() and not suspended $$;

create function is_admin() returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from profiles where id = auth.uid() and role = 'admin' and not suspended) $$;

create function can_see_item(p_item uuid) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from items i where i.id = p_item and i.college_id = my_college()
     and (not i.hidden or i.user_id = auth.uid() or is_admin())) $$;

create function owns_item(p_item uuid) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from items where id = p_item and user_id = auth.uid() and college_id = my_college()) $$;

create function admin_of_item(p_item uuid) returns boolean language sql stable security definer set search_path = public as
$$ select is_admin() and exists (select 1 from items where id = p_item and college_id = my_college()) $$;

---------------- triggers
create function handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare cid int;
begin
  select id into cid from colleges where lower(email_domain) = lower(split_part(new.email,'@',2));
  if cid is null then select id into cid from colleges where email_domain is null order by id limit 1; end if;
  if cid is null then raise exception 'Please sign up with your college email address'; end if;
  insert into profiles (id, full_name, college_id) values (new.id,
    coalesce(nullif(trim(new.raw_user_meta_data->>'full_name'),''), 'Student'), cid);
  insert into private_contacts (user_id) values (new.id);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

create function prepare_item() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if my_college() is null then raise exception 'Your account cannot post right now'; end if;
    if (select count(*) from items where user_id = auth.uid() and created_at > now() - interval '24 hours') >= 10 then
      raise exception 'Daily limit of 10 reports reached'; end if;
    new.user_id := auth.uid(); new.college_id := my_college();
    new.status := 'active'; new.hidden := false; new.created_at := now();
    new.code := 'LOOP-' || lpad(nextval('item_code_seq')::text, 5, '0');
  end if;
  if new.event_date > (now() at time zone 'Asia/Kolkata')::date then
    raise exception 'The date cannot be in the future'; end if;
  if new.image_path is not null and split_part(new.image_path,'/',1) <> new.user_id::text then
    raise exception 'Invalid photo'; end if;
  return new;
end $$;
create trigger items_prepare before insert or update of event_date, image_path on items
  for each row execute function prepare_item();

create function log_new_item() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into activity (item_id, user_id, new_status, note) values (new.id, new.user_id, 'active', 'Reported');
  return new;
end $$;
create trigger items_log after insert on items for each row execute function log_new_item();

---------------- actions (the only way to change claims and statuses)
create function claim_state(p_item uuid) returns jsonb language sql security definer set search_path = public as
$$ select coalesce(jsonb_object_agg(id, status), '{}') from claims where item_id = p_item $$;

create function set_status(p_item uuid, p_new text, p_note text, p_snapshot jsonb, p_undoable boolean)
returns void language plpgsql security definer set search_path = public as $$
declare old text;
begin
  select status into old from items where id = p_item;
  update items set status = p_new where id = p_item;
  insert into activity (item_id, user_id, previous_status, new_status, note, claim_snapshot, undoable)
  values (p_item, auth.uid(), old, p_new, p_note, p_snapshot, p_undoable);
end $$;

create function submit_claim(p_item uuid, p_proof text) returns uuid
language plpgsql security definer set search_path = public as $$
declare i items; cid uuid;
begin
  select * into i from items where id = p_item for update;
  if not found or not can_see_item(p_item) or i.hidden then raise exception 'Item not found'; end if;
  if i.user_id = auth.uid() then raise exception 'You cannot claim your own report'; end if;
  if i.status not in ('active','claim_pending') then raise exception 'This item is no longer open for claims'; end if;
  if (select count(*) from claims where item_id = p_item and claimant_id = auth.uid()) >= 2 then
    raise exception 'You have used both claim attempts for this item'; end if;
  if (select count(*) from claims where claimant_id = auth.uid() and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Daily limit of 5 claims reached'; end if;
  insert into claims (item_id, claimant_id, proof) values (p_item, auth.uid(), trim(p_proof)) returning id into cid;
  perform set_status(p_item, 'claim_pending', 'Claim submitted', null, false);
  return cid;
end $$;

create function decide_claim(p_claim uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c claims; i items; snap jsonb;
begin
  select * into c from claims where id = p_claim;
  if not found then raise exception 'Claim not found'; end if;
  select * into i from items where id = c.item_id for update;
  if not (owns_item(i.id) or admin_of_item(i.id)) then raise exception 'Not allowed'; end if;
  if c.claimant_id = auth.uid() then raise exception 'You cannot decide your own claim'; end if;
  select status into c.status from claims where id = p_claim;
  if c.status <> 'pending' or i.status <> 'claim_pending' then raise exception 'This claim is no longer pending'; end if;
  snap := claim_state(i.id);
  if p_approve then
    update claims set status = 'approved' where id = p_claim;
    update claims set status = 'rejected' where item_id = i.id and status = 'pending';
    perform set_status(i.id, 'claim_approved', 'Claim approved', snap, true);
  else
    update claims set status = 'rejected' where id = p_claim;
    perform set_status(i.id, case when exists (select 1 from claims where item_id = i.id and status = 'pending')
      then 'claim_pending' else 'active' end, 'Claim rejected', snap, true);
  end if;
end $$;

create function withdraw_claim(p_claim uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c claims;
begin
  select * into c from claims where id = p_claim and claimant_id = auth.uid();
  if not found or my_college() is null then raise exception 'Claim not found'; end if;
  perform 1 from items where id = c.item_id for update;
  update claims set status = 'withdrawn' where id = p_claim and status = 'pending';
  if not found then raise exception 'Only pending claims can be withdrawn'; end if;
  perform set_status(c.item_id, case when exists (select 1 from claims where item_id = c.item_id and status = 'pending')
    then 'claim_pending' else 'active' end, 'Claim withdrawn', null, false);
end $$;

-- p_action: handover | confirm | found_it | close | reopen
create function change_status(p_item uuid, p_action text) returns void
language plpgsql security definer set search_path = public as $$
declare i items; other uuid; me uuid := auth.uid(); boss boolean; mine boolean;
  giver uuid; receiver uuid; snap jsonb; target text; label text;
begin
  select * into i from items where id = p_item for update;
  if not found or my_college() is distinct from i.college_id then raise exception 'Item not found'; end if;
  boss := is_admin(); mine := i.user_id = me;
  select claimant_id into other from claims where item_id = p_item and status = 'approved';
  if i.item_type = 'found' then giver := i.user_id; receiver := other;
  else giver := other; receiver := i.user_id; end if;
  snap := claim_state(p_item);

  if p_action = 'handover' and i.status = 'claim_approved' and (boss or me = giver) then
    target := 'handed_over'; label := 'Marked as handed over';
  elsif p_action = 'confirm' and i.status = 'handed_over' and (boss or me = receiver) then
    target := 'recovered'; label := 'Owner confirmed receipt';
  elsif p_action = 'found_it' and i.item_type = 'lost' and i.status in ('active','claim_pending') and mine then
    target := 'recovered'; label := 'Owner found the item';
  elsif p_action = 'close' and i.status in ('active','claim_pending','recovered') and (boss or mine) then
    target := 'closed'; label := 'Report closed';
  elsif p_action = 'reopen' and i.status in ('claim_approved','closed') and (boss or mine) then
    target := 'active'; label := 'Report reopened';
  else
    raise exception 'That change is not allowed';
  end if;

  if p_action in ('found_it','close') then
    update claims set status = 'rejected' where item_id = p_item and status = 'pending';
  elsif p_action = 'reopen' then
    update claims set status = 'rejected' where item_id = p_item and status = 'approved';
  end if;
  perform set_status(p_item, target, label, snap, true);
end $$;

create function undo_status(p_item uuid) returns void
language plpgsql security definer set search_path = public as $$
declare a activity; k text; v text;
begin
  perform 1 from items where id = p_item and college_id = my_college() for update;
  if not found then raise exception 'Item not found'; end if;
  select * into a from activity where item_id = p_item order by id desc limit 1;
  if not found or not a.undoable then raise exception 'There is nothing to undo'; end if;
  if not (is_admin() or (a.user_id = auth.uid() and a.created_at > now() - interval '15 minutes')) then
    raise exception 'Only the person who made the change can undo it, within 15 minutes'; end if;
  for k, v in select * from jsonb_each_text(coalesce(a.claim_snapshot, '{}')) loop
    update claims set status = v where id = k::uuid and status <> v;
  end loop;
  perform set_status(p_item, a.previous_status, 'Undid: ' || a.note, null, false);
end $$;

-- A phone number is returned only with the owner's consent.
create function get_contact(p_item uuid, p_user uuid) returns text
language plpgsql security definer set search_path = public as $$
declare i items; num text;
begin
  select * into i from items where id = p_item;
  if not found or not can_see_item(p_item) or i.hidden or p_user = auth.uid() then raise exception 'Not available'; end if;
  if not (
    (p_user = i.user_id and i.contact_pref = 'whatsapp' and i.status in ('active','claim_pending'))
    or exists (select 1 from claims c where c.item_id = p_item and c.status = 'approved'
      and ((c.claimant_id = auth.uid() and p_user = i.user_id) or (c.claimant_id = p_user and i.user_id = auth.uid())))
  ) then raise exception 'Contact is not available for this item'; end if;
  select whatsapp into num from private_contacts where user_id = p_user and allow_whatsapp;
  if num is null then raise exception 'This person has not enabled WhatsApp contact'; end if;
  if (select count(*) from contact_reveals where user_id = auth.uid() and created_at > now() - interval '24 hours') >= 20 then
    raise exception 'Daily contact limit reached'; end if;
  insert into contact_reveals (user_id, target_id, item_id) values (auth.uid(), p_user, p_item);
  return num;
end $$;

---------------- admin
create function admin_users() returns table (id uuid, full_name text, email text, role text, suspended boolean)
language sql stable security definer set search_path = public as $$
  select p.id, p.full_name, u.email::text, p.role, p.suspended from profiles p join auth.users u on u.id = p.id
  where is_admin() and p.college_id = my_college() order by p.full_name $$;

create function admin_set_user(p_user uuid, p_role text, p_suspended boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() or p_user = auth.uid() then raise exception 'Not allowed'; end if;
  update profiles set role = p_role, suspended = p_suspended where id = p_user and college_id = my_college();
end $$;

create function admin_set_hidden(p_item uuid, p_hidden boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not admin_of_item(p_item) then raise exception 'Not allowed'; end if;
  update items set hidden = p_hidden where id = p_item;
end $$;

---------------- permissions
alter table colleges enable row level security;
alter table profiles enable row level security;
alter table private_contacts enable row level security;
alter table categories enable row level security;
alter table items enable row level security;
alter table item_secrets enable row level security;
alter table claims enable row level security;
alter table activity enable row level security;
alter table flags enable row level security;
alter table contact_reveals enable row level security;

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant select on colleges, profiles, private_contacts, categories, items, item_secrets, claims, activity, flags to authenticated;
grant update (full_name) on profiles to authenticated;
grant update (whatsapp, allow_whatsapp) on private_contacts to authenticated;
grant insert (name), update (name, active) on categories to authenticated;
grant usage on sequence categories_id_seq to authenticated;
grant insert (item_type, name, category_id, description, location, event_date, image_path, contact_pref, user_id, college_id) on items to authenticated;
grant update (name, category_id, description, location, event_date, image_path, contact_pref) on items to authenticated;
grant delete on items to authenticated;
grant insert (item_id, details), update (details), delete on item_secrets to authenticated;
grant insert (item_id, reporter_id, reason), update (resolved) on flags to authenticated;

grant execute on function my_college(), is_admin(), can_see_item(uuid), owns_item(uuid), admin_of_item(uuid),
  submit_claim(uuid,text), decide_claim(uuid,boolean), withdraw_claim(uuid), change_status(uuid,text),
  undo_status(uuid), get_contact(uuid,uuid), admin_users(), admin_set_user(uuid,text,boolean),
  admin_set_hidden(uuid,boolean) to authenticated;

create policy read_college on colleges for select to authenticated using (id = my_college());
create policy read_profiles on profiles for select to authenticated using (id = auth.uid() or college_id = my_college());
create policy edit_profile on profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy own_contact on private_contacts for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy read_categories on categories for select to authenticated using (true);
create policy admin_add_category on categories for insert to authenticated with check (is_admin());
create policy admin_edit_category on categories for update to authenticated using (is_admin()) with check (is_admin());

create policy read_items on items for select to authenticated
  using (college_id = my_college() and (not hidden or user_id = auth.uid() or is_admin()));
create policy add_item on items for insert to authenticated with check (user_id = auth.uid() and college_id = my_college());
create policy edit_item on items for update to authenticated
  using (user_id = auth.uid() and college_id = my_college() and status = 'active')
  with check (user_id = auth.uid() and college_id = my_college());
create policy admin_delete_item on items for delete to authenticated using (is_admin() and college_id = my_college());

create policy read_secret on item_secrets for select to authenticated using (owns_item(item_id) or admin_of_item(item_id));
create policy add_secret on item_secrets for insert to authenticated with check (owns_item(item_id));
create policy edit_secret on item_secrets for update to authenticated using (owns_item(item_id)) with check (owns_item(item_id));
create policy drop_secret on item_secrets for delete to authenticated using (owns_item(item_id));

create policy read_claims on claims for select to authenticated using
  ((claimant_id = auth.uid() and my_college() is not null) or owns_item(item_id) or admin_of_item(item_id));
create policy read_activity on activity for select to authenticated using
  (owns_item(item_id) or admin_of_item(item_id)
   or (can_see_item(item_id) and exists (select 1 from claims c where c.item_id = activity.item_id and c.claimant_id = auth.uid())));

create policy add_flag on flags for insert to authenticated with check (reporter_id = auth.uid() and can_see_item(item_id));
create policy read_flags on flags for select to authenticated using (admin_of_item(item_id));
create policy resolve_flags on flags for update to authenticated using (admin_of_item(item_id)) with check (admin_of_item(item_id));

---------------- photo storage (private bucket)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('item-images', 'item-images', false, 2097152, array['image/jpeg','image/png','image/webp']);

create policy upload_own_photo on storage.objects for insert to authenticated
  with check (bucket_id = 'item-images' and (storage.foldername(name))[1] = auth.uid()::text and public.my_college() is not null);
create policy read_photo on storage.objects for select to authenticated
  using (bucket_id = 'item-images' and ((storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.items i where i.image_path = storage.objects.name)));
create policy delete_own_photo on storage.objects for delete to authenticated
  using (bucket_id = 'item-images' and (storage.foldername(name))[1] = auth.uid()::text);
