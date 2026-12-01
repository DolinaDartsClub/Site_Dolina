-- Script 081 : le capitaine ajoute un joueur à son effectif
\pset tuples_only on
\pset format unaligned
create or replace function _r(uid text, q text) returns text language plpgsql as $f$
declare r text;
begin
  if uid is null then execute 'set local role anon';
  else perform set_config('request.jwt.claim.sub', uid, true); execute 'set local role authenticated'; end if;
  begin execute q into r; exception when others then r := 'ERREUR ' || sqlerrm; end;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub', '', true);
  return coalesce(nullif(r, ''), 'ok');
end $f$;
create or replace function _ok(label text, obtenu text, attendu text) returns text language sql as $f$
  select case when obtenu = attendu or (attendu like 'ERREUR%' and obtenu like attendu || '%') then 'PASS  ' || label else 'FAIL  ' || label || '  attendu: ' || attendu || '  obtenu: ' || obtenu end
$f$;
\set T '11111111-1111-1111-1111-111111111111'
\set W '22222222-2222-2222-2222-222222222222'
\set F '33333333-3333-3333-3333-333333333333'
\set G '44444444-4444-4444-4444-444444444444'
\set PA '55555555-5555-5555-5555-555555555555'
select null from set_config('t.d1', (select id::text from teams where name = 'Dolina 1'), false);
select null from set_config('t.d2', (select id::text from teams where name = 'Dolina 2'), false);
update teams set captain_id = :'F' where name = 'Dolina 1';
insert into team_members (team_id, profile_id, status) values (current_setting('t.d1')::uuid, :'F', 'accepted') on conflict do nothing;
create or replace function _aj(team text, joueur text) returns text language sql as $f$ select format('select capitaine_ajouter_joueur(%L, %L)::text', team, joueur) $f$;

select _ok('capitaine : ajoute un membre du club', _r(:'F', _aj(current_setting('t.d1'), :'G')), 'ok');
select _ok('le joueur est dans l''effectif (accepté, décidé par le capitaine)',
  (select status || '/' || (decided_by = :'F')::text from team_members where team_id = current_setting('t.d1')::uuid and profile_id = :'G'), 'accepted/true');
select _ok('capitaine : déjà dans l''équipe', _r(:'F', _aj(current_setting('t.d1'), :'G')), 'ERREUR Ce joueur fait déjà partie');
select _ok('capitaine : compte pas encore validé refusé', _r(:'F', _aj(current_setting('t.d1'), :'PA')), 'ERREUR Ce joueur n''a pas de compte validé');
select _ok('capitaine : pas pour une autre équipe', _r(:'F', _aj(current_setting('t.d2'), :'G')), 'ERREUR Seuls le capitaine');
select _ok('simple membre : refusé', _r(:'W', _aj(current_setting('t.d1'), :'W')), 'ERREUR Seuls le capitaine');
select _ok('visiteur sans compte : refusé', _r(null, _aj(current_setting('t.d1'), :'W')), 'ERREUR');
-- Demande en attente : l'ajout l'accepte ; le joueur peut être dans une autre équipe
insert into team_members (team_id, profile_id, status) values (current_setting('t.d2')::uuid, :'W', 'accepted') on conflict (team_id, profile_id) do update set status = 'accepted';
insert into team_members (team_id, profile_id, status) values (current_setting('t.d1')::uuid, :'W', 'pending');
select _ok('demande en attente : l''ajout l''accepte', _r(:'F', _aj(current_setting('t.d1'), :'W')), 'ok');
select _ok('Will est dans deux équipes', (select count(*)::text from team_members where profile_id = :'W' and status = 'accepted'), '2');
-- Vice-capitaine : mêmes droits
update teams set vice_captain_id = :'G' where name = 'Dolina 1';
delete from team_members where team_id = current_setting('t.d1')::uuid and profile_id = :'W';
select _ok('vice-capitaine : ajoute un joueur', _r(:'G', _aj(current_setting('t.d1'), :'W')), 'ok');
-- Demande refusée auparavant : l'ajout la remplace
update team_members set status = 'refused' where team_id = current_setting('t.d1')::uuid and profile_id = :'W';
select _ok('demande refusée auparavant : ajout possible', _r(:'F', _aj(current_setting('t.d1'), :'W')), 'ok');
select _ok('admin : ajoute dans n''importe quelle équipe', _r(:'T', _aj(current_setting('t.d2'), :'F')), 'ok');
