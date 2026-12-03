-- =====================================================================
--  082 · Plusieurs vice-capitaines par équipe
--
--  teams.vice_captain_ids (liste) remplace teams.vice_captain_id (un seul).
--  L'ancienne colonne est gardée et suit automatiquement le premier de la
--  liste (compatibilité). Les vice-capitaines ont les mêmes droits qu'avant :
--  ceux du capitaine pour gérer l'équipe et les feuilles de match.
--  Seuls le capitaine et les admins choisissent les vice-capitaines.
--  À exécuter après 081.
-- =====================================================================

alter table public.teams add column if not exists vice_captain_ids uuid[] not null default '{}';
update public.teams set vice_captain_ids = array[vice_captain_id]
 where vice_captain_id is not null and vice_captain_ids = '{}';

-- Liste propre (sans doublon, sans le capitaine) et ancienne colonne alignée sur le premier vice
create or replace function public.teams_vices_propres()
returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and new.vice_captain_id is distinct from old.vice_captain_id
     and new.vice_captain_ids is not distinct from old.vice_captain_ids then
    -- Écriture par l'ancienne colonne (ancienne version du site) : elle remplace la liste
    new.vice_captain_ids := case when new.vice_captain_id is null then '{}' else array[new.vice_captain_id] end;
  end if;
  new.vice_captain_ids := coalesce((select array_agg(v order by o) from (
      select distinct on (v) v, o from unnest(coalesce(new.vice_captain_ids, '{}')) with ordinality u(v, o)
      where v is not null and v is distinct from new.captain_id order by v, o) d), '{}');
  new.vice_captain_id := new.vice_captain_ids[1];
  return new;
end;
$$;
drop trigger if exists teams_vices_propres on public.teams;
create trigger teams_vices_propres before insert or update on public.teams
  for each row execute function public.teams_vices_propres();

alter table public.teams drop constraint if exists teams_vices_sans_capitaine;
alter table public.teams add constraint teams_vices_sans_capitaine check (not (captain_id = any (vice_captain_ids)));

-- ---------- Droits : capitaine ou l'un des vice-capitaines ----------
create or replace function public.is_captain_of(p_team uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.teams t
    join public.profiles p on p.id = auth.uid()
    where t.id = p_team and (auth.uid() = t.captain_id or auth.uid() = any (t.vice_captain_ids)) and p.status = 'active'
  );
$$;

create or replace function public.is_captain_of_requester(p_profile uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.team_members tm
    join public.teams t on t.id = tm.team_id
    where tm.profile_id = p_profile and (auth.uid() = t.captain_id or auth.uid() = any (t.vice_captain_ids))
  );
$$;

create or replace function public.est_capitaine_ou_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.teams t join public.profiles p on p.id = auth.uid()
    where (auth.uid() = t.captain_id or auth.uid() = any (t.vice_captain_ids)) and p.status = 'active'
  );
$$;

create or replace function public.est_capitaine()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_active_member() and exists (
    select 1 from public.teams t where auth.uid() = t.captain_id or auth.uid() = any (t.vice_captain_ids)
  );
$$;

-- Le capitaine et chaque nouveau vice-capitaine entrent dans l'effectif
create or replace function public.captain_joins_team()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  qui uuid;
begin
  for qui in
    select new.captain_id where new.captain_id is distinct from old.captain_id
    union
    select v from unnest(new.vice_captain_ids) v where not (v = any (coalesce(old.vice_captain_ids, '{}')))
  loop
    if qui is not null then
      insert into public.team_members (team_id, profile_id, status, decided_at, decided_by)
      values (new.id, qui, 'accepted', now(), auth.uid())
      on conflict (team_id, profile_id)
      do update set status = 'accepted', decided_at = now(), decided_by = auth.uid();
    end if;
  end loop;
  return new;
end;
$$;
drop trigger if exists teams_captain_joins on public.teams;
create trigger teams_captain_joins after update of captain_id, vice_captain_id, vice_captain_ids on public.teams
  for each row execute function public.captain_joins_team();

-- Un joueur qui quitte l'équipe n'est plus vice-capitaine
create or replace function public.vice_quitte_equipe()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' or new.status <> 'accepted' then
    update public.teams set vice_captain_ids = array_remove(vice_captain_ids, old.profile_id)
     where id = old.team_id and old.profile_id = any (vice_captain_ids);
  end if;
  return coalesce(new, old);
end;
$$;

-- ---------- Ajouter / retirer un vice-capitaine ----------
create or replace function public.modifier_vice_capitaine(p_team uuid, p_profile uuid, p_ajouter boolean)
returns void language plpgsql security definer set search_path = public as $$
declare
  t public.teams;
  admin boolean := public.is_admin();
begin
  select * into t from public.teams where id = p_team for update;
  if t.id is null then
    raise exception 'Équipe introuvable.';
  end if;
  if not admin and not (coalesce(t.captain_id = auth.uid(), false) and public.is_active_member()) then
    raise exception 'Seuls un admin ou le capitaine de l''équipe peuvent choisir les vice-capitaines.';
  end if;
  if not p_ajouter then
    update public.teams set vice_captain_ids = array_remove(vice_captain_ids, p_profile) where id = p_team;
    return;
  end if;
  if p_profile = t.captain_id then
    raise exception 'Le capitaine ne peut pas être aussi vice-capitaine.';
  end if;
  if not exists (select 1 from public.profiles where id = p_profile and status = 'active') then
    raise exception 'Ce membre n''a pas de compte validé.';
  end if;
  -- Le capitaine choisit parmi ses joueurs ; un admin peut choisir n'importe quel membre
  if not admin and not exists (
    select 1 from public.team_members where team_id = p_team and profile_id = p_profile and status = 'accepted'
  ) then
    raise exception 'Choisissez un joueur de l''équipe.';
  end if;
  if p_profile = any (t.vice_captain_ids) then
    return;
  end if;
  update public.teams set vice_captain_ids = vice_captain_ids || p_profile where id = p_team;
end;
$$;
revoke all on function public.modifier_vice_capitaine(uuid, uuid, boolean) from public, anon;
grant execute on function public.modifier_vice_capitaine(uuid, uuid, boolean) to authenticated;

-- Ancienne fonction (un seul vice) : remplace la liste par ce joueur (ou la vide)
create or replace function public.definir_vice_capitaine(p_team uuid, p_profile uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  t public.teams;
begin
  select * into t from public.teams where id = p_team;
  if t.id is null then
    raise exception 'Équipe introuvable.';
  end if;
  if not public.is_admin() and not (coalesce(t.captain_id = auth.uid(), false) and public.is_active_member()) then
    raise exception 'Seuls un admin ou le capitaine de l''équipe peuvent choisir le vice-capitaine.';
  end if;
  update public.teams set vice_captain_ids = '{}' where id = p_team;
  if p_profile is not null then
    perform public.modifier_vice_capitaine(p_team, p_profile, true);
  end if;
end;
$$;

notify pgrst, 'reload schema';
