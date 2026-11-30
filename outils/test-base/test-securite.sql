-- Audit de sécurité : un visiteur, un compte en attente ou un simple membre ne peut pas
-- lire les données privées ni se donner des droits.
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
  return coalesce(r, 'NULL');
end $f$;
create or replace function _ok(label text, obtenu text, attendu text) returns text language sql as $f$
  select case when obtenu = attendu or (attendu = 'ERREUR' and obtenu like 'ERREUR%') then 'PASS  ' || label else 'FAIL  ' || label || '  attendu: ' || attendu || '  obtenu: ' || obtenu end
$f$;
\set W '22222222-2222-2222-2222-222222222222'
\set F '33333333-3333-3333-3333-333333333333'
\set PA '55555555-5555-5555-5555-555555555555'
update profile_private set phone = '0600000000' where id = :'F';
insert into contact_requests (motif, first_name, last_name, phone, email, message, contact_pref) values ('question', 'A', 'B', '0611111111', 'a@b.fr', 'x', 'email');

-- Visiteur sans compte
select _ok('anon : ne lit pas les profils', _r(null, 'select count(*)::text from profiles'), '0');
select _ok('anon : ne lit pas les téléphones', _r(null, 'select count(*)::text from profile_private'), '0');
select _ok('anon : ne lit pas les demandes de contact', _r(null, 'select count(*)::text from contact_requests'), '0');
select _ok('anon : ne lit pas les réglages', _r(null, 'select count(*)::text from settings'), '0');
select _ok('anon : ne crée pas d''article', _r(null, $$insert into articles (title, body) values ('x', 'y') returning 'créé'$$), 'ERREUR');
select _ok('anon : ne voit pas les parties privées', _r(null, $$select count(*)::text from games where visibility <> 'public'$$), '0');

-- Compte en attente de validation (inscription libre)
select _ok('en attente : ne se valide pas lui-même', _r(:'PA', $$update profiles set status = 'active', role = 'admin' where id = auth.uid() returning status || '/' || role$$), 'pending/member');
select _ok('en attente : ne lit pas les profils des membres', _r(:'PA', $$select count(*)::text from profiles where id <> auth.uid()$$), '0');
select _ok('en attente : ne crée pas de partie', _r(:'PA', $$insert into games (created_by, variant, start_score, mode) values (auth.uid(), '501', 501, 'single') returning 'créé'$$), 'ERREUR');
select _ok('en attente : ne crée pas de tournoi', _r(:'PA', $$insert into tournaments (name, created_by) values ('x', auth.uid()) returning 'créé'$$), 'ERREUR');
select _ok('en attente : ne s''inscrit pas dans une équipe comme acceptée', _r(:'PA', $$insert into team_members (team_id, profile_id, status) select id, auth.uid(), 'accepted' from teams limit 1 returning 'créé'$$), 'ERREUR');

-- Simple membre validé
select _ok('membre : ne devient pas admin', _r(:'W', $$update profiles set role = 'admin' where id = auth.uid() returning role$$), 'member');
select _ok('membre : ne modifie pas le profil d''un autre', _r(:'W', $$with x as (update profiles set first_name = 'pirate' where id <> auth.uid() returning 1) select count(*)::text from x$$), '0');
select _ok('membre : ne lit pas le téléphone d''un autre', _r(:'W', $$select count(*)::text from profile_private where id <> auth.uid()$$), '0');
select _ok('membre : ne lit pas les demandes de contact', _r(:'W', 'select count(*)::text from contact_requests'), '0');
select _ok('membre : ne publie pas d''article', _r(:'W', $$insert into articles (title, body) values ('x', 'y') returning 'créé'$$), 'ERREUR');
select _ok('membre : ne change pas les réglages', _r(:'W', $$with x as (update settings set value = value returning 1) select count(*)::text from x$$), '0');
select _ok('membre : ne crée pas d''équipe', _r(:'W', $$insert into teams (name) values ('x') returning 'créé'$$), 'ERREUR');
select _ok('membre : ne donne pas de niveau', _r(:'W', format('select definir_niveau_joueur(%L, 1)::text', :'F')), 'ERREUR');
select _ok('membre : ne voit pas les niveaux', _r(:'W', 'select count(*)::text from niveaux_joueurs'), '0');
select _ok('membre : ne crée pas de partie au nom d''un autre', _r(:'W', format($$insert into games (created_by, variant, start_score, mode) values (%L, '501', 501, 'single') returning 'créé'$$, :'F')), 'ERREUR');
select _ok('membre : n''envoie pas de photo dans le dossier d''un autre', _r(:'W', format($$insert into storage.objects (bucket_id, name) values ('photos-profil', %L) returning 'créé'$$, :'F' || '/x.jpg')), 'ERREUR');
select _ok('membre : ne dépose pas d''image publique', _r(:'W', $$insert into storage.objects (bucket_id, name) values ('public-images', 'articles/x.jpg') returning 'créé'$$), 'ERREUR');
