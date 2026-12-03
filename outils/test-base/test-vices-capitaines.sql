-- Script 082 : plusieurs vice-capitaines par équipe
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
select null from set_config('t.d1', (select id::text from teams where name = 'Dolina 1'), false);
update teams set captain_id = :'F' where name = 'Dolina 1';
insert into team_members (team_id, profile_id, status) select current_setting('t.d1')::uuid, p, 'accepted' from unnest(array[:'F', :'W', :'G']::uuid[]) p
  on conflict (team_id, profile_id) do update set status = 'accepted';
create or replace function _vice(joueur text, ajouter boolean) returns text language sql as $f$
  select format('select modifier_vice_capitaine(%L, %L, %L)::text', current_setting('t.d1'), joueur, ajouter) $f$;
create or replace function _vices() returns text language sql as $f$
  select coalesce(array_to_string(vice_captain_ids, ','), '') || '|' || coalesce(vice_captain_id::text, '') from teams where id = current_setting('t.d1')::uuid $f$;

select _ok('capitaine : ajoute un 1er vice-capitaine', _r(:'F', _vice(:'W', true)), 'ok');
select _ok('capitaine : ajoute un 2e vice-capitaine', _r(:'F', _vice(:'G', true)), 'ok');
select _ok('deux vice-capitaines, l''ancienne colonne suit le premier', _vices(), :'W' || ',' || :'G' || '|' || :'W');
select _ok('ajouter deux fois le même : sans doublon', _r(:'F', _vice(:'G', true)) || ' ' || _vices(), 'ok ' || :'W' || ',' || :'G' || '|' || :'W');
select _ok('1er vice : droits de capitaine', _r(:'W', format('select is_captain_of(%L)::text', current_setting('t.d1'))), 'true');
select _ok('2e vice : droits de capitaine', _r(:'G', format('select is_captain_of(%L)::text', current_setting('t.d1'))), 'true');
select _ok('2e vice : gère les feuilles de match', _r(:'G', format('select feuille_peut_gerer(%L)::text', current_setting('t.d1'))), 'true');
select _ok('2e vice : espace capitaine (ligue, etc.)', _r(:'G', 'select est_capitaine()::text'), 'true');
select _ok('un vice ne choisit pas les vice-capitaines', _r(:'W', _vice(:'G', false)), 'ERREUR Seuls un admin ou le capitaine');
select _ok('le capitaine ne peut pas être vice', _r(:'F', _vice(:'F', true)), 'ERREUR Le capitaine ne peut pas');
select _ok('hors effectif : refusé', _r(:'F', _vice(:'T', true)), 'ERREUR Choisissez un joueur');
select _ok('simple membre (autre équipe) : refusé', _r(:'W', format('select modifier_vice_capitaine(%L, %L, true)::text', (select id from teams where name = 'Dolina 2'), :'W')), 'ERREUR Seuls un admin ou le capitaine');
select _ok('retirer le 1er : le 2e devient « premier »', _r(:'F', _vice(:'W', false)) || ' ' || _vices(), 'ok ' || :'G' || '|' || :'G');
select _ok('l''ancien vice n''a plus les droits', _r(:'W', format('select is_captain_of(%L)::text', current_setting('t.d1'))), 'false');
select _ok('admin : ajoute un vice hors effectif (il entre dans l''équipe)', _r(:'T', _vice(:'T', true)), 'ok');
select _ok('… et il est dans l''effectif', (select status from team_members where team_id = current_setting('t.d1')::uuid and profile_id = :'T'), 'accepted');
delete from team_members where team_id = current_setting('t.d1')::uuid and profile_id = :'G';
select _ok('un vice qui quitte l''équipe n''est plus vice', _vices(), :'T' || '|' || :'T');
update teams set captain_id = :'T' where id = current_setting('t.d1')::uuid;
select _ok('un vice nommé capitaine sort de la liste des vices', _vices(), '|');
select _ok('ancienne fonction (un seul vice) : remplace la liste', _r(:'T', format('select definir_vice_capitaine(%L, %L)::text', current_setting('t.d1'), :'F')) || ' ' || _vices(), 'ok ' || :'F' || '|' || :'F');
select _ok('visiteur : refusé', _r(null, _vice(:'W', true)), 'ERREUR');
