-- =====================================================================
--  081 · Espace capitaine : ajouter un joueur à son effectif
--
--  Le capitaine (ou le vice-capitaine) ajoute directement un membre du club
--  à son équipe, sans attendre que le joueur fasse la demande.
--  - Seuls les comptes validés (membres actifs) peuvent être ajoutés.
--  - Si le joueur avait une demande en attente ou refusée pour cette équipe,
--    elle devient acceptée.
--  - Un joueur peut déjà faire partie d'une autre équipe du club : l'ajout
--    reste possible (le site l'indique au capitaine, sans bloquer).
--  À exécuter après 080.
-- =====================================================================

create or replace function public.capitaine_ajouter_joueur(p_team uuid, p_profile uuid)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if not (public.is_admin() or public.is_captain_of(p_team)) then
    raise exception 'Seuls le capitaine, le vice-capitaine ou un admin peuvent ajouter un joueur à l''équipe.';
  end if;
  if not exists (select 1 from public.teams where id = p_team) then
    raise exception 'Équipe introuvable.';
  end if;
  if not exists (select 1 from public.profiles where id = p_profile and status = 'active') then
    raise exception 'Ce joueur n''a pas de compte validé : il doit d''abord s''inscrire et être validé par un admin.';
  end if;
  if exists (select 1 from public.team_members where team_id = p_team and profile_id = p_profile and status = 'accepted') then
    raise exception 'Ce joueur fait déjà partie de l''équipe.';
  end if;

  insert into public.team_members (team_id, profile_id, status, decided_at, decided_by)
  values (p_team, p_profile, 'accepted', now(), auth.uid())
  on conflict (team_id, profile_id) do update
    set status = 'accepted', decided_at = now(), decided_by = auth.uid();
end;
$$;

revoke all on function public.capitaine_ajouter_joueur(uuid, uuid) from public, anon;
grant execute on function public.capitaine_ajouter_joueur(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';
