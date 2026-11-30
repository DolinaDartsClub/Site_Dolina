-- =====================================================================
--  080 · Sécurité : codes de partage tirés avec un hasard sûr
--
--  Les codes des liens de feuille CPARD (10 caractères) et des tournois
--  (6 caractères) étaient tirés avec random(), un hasard rapide mais
--  prévisible. Ils sont maintenant tirés avec gen_random_uuid(), qui
--  utilise le hasard cryptographique du serveur.
--
--  Les codes déjà donnés ne changent pas (les liens envoyés restent valables) ;
--  seuls les nouveaux codes sont concernés. À exécuter après 079.
-- =====================================================================

-- n caractères tirés au hasard sûr dans l'alphabet sans 0/O ni 1/I (32 signes : tirage uniforme)
create or replace function public.code_aleatoire(n integer)
returns text language plpgsql volatile set search_path = public as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  octets bytea := '';
  c text := '';
begin
  -- 12 octets entièrement aléatoires par UUID v4 (on saute ceux qui portent la version et la variante)
  while length(octets) < n loop
    octets := octets || substring(uuid_send(gen_random_uuid()) from 1 for 6) || substring(uuid_send(gen_random_uuid()) from 11 for 6);
  end loop;
  for i in 0 .. n - 1 loop
    c := c || substr(alphabet, 1 + get_byte(octets, i) % 32, 1);
  end loop;
  return c;
end;
$$;
revoke all on function public.code_aleatoire(integer) from public, anon, authenticated;

-- Tournois : même fonction, nouveau tirage
create or replace function public.generer_code_tournoi()
returns text language plpgsql volatile set search_path = public as $$
declare
  c text;
begin
  loop
    c := public.code_aleatoire(6);
    exit when not exists (select 1 from public.tournaments where code = c);
  end loop;
  return c;
end;
$$;

-- Feuilles CPARD : le code tiré par creer_feuille est remplacé à l'insertion par un code sûr
create or replace function public.feuille_code_sur()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c text;
begin
  loop
    c := public.code_aleatoire(10);
    exit when not exists (select 1 from public.feuilles_match where code = c);
  end loop;
  new.code := c;
  return new;
end;
$$;
revoke all on function public.feuille_code_sur() from public, anon, authenticated;

drop trigger if exists feuilles_match_code_sur on public.feuilles_match;
create trigger feuilles_match_code_sur before insert on public.feuilles_match
  for each row execute function public.feuille_code_sur();

notify pgrst, 'reload schema';
