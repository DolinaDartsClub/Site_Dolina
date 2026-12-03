// =====================================================================
//  Espace capitaine : demandes pour rejoindre l'équipe, effectif,
//  prochaine rencontre et raccourcis vers le calendrier.
//  Un capitaine voit son équipe ; un admin choisit n'importe quelle équipe.
// =====================================================================

import { supabase, esc, message, erreurFr, profilConnecte, nomAffiche, avatar, estCapitaineDe, vicesDe, barreRubriques } from './app.js?v=__VERSION__';
import { blocRencontresRetard } from './retard.js?v=__VERSION__';
import { chargerClubs, logoAdversaire } from './logos.js?v=__VERSION__';
import { afficherStatsEquipe } from './cap-stats.js?v=__VERSION__';

const zone = document.getElementById('cap-zone');
const zoneMsg = document.getElementById('message');
const choix = document.getElementById('cap-equipes');
const fmt = new Intl.DateTimeFormat('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
const fmtCourt = new Intl.DateTimeFormat('fr-FR', { day: 'numeric', month: 'short' });
const hm = (t) => (t ? t.slice(0, 5).replace(':', 'h') : '');

let moi = null;
let equipes = [];      // équipes accessibles
let active = null;

async function init() {
  moi = await profilConnecte().catch(() => null);
  const acces = document.getElementById('acces');
  if (!moi || moi.status !== 'active') {
    acces.hidden = false;
    acces.innerHTML = `<p class="vide">Espace réservé aux capitaines et aux admins. ${moi ? '' : '<a href="connexion.html">Se connecter</a>'}</p>`;
    return;
  }
  const { data } = await supabase.from('teams').select('*').order('sort_order');
  const admin = moi.role === 'admin';
  equipes = (data || []).filter((t) => admin || estCapitaineDe(t, moi.id));
  if (!equipes.length) {
    acces.hidden = false;
    acces.innerHTML = '<p class="vide">Cet espace est réservé aux capitaines d\'équipe et aux admins.</p>';
    return;
  }
  document.getElementById('contenu').hidden = false;
  const demandee = new URLSearchParams(location.search).get('equipe');
  active = (equipes.find((t) => t.id === demandee || t.name === demandee) || equipes.find((t) => estCapitaineDe(t, moi.id)) || equipes[0]).id;
  // Choix de l'équipe (liste déroulante) dès qu'il y en a plusieurs
  if (equipes.length > 1) {
    choix.hidden = false;
    choix.innerHTML = equipes.map((t) => `<button type="button" data-equipe="${t.id}" aria-pressed="${t.id === active}">${esc(t.name)}${estCapitaineDe(t, moi.id) ? ' <small>mon équipe</small>' : ''}</button>`).join('');
  }
  afficher();
}

// Bandeau de rubriques en haut de la page (comme l'accueil)
const I = (d) => `<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
barreRubriques(document.getElementById('cap-rubriques'), [
  ['cap-equipe', 'Équipe', I('<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>')],
  ['cap-retard', 'À scorer', I('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>')],
  ['cap-demandes', 'Demandes', I('<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M19 8v6M22 11h-6"/>')],
  ['cap-effectif', 'Effectif', I('<circle cx="9" cy="8" r="4"/><path d="M2 21c0-4 3-7 7-7s7 3 7 7M17 4a4 4 0 0 1 0 8M22 21c0-3-2-6-5-6.5"/>')],
  ['cap-stats', 'Statistiques', I('<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>')],
]);

choix.addEventListener('click', (e) => {
  const b = e.target.closest('[data-equipe]');
  if (!b) return;
  active = b.dataset.equipe;
  choix.querySelectorAll('[data-equipe]').forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
  const t = equipes.find((x) => x.id === active);
  history.replaceState(null, '', `?equipe=${encodeURIComponent(t.name)}`);
  message(zoneMsg, '');
  afficher();
});

async function afficher() {
  const t = equipes.find((x) => x.id === active);
  const lienEquipe = `equipes.html#${encodeURIComponent(t.name)}`;
  zone.innerHTML = '<p class="vide">Chargement…</p>';
  const auj = new Date().toLocaleDateString('fr-CA');
  const [rm, rr, rc, , rl] = await Promise.all([
    supabase.from('team_members')
      .select('profile_id, status, requested_at, profiles!team_members_profile_id_fkey(id, first_name, last_name, nickname, use_nickname, photo_path, status)')
      .eq('team_id', t.id).in('status', ['pending', 'accepted']).order('requested_at'),
    supabase.from('rencontres').select('*, salles(nom, adresse, lien_carte)').eq('team_id', t.id)
      .is('score_nous', null).gte('date_match', new Date(Date.now() - 20 * 86400000).toLocaleDateString('fr-CA'))
      .order('date_match').limit(6),
    t.captain_id ? supabase.from('profiles').select('first_name, last_name, nickname, use_nickname').eq('id', t.captain_id).maybeSingle() : Promise.resolve({ data: null }),
    chargerClubs(),
    // Ligue interne : visible des capitaines en lecture (script 076)
    supabase.from('tournaments').select('id, name, status').eq('est_ligue', true).eq('ligue_visible', true)
      .in('status', ['open', 'running', 'finished']).order('created_at', { ascending: false }).limit(2),
  ]);
  if (rm.error) { zone.innerHTML = `<p class="vide">${esc(erreurFr(rm.error))}</p>`; return; }
  const demandes = (rm.data || []).filter((m) => m.status === 'pending' && m.profiles);
  const effectif = (rm.data || []).filter((m) => m.status === 'accepted' && m.profiles?.status === 'active')
    .sort((a, b) => nomAffiche(a.profiles).localeCompare(nomAffiche(b.profiles), 'fr'));
  // Prochaine rencontre : la première pas encore jouée dont la période n'est pas passée
  const prochaine = (rr.data || []).find((r) => (r.date_fin || r.date_match) >= auj);
  const admin = moi.role === 'admin';

  const blocProchaine = prochaine ? (() => {
    const periode = prochaine.date_fin && prochaine.date_fin !== prochaine.date_match;
    const quand = periode
      ? `Entre le ${fmtCourt.format(new Date(`${prochaine.date_match}T12:00:00`))} et le ${fmtCourt.format(new Date(`${prochaine.date_fin}T12:00:00`))} · date à fixer`
      : `${fmt.format(new Date(`${prochaine.date_match}T12:00:00`))}${prochaine.heure_match ? ` à ${hm(prochaine.heure_match)}` : ''}`;
    return `
      <div class="cap-prochaine">
        <span class="cap-prochaine__titre">Prochaine rencontre${prochaine.journee ? ` · ${esc(prochaine.journee)}` : ''}</span>
        <strong class="cap-prochaine__affiche">${logoAdversaire(prochaine.adversaire, 'logo-adv--m')}<span>${esc(t.name)} ${prochaine.domicile ? 'reçoit' : 'chez'} ${esc(prochaine.adversaire)}</span></strong>
        <span>${esc(quand)}${prochaine.heure_rdv ? ` · RDV ${esc(hm(prochaine.heure_rdv))}` : ''}</span>
        ${prochaine.salles ? `<span class="match__format">${esc(prochaine.salles.nom)} · ${esc(prochaine.salles.adresse)}</span>` : ''}
        ${periode ? `<a class="bouton bouton--petit bouton--plein" href="equipes.html?modifier=${encodeURIComponent(prochaine.id)}#${encodeURIComponent(t.name)}">Fixer la date</a>` : ''}
      </div>`;
  })() : '<p class="match__format" style="margin:0">Aucune rencontre à venir dans le calendrier.</p>';

  zone.innerHTML = `
    <section class="carte-info cap-carte" id="cap-equipe">
      <div class="cap-carte__haut">
        <h2>${esc(t.name)}</h2>
        <span class="match__format">${rc.data ? `Capitaine : <strong>${esc(nomAffiche(rc.data))}</strong>` : `Pas de capitaine${admin ? ' · <a href="admin.html#equipes">le désigner</a>' : ''}`}</span>
      </div>
      ${blocVice(t, effectif, admin)}
      ${blocProchaine}
      <div class="cap-raccourcis">
        <a class="cap-raccourci" href="${lienEquipe}"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/></svg><span>Calendrier et scores</span></a>
        <a class="cap-raccourci" href="equipes.html?ajouter=1#${encodeURIComponent(t.name)}"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg><span>Ajouter une rencontre</span></a>
        ${(rl?.data || []).map((l) => `<a class="cap-raccourci" href="tournoi.html?id=${encodeURIComponent(l.id)}"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 21h8M12 17v4M7 4h10v5a5 5 0 0 1-10 0z"/><path d="M17 5h3a3 3 0 0 1-3 4M7 5H4a3 3 0 0 0 3 4"/></svg><span>${esc(l.name)} : résultats et scoring</span></a>`).join('')}
        ${admin ? `<a class="cap-raccourci" href="admin.html#equipes"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/></svg><span>Gérer dans l'admin</span></a>` : ''}
      </div>
    </section>

    <div id="cap-retard" class="cap-retard"></div>

    <section class="section" id="cap-demandes">
      <h2 class="section__titre">Demandes <span class="section__aide">${demandes.length ? `${demandes.length} en attente` : 'aucune en attente'}</span></h2>
      ${demandes.length ? `<ul class="cap-liste">${demandes.map((d) => {
    const valide = d.profiles.status === 'active';
    return `
        <li class="cap-ligne">
          ${avatar(d.profiles, 'avatar--liste')}
          <span class="cap-ligne__texte"><strong>${esc(nomAffiche(d.profiles))}</strong><small>${valide ? 'Veut rejoindre l\'équipe' : 'Compte pas encore validé par un admin'}</small></span>
          <span class="cap-ligne__actions">
            <button type="button" class="bouton bouton--petit bouton--plein" data-cap="accepted" data-id="${d.profile_id}"${valide ? '' : ' disabled title="Un admin doit d\'abord valider ce compte"'}>Accepter</button>
            <button type="button" class="bouton bouton--petit bouton--danger" data-cap="refused" data-id="${d.profile_id}">Refuser</button>
          </span>
        </li>`;
  }).join('')}</ul>` : '<p class="vide">Aucune demande en attente.</p>'}
    </section>

    <section class="section" id="cap-effectif">
      <h2 class="section__titre">Effectif <span class="section__aide">${effectif.length} joueur${effectif.length > 1 ? 's' : ''}</span></h2>
      ${admin || estCapitaineDe(t, moi.id) ? `
      <button type="button" class="bouton bouton--plein cap-ajout__ouvrir" data-ajout-ouvrir aria-expanded="false" aria-controls="cap-ajout">+ Ajouter un joueur</button>
      <div class="cap-ajout" id="cap-ajout" hidden>
        <label class="champ">Rechercher un membre du club
          <input type="search" id="cap-ajout-recherche" placeholder="Prénom, nom ou surnom" autocomplete="off" data-liste="jamais">
        </label>
        <ul class="cap-liste" id="cap-ajout-liste" aria-live="polite"></ul>
        <p class="match__format cap-ajout__aide">Le joueur n'apparaît pas ? Il doit d'abord créer son compte sur le site (<a href="inscription.html">Créer mon compte joueur</a>) et être validé par un admin.</p>
      </div>` : ''}
      ${effectif.length ? `<ul class="cap-liste">${effectif.map((m) => `
        <li class="cap-ligne">
          ${avatar(m.profiles, 'avatar--liste')}
          <a class="cap-ligne__texte" href="profil.html?id=${encodeURIComponent(m.profile_id)}"><strong>${esc(nomAffiche(m.profiles))}</strong>${m.profile_id === t.captain_id ? '<small class="eq-cap">Capitaine</small>' : (vicesDe(t).includes(m.profile_id) ? '<small class="eq-cap eq-cap--vice">Vice-capitaine</small>' : '')}</a>
          ${(admin || estCapitaineDe(t, moi.id)) && m.profile_id !== t.captain_id && m.profile_id !== moi.id ? `<span class="cap-ligne__actions"><button type="button" class="bouton bouton--petit" data-retirer="${m.profile_id}" data-nom="${esc(nomAffiche(m.profiles))}">Retirer</button></span>` : ''}
        </li>`).join('')}</ul>` : '<p class="vide">Aucun joueur dans l\'équipe pour l\'instant.</p>'}
    </section>

    <section class="section cap-stats" id="cap-stats"></section>`;
  blocRencontresRetard(document.getElementById('cap-retard'), t.id);
  afficherStatsEquipe(document.getElementById('cap-stats'), t, effectif);
}

// Vice-capitaines : mêmes accès que le capitaine ; choisis par un admin ou par le capitaine.
// Script 082 : plusieurs vice-capitaines (vice_captain_ids) ; avant, un seul (vice_captain_id).
function blocVice(t, effectif, admin) {
  if (!('vice_captain_id' in t)) return '';   // script 036 pas encore lancé
  const plusieurs = 'vice_captain_ids' in t;
  const vices = vicesDe(t);
  const nom = (id) => { const m = effectif.find((x) => x.profile_id === id); return m ? nomAffiche(m.profiles) : 'Membre'; };
  const peutChoisir = admin || t.captain_id === moi.id;
  if (!peutChoisir) {
    return `<p class="match__format cap-vice">Vice-capitaine${vices.length > 1 ? 's' : ''} : <strong>${vices.length ? vices.map((v) => esc(nom(v))).join(', ') : 'aucun'}</strong></p>`;
  }
  const choixPossibles = effectif.filter((m) => m.profile_id !== t.captain_id && m.profiles?.status === 'active' && !vices.includes(m.profile_id));
  if (!plusieurs) {
    return `
    <label class="champ cap-vice">Vice-capitaine <small>(mêmes accès que le capitaine)</small>
      <select data-vice data-liste="jamais">
        <option value="">Aucun</option>
        ${effectif.filter((m) => m.profile_id !== t.captain_id && m.profiles?.status === 'active').map((m) => `<option value="${m.profile_id}" ${m.profile_id === t.vice_captain_id ? 'selected' : ''}>${esc(nomAffiche(m.profiles))}</option>`).join('')}
      </select>
    </label>`;
  }
  return `
    <div class="cap-vice">
      <p class="cap-vice__titre">Vice-capitaines <small>(mêmes accès que le capitaine)</small></p>
      ${vices.length ? `<ul class="cap-vices">${vices.map((v) => `
        <li><span>${esc(nom(v))}</span><button type="button" class="cap-vices__retirer" data-vice-retirer="${v}" data-nom="${esc(nom(v))}" aria-label="Retirer ${esc(nom(v))} des vice-capitaines">×</button></li>`).join('')}</ul>`
        : '<p class="match__format" style="margin:4px 0">Aucun vice-capitaine pour l\'instant.</p>'}
      ${choixPossibles.length ? `
      <label class="champ cap-vice__ajout"><span class="visuellement-cache">Ajouter un vice-capitaine</span>
        <select data-vice-ajouter data-liste="jamais">
          <option value="">+ Ajouter un vice-capitaine…</option>
          ${choixPossibles.map((m) => `<option value="${m.profile_id}">${esc(nomAffiche(m.profiles))}</option>`).join('')}
        </select>
      </label>` : ''}
    </div>`;
}

async function modifierVice(profil, ajouter, nomJoueur) {
  const t = equipes.find((x) => x.id === active);
  const { error } = await supabase.rpc('modifier_vice_capitaine', { p_team: active, p_profile: profil, p_ajouter: ajouter });
  if (error) {
    message(zoneMsg, error.code === 'P0001' ? error.message
      : /modifier_vice_capitaine/.test(error.message || '') ? 'Le script SQL 082 n\'est pas encore lancé sur Supabase.' : erreurFr(error));
    return afficher();
  }
  const liste = vicesDe(t).filter((v) => v !== profil);
  t.vice_captain_ids = ajouter ? [...liste, profil] : liste;
  t.vice_captain_id = t.vice_captain_ids[0] || null;
  message(zoneMsg, ajouter ? `${nomJoueur} est vice-capitaine de ${t.name}.` : `${nomJoueur} n'est plus vice-capitaine de ${t.name}.`, 'ok');
  afficher();
}

zone.addEventListener('change', async (e) => {
  const a = e.target.closest('select[data-vice-ajouter]');
  if (a) {
    if (!a.value) return;
    a.disabled = true;
    return modifierVice(a.value, true, a.selectedOptions[0].textContent);
  }
  const s = e.target.closest('select[data-vice]');
  if (!s) return;
  s.disabled = true;
  const { error } = await supabase.rpc('definir_vice_capitaine', { p_team: active, p_profile: s.value || null });
  s.disabled = false;
  if (error) { message(zoneMsg, error.code === 'P0001' ? error.message : erreurFr(error)); return afficher(); }
  const t = equipes.find((x) => x.id === active);
  t.vice_captain_id = s.value || null;
  message(zoneMsg, s.value ? `${s.selectedOptions[0].textContent} est vice-capitaine de ${t.name}.` : 'Plus de vice-capitaine pour cette équipe.', 'ok');
  afficher();
});

// ---------- Ajouter un joueur à l'effectif (script 081) ----------
let membresClub = null;   // { profils actifs, équipes de chacun }

async function chargerMembresClub() {
  const [rp, rm, rt] = await Promise.all([
    supabase.from('profiles').select('id, first_name, last_name, nickname, use_nickname, photo_path, status').eq('status', 'active'),
    supabase.from('team_members').select('team_id, profile_id, status').in('status', ['accepted', 'pending']),
    supabase.from('teams').select('id, name'),
  ]);
  if (rp.error) throw rp.error;
  const nomsEquipes = new Map((rt.data || []).map((x) => [x.id, x.name]));
  const rattach = new Map();
  (rm.data || []).forEach((m) => {
    if (!rattach.has(m.profile_id)) rattach.set(m.profile_id, []);
    rattach.get(m.profile_id).push({ team: m.team_id, nom: nomsEquipes.get(m.team_id) || 'une équipe', statut: m.status });
  });
  membresClub = { profils: (rp.data || []).sort((a, b) => nomAffiche(a).localeCompare(nomAffiche(b), 'fr')), rattach };
}

const sansAccent = (x) => String(x || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();

function listerAjoutables() {
  const liste = document.getElementById('cap-ajout-liste');
  if (!liste || !membresClub) return;
  const q = sansAccent(document.getElementById('cap-ajout-recherche').value.trim());
  const candidats = membresClub.profils.filter((p) => {
    const ici = (membresClub.rattach.get(p.id) || []).find((r) => r.team === active);
    if (ici?.statut === 'accepted') return false;   // déjà dans l'effectif
    return !q || sansAccent(`${p.first_name} ${p.last_name} ${p.nickname || ''} ${nomAffiche(p)}`).includes(q);
  });
  liste.innerHTML = candidats.slice(0, 30).map((p) => {
    const r = membresClub.rattach.get(p.id) || [];
    const ailleurs = r.filter((x) => x.team !== active && x.statut === 'accepted').map((x) => x.nom);
    const demande = r.some((x) => x.team === active && x.statut === 'pending');
    const infos = [demande ? 'A demandé à rejoindre l\'équipe' : '', ailleurs.length ? `Déjà dans ${ailleurs.join(', ')}` : ''].filter(Boolean).join(' · ');
    return `
      <li class="cap-ligne">
        ${avatar(p, 'avatar--liste')}
        <span class="cap-ligne__texte"><strong>${esc(nomAffiche(p))}</strong>${infos ? `<small>${esc(infos)}</small>` : ''}</span>
        <span class="cap-ligne__actions"><button type="button" class="bouton bouton--petit bouton--plein" data-ajouter="${p.id}" data-nom="${esc(nomAffiche(p))}">Ajouter</button></span>
      </li>`;
  }).join('') || `<li class="vide">${q ? 'Aucun membre ne correspond.' : 'Tous les membres du club sont déjà dans l\'équipe.'}</li>`;
  if (candidats.length > 30) liste.insertAdjacentHTML('beforeend', `<li class="match__format">${candidats.length - 30} autre(s) : précisez la recherche.</li>`);
}

zone.addEventListener('input', (e) => { if (e.target.id === 'cap-ajout-recherche') listerAjoutables(); });

zone.addEventListener('click', async (e) => {
  const b = e.target.closest('button');
  if (!b) return;
  if (b.dataset.viceRetirer) {
    if (!confirm(`Retirer ${b.dataset.nom} des vice-capitaines ?`)) return;
    b.disabled = true;
    return modifierVice(b.dataset.viceRetirer, false, b.dataset.nom);
  }
  if (b.hasAttribute('data-ajout-ouvrir')) {
    const panneau = document.getElementById('cap-ajout');
    const ouvrir = panneau.hidden;
    panneau.hidden = !ouvrir;
    b.setAttribute('aria-expanded', String(ouvrir));
    if (!ouvrir) return;
    document.getElementById('cap-ajout-liste').innerHTML = '<li class="vide">Chargement…</li>';
    try { await chargerMembresClub(); } catch (err) { document.getElementById('cap-ajout-liste').innerHTML = `<li class="vide">${esc(erreurFr(err))}</li>`; return; }
    listerAjoutables();
    document.getElementById('cap-ajout-recherche').focus();
    return;
  }
  if (b.dataset.ajouter) {
    const t = equipes.find((x) => x.id === active);
    b.disabled = true;
    const { error } = await supabase.rpc('capitaine_ajouter_joueur', { p_team: active, p_profile: b.dataset.ajouter });
    if (error) {
      b.disabled = false;
      return message(zoneMsg, error.code === 'P0001' ? error.message
        : /capitaine_ajouter_joueur/.test(error.message || '') ? 'Le script SQL 081 n\'est pas encore lancé sur Supabase.' : erreurFr(error));
    }
    message(zoneMsg, `${b.dataset.nom} fait maintenant partie de l'équipe ${t.name}.`, 'ok');
    return afficher();
  }
  if (b.dataset.cap) {
    b.disabled = true;
    const { data, error } = await supabase.from('team_members').update({ status: b.dataset.cap })
      .eq('team_id', active).eq('profile_id', b.dataset.id).select('profile_id');
    if (error || !data?.length) { b.disabled = false; return message(zoneMsg, error ? erreurFr(error) : 'La demande n\'a pas pu être mise à jour.'); }
    message(zoneMsg, b.dataset.cap === 'accepted' ? 'Joueur ajouté à l\'équipe.' : 'Demande refusée.', 'ok');
    return afficher();
  }
  if (b.dataset.retirer) {
    const t = equipes.find((x) => x.id === active);
    if (!confirm(`Retirer ${b.dataset.nom} de l'équipe ${t.name} ?`)) return;
    const { data, error } = await supabase.from('team_members').delete().eq('team_id', active).eq('profile_id', b.dataset.retirer).select('profile_id');
    if (error) return message(zoneMsg, erreurFr(error));
    if (!data?.length) return message(zoneMsg, 'Ce joueur n\'a pas pu être retiré (le script SQL 037 est-il lancé ?).');
    message(zoneMsg, `${b.dataset.nom} a été retiré de l'équipe.`, 'ok');
    afficher();
  }
});

init();
