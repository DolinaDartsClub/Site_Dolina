-- Script 080 : codes de partage tirés au hasard sûr
\pset tuples_only on
\pset format unaligned
select case when (select bool_and(code_aleatoire(10) ~ '^[A-HJ-NP-Z2-9]{10}$') from generate_series(1, 500))
  then 'PASS  codes de 10 caractères dans l''alphabet du club' else 'FAIL  format des codes' end;
select case when (select count(distinct code_aleatoire(10)) from generate_series(1, 2000)) = 2000
  then 'PASS  2000 codes tirés, aucun doublon' else 'FAIL  doublons' end;
-- Les 32 signes sortent tous, de façon équilibrée (tirage uniforme)
with t as (select substr(code_aleatoire(10), k, 1) s from generate_series(1, 3200), generate_series(1, 10) k),
     n as (select s, count(*) c from t group by s)
select case when (select count(*) from n) = 32 and (select min(c) from n) > 700 and (select max(c) from n) < 1300
  then 'PASS  les 32 signes sortent de façon équilibrée' else 'FAIL  répartition' end;
select case when generer_code_tournoi() ~ '^[A-HJ-NP-Z2-9]{6}$' then 'PASS  code de tournoi : 6 caractères' else 'FAIL  code tournoi' end;
select case when not has_function_privilege('anon', 'public.code_aleatoire(integer)', 'execute')
  and not has_function_privilege('authenticated', 'public.code_aleatoire(integer)', 'execute')
  then 'PASS  code_aleatoire n''est pas appelable depuis le site' else 'FAIL  droits code_aleatoire' end;
-- Une feuille créée par creer_feuille reçoit un code sûr (remplacé à l'insertion)
insert into rencontres (team_id, adversaire, date_match, domicile) select id, 'Test codes', current_date + 5, true from teams limit 1;
select null from set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
set role authenticated;
select null from set_config('t.f', creer_feuille((select id from rencontres where adversaire = 'Test codes'), 'A', 2)::text, false);
reset role;
select case when (select code ~ '^[A-HJ-NP-Z2-9]{10}$' from feuilles_match where id = current_setting('t.f')::uuid)
  and exists (select 1 from pg_trigger where tgname = 'feuilles_match_code_sur')
  then 'PASS  nouvelle feuille : code sûr de 10 caractères' else 'FAIL  code feuille' end;
