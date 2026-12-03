# Documentation du site du Dolina Darts Club

> **Version du 31/10/2026** — état vérifié du dépôt (30 pages, 55 modules JavaScript, scripts SQL 001 à 067).
> Ce document sert au **suivi** du site : ce qu'il fait, comment il est construit, comment le faire évoluer
> sans rien casser. Le **pourquoi** (besoins, règles validées, feuille de route) est dans
> [`CAHIER_DES_CHARGES.md`](CAHIER_DES_CHARGES.md).

## Sommaire

1. [Vue d'ensemble](#1-vue-densemble)
2. [Architecture technique](#2-architecture-technique)
3. [Rôles et droits](#3-rôles-et-droits)
4. [Pages du site](#4-pages-du-site)
5. [Modules JavaScript](#5-modules-javascript)
6. [Fonctionnement détaillé par rubrique](#6-fonctionnement-détaillé-par-rubrique)
7. [Base de données](#7-base-de-données)
8. [Publication et mises à jour](#8-publication-et-mises-à-jour)
9. [Tests automatiques](#9-tests-automatiques)
10. [Procédures courantes (pas à pas)](#10-procédures-courantes-pas-à-pas)
11. [Sécurité](#11-sécurité)
12. [Dépannage et pièges connus](#12-dépannage-et-pièges-connus)
13. [Migration vers dolina.mydarts.org](#13-migration-vers-dolinamydartsorg)
14. [Suivi : à faire et en attente](#14-suivi--à-faire-et-en-attente)
15. [Historique des versions](#15-historique-des-versions)

---

## 1. Vue d'ensemble

| | |
|---|---|
| **Adresse actuelle** | https://dolina.mydarts.org/ (copie GitHub Pages : https://dolinadartsclub.github.io/Site_Dolina/) |
| **Adresse prévue** | dolina.mydarts.org (migration en attente, voir § 13) — domaine envisagé à l'origine : dolinadartsclub.fr |
| **Dépôt** | GitHub `DolinaDartsClub/Site_Dolina`, branche `main` |
| **Hébergement des pages** | GitHub Pages (gratuit), publié par GitHub Actions |
| **Données, comptes, droits** | Supabase, offre gratuite, région Europe — projet `zygebzwobnxutowiqgxk` |
| **Coût** | 0 € (hors nom de domaine éventuel) |
| **Contact du club** | dolinadartsclub@gmail.com |
| **Langue / public** | Français, usage surtout sur téléphone ; installable comme une appli (PWA) |

Le site couvre : accueil et actualités, comptes membres, scorer X01 avec matchs en direct, statistiques,
classement et records, équipes et calendrier CPARD, feuille de match officielle CPARD, tournois (poules,
élimination directe, tableaux B), ligue interne et Masters, jeux du club et entraînements, prise de contact,
espace capitaine et espace d'administration.

## 2. Architecture technique

```
 Téléphone / ordinateur (navigateur)
   │  pages HTML + CSS + modules JavaScript (aucune compilation)
   │  servis par GitHub Pages
   ▼
 assets/js/app.js ── client Supabase (clé PUBLIQUE uniquement)
   │
   ▼
 Supabase
   ├─ Auth (comptes, mots de passe)
   ├─ Postgres : tables + règles d'accès RLS + fonctions « RPC » (SECURITY DEFINER)
   ├─ Realtime : matchs en direct, scores live des tournois
   └─ Storage : public-images (actus, logos), photos-profil (privé)
```

**Principes à respecter**

- **Pas d'outil de compilation.** Chaque fichier est lisible et modifiable directement. Modules ES
  (`<script type="module">`), une page = un fichier HTML + un fichier JS.
- **Cache des navigateurs** : tout appel de fichier se fait avec `?v=__VERSION__` (remplacé à chaque
  publication). Tout nouveau fichier doit garder ce suffixe **et** être ajouté à la liste `FICHIERS` de `sw.js`.
- **La sécurité est dans la base**, jamais dans la page : chaque table a la RLS activée ; les opérations
  sensibles passent par des fonctions SQL qui vérifient elles-mêmes les droits (`is_admin()`,
  `is_captain_of()`, `tournoi_organisateur()`, `feuille_peut_gerer()`…).
- **Indicateurs internes** dans les fonctions SQL : `set_config('dolina.interne','oui',true)` permet à une
  fonction autorisée de contourner les verrous des tournois/feuilles ; `dolina.ajout_en_cours` autorise une
  inscription dans un tournoi déjà lancé. Ne jamais les utiliser hors d'une fonction qui a vérifié les droits.
- **Compatibilité** : iOS 14 et plus (fichier `compat.js` chargé avant les modules sur chaque page, qui
  ajoute `Array.at`, `findLast`, `Object.hasOwn`, `replaceAll`, `crypto.randomUUID`, `structuredClone`).
- **Scripts SQL numérotés** (`supabase/NNN_nom.sql`) : chaque évolution de la base est un nouveau script, à
  exécuter **une fois, dans l'ordre**, dans Supabase › SQL Editor. Un script redéfinit les fonctions qu'il
  modifie (la dernière version fait foi).
- **Repli si un script manque** : beaucoup de pages détectent une colonne/fonction absente et fonctionnent
  sans la nouveauté (message de diagnostic pour les admins). Ce n'est pas une raison pour ne pas lancer les scripts.

### Charte graphique

Fond noir mat (`--noir #141414`, cartes `#1e1e1e`), orange (`--orange #f57a00`), gris ; polices Barlow et
Barlow Condensed (titres en majuscules) ; effet « verre » sur cartes et barres. Score Dolina en orange,
adversaire en blanc ; équipe qui reçoit à gauche. Tout est dans `assets/css/style.css` (variables en tête).

## 3. Rôles et droits

| Rôle | Comment on l'obtient | Ce qu'il peut faire |
|---|---|---|
| **Visiteur** | sans compte (choix « Continuer en tant que visiteur », mémorisé 7 jours) | accueil, actus, matchs publics en direct, calendrier des équipes, tournois publics, contact |
| **Inscrit en attente** | crée son compte | se connecter, voir l'état de son compte ; rien de réservé aux membres |
| **Membre** | validé par un admin (`profiles.status = 'active'`) | jouer, stats, classement, records, profils, fil du club, tournois, demander à rejoindre une équipe, sa ligue |
| **Capitaine / vice-capitaines** | désigné par l'admin (le capitaine choisit ses vice-capitaines, autant qu'il veut, script 082) | gérer son équipe (demandes, **ajout d'un membre du club à l'effectif** (081), retrait d'un joueur), saisir le calendrier et les scores, **feuilles de match**, espace capitaine |
| **Organisateur de tournoi** | crée le tournoi (tout membre) | inscriptions, lancement, formats, corrections, clôture, tableau B |
| **Admin** | `profiles.role = 'admin'` (script 002 pour le premier) | tout : membres, rôles, équipes, actus, demandes, matchs, tournois, sauvegarde, exports, **ligue interne**, **niveaux des joueurs** |

Règles particulières : le dernier admin ne peut pas être retiré ; un capitaine ne gère qu'une équipe ;
les **niveaux** ne sont visibles et modifiables que par les admins ; la **ligue interne** est invisible
pour les non-admins tant que l'admin ne l'a pas ouverte.

## 4. Pages du site

| Page | Rôle | Accès |
|---|---|---|
| `index.html` | Accueil : entraînements, actus (carrousel), prochaines rencontres, résultats, matchs en cours, derniers matchs, tournois, rappels de ligue, « Rejoindre le club » | tous |
| `live.html` | Score en direct d'une partie publique (ardoise, onglets par manche, récap) | tous (lien partageable) |
| `article.html` | Article + partage (WhatsApp, LinkedIn, Facebook, copie) | tous |
| `inscription.html`, `connexion.html` | Création de compte, connexion (email **ou** identifiant) | tous |
| `mot-de-passe-oublie.html`, `mot-de-passe.html` | Mot de passe oublié (demande à l'admin tant que les emails sont inactifs) ; nouveau mot de passe | tous |
| `compte.html` | Mon compte : profil, équipes, saison, rappels de ligue, mot de passe, bandeaux capitaine/admin | connecté |
| `profil.html` | Profil d'un membre (sans `id` : le mien) | membres |
| `mes-donnees.html` | Mes données (RGPD) : consultation, impression/PDF, export | connecté |
| `jouer.html` | Choix des jeux : Match X01, tournois, feuille CPARD, jeux du club, entraînements | membres |
| `scorer.html` | Scorer X01 (saisie des volées, dartbot, voix, guide de finish) | créateur de la partie / organisateur |
| `mes-parties.html` | Historique des parties (X01 et jeux du club) | membres |
| `compter.html` | Entraînement « Compter une manche » (dont match dartbot contre dartbot) | membres |
| `pentadarts.html` | Pentadarts, Capital, Cricket | membres |
| `echauffement.html` | Échauffement du club | membres |
| `stats.html` | Mes stats (ou celles d'un membre : `?id=`) | membres |
| `classement.html` | Classement : onglets Joueurs, Doublettes, Records du club | membres |
| `records.html` | Records du club (onglet du classement) | membres |
| `face-a-face.html` | Face-à-face entre deux membres ou deux doublettes | membres |
| `equipes.html` | Équipes : calendrier, résultats, effectif, salles ; onglet **Fil du club** | tous (effectif et fil : membres) |
| `capitaine.html` | Espace capitaine | capitaines, vice, admin |
| `feuille.html` | **Feuille de match CPARD** (liste, création, feuille, lien adverse `?code=`, lien spectateurs `?id=`) | membres d'équipe ; capitaine adverse par le lien ; tout le monde en spectateur |
| `tournois.html` | Mes tournois, rejoindre avec un code, derniers tournois du club | membres |
| `tournoi-creer.html` | Créer / modifier un tournoi | membres |
| `tournoi.html` | Page d'un tournoi ou de la ligue : participants, poules, arbre(s), matchs, stats, gestion | participants, organisateur, spectateurs si public |
| `club.html` | Présentation du club et questions fréquentes (référencement) | tous |
| `contact.html` | Nous contacter (adhésion, renseignement…) | tous |
| `admin.html` | Espace d'administration (menu des rubriques en haut à droite) | admins |
| `mentions-legales.html` | Mentions légales et confidentialité | tous |
| `bientot.html` | Page d'attente des rubriques pas encore ouvertes | tous |

**Fenêtre de bienvenue** : un visiteur non connecté voit d'abord « Se connecter / Créer mon compte joueur /
Continuer en tant que visiteur » (pas sur connexion, inscription, live, article, contact, liens de feuille `?code=` et `?id=`…).

## 5. Modules JavaScript

| Module | Rôle |
|---|---|
| `app.js` | Outils communs : client Supabase, `esc`, `message` (bandeau flottant dans l'admin), `surPlace`, `profilConnecte`, `lienJoueur`, `formatPartie`, `etatPartie`, photos, navigation, fenêtre de bienvenue, listes déroulantes |
| `config.js` | URL et clé **publique** Supabase, `EMAILS_ACTIFS`, `EMAIL_CLUB` |
| `compat.js` | Fonctions manquantes des anciens iPad/iPhone (script classique, avant les modules) |
| `x01.js` | **Moteur X01** pur et testé : volées, bust, finish double, manches/sets, prolongation, stats, suggestions de finish |
| `scorer.js` | Écran de saisie, enregistrement en direct, validation des matchs de tournoi et de feuille |
| `dartbot.js` | Adversaire simulé fléchette par fléchette (moyenne et réussite au double réglables) |
| `voix.js` | Annonces vocales (synthèse vocale du navigateur, français / anglais) |
| `cible.js` | Cible SVG aux dimensions réelles (tirage au bull, dartbot) |
| `live.js` | Direct : ardoise, onglets de manches, stats par manche |
| `accueil.js` | Accueil (temps réel) |
| `jouer.js`, `mes-parties.js` | Création de partie et reprise ; historique |
| `compter.js`, `compter-calcul.js` | Entraînement compter |
| `pentadarts.js`, `pentadarts-regles.js` | Jeux du club (règles pures testées) |
| `echauffement.js`, `echauffement-regles.js` | Échauffement (règles pures testées) |
| `stats.js`, `classement.js`, `records.js`, `face-a-face.js`, `profil.js`, `profil-commun.js` | Statistiques et profils |
| `equipes.js`, `logos.js`, `ics.js`, `retard.js`, `fil.js` | Équipes, logos (adverses et propres), export agenda, rencontres à scorer, fil du club |
| `capitaine.js`, `cap-stats.js` | Espace capitaine |
| `feuille.js` | Feuille de match CPARD (ordre officiel des 20 matchs, compositions, signatures, PDF) |
| `tournois.js`, `tournoi-creer.js`, `tournoi.js`, `tournoi-commun.js` | Tournois et ligue |
| `rappels-ligue.js` | Rappels de ligue (accueil, Mon compte) |
| `compte.js`, `connexion.js`, `inscription.js`, `mot-de-passe*.js`, `mes-donnees.js`, `recadrage.js` | Comptes |
| `contact.js`, `article.js` | Contact, article |
| `admin.js` + `admin-*.js` | Admin : membres/équipes, actus, demandes, matchs, tournois, sauvegarde, exports, comptes sans email, invités |

## 6. Fonctionnement détaillé par rubrique

### 6.1 Comptes

- Inscription libre → compte **en attente** → validation par un admin (Admin › Inscriptions).
- **Emails inactifs** (`EMAILS_ACTIFS = false`) : pas de confirmation par email ; « Mot de passe oublié »
  crée une demande traitée par l'admin, qui génère un **mot de passe provisoire** à envoyer (WhatsApp/SMS/email) ;
  le membre est invité à le changer.
- **Comptes sans email** (créés par l'admin) : identifiant + code, ou « profil géré » sans connexion.
  Un admin peut ensuite leur **donner un email et un téléphone** (script 061) : ils se connectent alors avec
  l'email, l'identifiant ne sert plus, rien n'est perdu.
- **Rattacher un invité** : les parties/tournois joués comme invité peuvent être rattachés au compte d'un
  membre (Admin › Membres › fiche), avec annulation.
- Photo de profil : recadrée 400×400, stockage privé, visible des membres connectés.
- RGPD : « Mes données » et suppression de son compte (les matchs de tournoi restent en « Ancien joueur »).

### 6.2 Scorer X01 et parties

- Jeux : 301, 501, score libre ; seul, 1 contre 1, jusqu'à 4 joueurs, double 2 contre 2, contre le dartbot.
- Format : « premier à » (par défaut) ou « au meilleur de » N manches, sets optionnels.
- **Prolongation** (script 067, option des tournois/ligue) : en « premier à N », à **(N-1)-(N-1)** il faut
  **N+1** manches (ligue : premier à 4, 5 si 3-3). Le moteur `x01.js` l'applique ; le format s'affiche
  « premier à 4 manches (5 si 3-3) ».
- Saisie : pavé, raccourcis de scores, « Nombre de tentatives aux doubles » (0 à 3) demandé quand la volée part de 50 ou moins, et au finish, appui long = saisie du reste,
  guide de finish (masqué par défaut en tournoi), annonce vocale.
- **Double 2 contre 2** (script 079) : avant sa première volée, chaque équipe choisit son **premier lanceur**
  (`choisir_premier_lanceur` ; scoreur, joueur de l'équipe ou lien de la feuille CPARD). Il commence **chaque
  manche**, puis les joueurs alternent dans la manche. Chaque volée enregistre son lanceur (`visits.player_id`),
  ce qui fait les stats individuelles ; les anciennes parties gardent l'alternance depuis le début de la partie.
- Parties publiques visibles en direct ; parties contre le dartbot **toujours privées** ; une partie abandonnée
  est supprimée ; toutes les parties lancées depuis Jouer sont des **parties de club** (le choix ligue/amical a été retiré).

### 6.3 Statistiques, classement, records, fil

- **Stats** : seules les parties terminées en 301/501 ; moyenne 3 fléchettes = points ÷ fléchettes × 3
  (bust = 3 fléchettes, 0 point) ; 9 premières = 3 premières volées de chaque manche ; réussite au double =
  finishs ÷ fléchettes au double ; parties seul exclues du bilan.
- **Classement** (Joueurs, Doublettes) : **uniquement les matchs de ligue et de tournoi** (feuilles CPARD
  comprises, comptées « ligue ») ; ordre : matchs gagnés, manches gagnées, réussite au double, moyenne ;
  minimum de manches réglable (5 par défaut).
- **Records du club** : meilleure moyenne sur une partie (≥ 9 fléchettes) et plus haut finish, par trimestre
  de saison ou depuis toujours ; membres seulement.
- **Fil du club** (membres) : annonces calculées automatiquement — finish ≥ 100, 180, volée ≥ 120,
  moyenne ≥ 60, records perso/club ; doubles compris (lanceur déduit de l'ordre de jeu) ; exclus : dartbot,
  amicaux, parties seul.
- **Matchs bâclés** (script 073) : une partie dont les volées ont été tapées à la chaîne (au moins 6 volées
  saisies moins de 4 s après la précédente, et au moins 30 % des volées) est marquée **« ⚠ À vérifier »** à la
  fin : elle sort des stats (classement, Mes stats, records, fil, stats de tournoi) tant que personne n'a
  décidé. En tournoi, seul l'organisateur peut alors valider le résultat (il choisit de garder ou non les
  stats). **Admin › Matchs** : filtre « À vérifier / hors stats », boutons « Garder les stats » / « Exclure
  des stats » / « Remettre dans les stats » sur toute partie terminée ; le **résultat** du match reste
  (tournoi, ligue), seules les statistiques sont retirées. Les matchs de tournoi peuvent aussi y être
  supprimés : le match redevient « à jouer » dans son tournoi.

### 6.3 bis Répertoire des joueurs invités (script 074)

- Chaque nom d'invité saisi est **gardé automatiquement** dans `joueurs_invites` : joueurs d'une partie (Jouer),
  participants et partenaires de doublette d'un tournoi ou de la ligue, joueurs de **notre** équipe saisis à la
  main sur une feuille CPARD (avec l'équipe). Les joueurs de l'équipe adverse ne sont pas enregistrés.
- Un même nom n'est gardé qu'une fois (casse, accents et espaces ignorés) ; un nom identique à celui d'un membre
  actif n'est pas enregistré. Reprise des invités déjà saisis avant le script.
- **Recherche** (`assets/js/annuaire.js`) : Jouer › + Membre (section « Invités déjà venus ») et + Invité
  (suggestions) ; tournoi › Ajouter des participants (un toucher ajoute l'invité) et partenaire de doublette ;
  feuille CPARD › « Autre joueur » : suggestions des membres du club (le choisir le sélectionne comme membre) et
  des invités, ceux de l'équipe en premier.
- Lecture : membres actifs ; renommer / supprimer : admin (table, pas encore d'écran dédié).

### 6.4 Équipes, calendrier, logos

- Calendrier par équipe (saison CPARD 2026-2027 chargée par le script 031), filtres À venir / Résultats / Tout,
  export agenda, carnet de salles, rencontres à scorer signalées (« À scorer », « À mettre à jour »).
- **Logos adverses** partagés par club (CAL 1, CAL 3…) ; **logo propre** à une équipe du site (ex. ARMY 78),
  sinon logo Dolina.
- **Équipe de test** (case dans Admin › Équipes, script 058) : absente de l'accueil, garde sa page.
- Admin › Équipes : créer, renommer, ordonner, supprimer, capitaine, vice-capitaine, logo, équipe de test.

### 6.5 Feuille de match CPARD (`feuille.html`, scripts 056, 057, 064, 070)

1. **Liste** par équipe (onglets), séparée Domicile / Extérieur ; bouton « + Nouvelle rencontre » (crée la
   rencontre au calendrier et ouvre sa feuille) ; « Feuille de match » aussi sur chaque rencontre de la page Équipes, même déjà jouée.
2. **Camp** : l'équipe qui **reçoit est toujours l'équipe A (à gauche)**, les visiteurs l'équipe E — automatique.
3. **Compositions** : A, B, C, D (ou E, F, G, H), doubles A1/A2 (E1/E2), remplaçant Y (Z). Notre équipe se
   choisit dans l'effectif (ou nom libre) ; le **capitaine adverse** saisit la sienne par un **lien sans compte**
   (`feuille.html?code=…`). **Compositions masquées l'une de l'autre** jusqu'au lancement (garanti par la base).
4. **Lancer la rencontre** (capitaine qui gère) quand les deux équipes sont complètes ; annulable tant
   qu'aucun match n'a commencé.
5. **20 matchs dans l'ordre officiel FFD**, avec ⊙ (qui commence), répartis sur les cibles choisies :

   | # | A | E | ⊙ | | # | A | E | ⊙ |
   |---|---|---|---|---|---|---|---|---|
   | 1 | A | F | A | | 11 | A | G | A |
   | 2 | B | E | E | | 12 | C | E | A |
   | 3 | C | H | A | | 13 | B | H | E |
   | 4 | D | G | E | | 14 | D | F | E |
   | 5 | A | E | E | | 15 | A | H | E |
   | 6 | B | F | A | | 16 | D | E | A |
   | 7 | C | G | E | | 17 | B | G | A |
   | 8 | D | H | A | | 18 | C | F | E |
   | 9 | A1 | E1 | A | | 19 | A1 | E2 | E |
   | 10 | A2 | E2 | A | | 20 | A2 | E1 | E |

6. Chaque match : **au scorer** (501, meilleur des 3 manches, stats dans le compte des joueurs, type « ligue »)
   ou **score saisi** (2-0, 2-1, 1-2, 0-2, sans stats). « Corriger » remet un match à jouer. La page reste en place après une saisie.
7. **Remplacement** : un par équipe, « Y remplace D après le match 10 » → les matchs suivants (doubles compris) passent au remplaçant.
8. **Signatures** (070) : quand les 20 matchs sont terminés, chaque capitaine appuie sur « ✍️ Signer » et signe
   au doigt **en plein écran** (téléphone tourné possible). Le capitaine adverse peut signer sur son propre
   téléphone par son lien, ou sur celui du capitaine qui reçoit. Corriger un match efface les signatures.
9. **Validation** (capitaine qui gère, les deux signatures présentes) → score reporté au calendrier, article
   publié (option). « Rouvrir » efface les signatures.
10. **PDF** (070) : un **vrai fichier PDF d'une seule page A4** au format FFD (logos FFD et CPARD côte à côte,
    compositions, 20 matchs, colonne SCORE, TOTAL / MANCHES / RÉSULTAT, signatures), dessiné dans le navigateur
    avec jsPDF (chargé à la demande depuis jsdelivr). Ordinateur : téléchargement direct. Téléphone : fenêtre
    « PDF prêt » → Partager / enregistrer (Mail pour dscpard@gmail.com, WhatsApp, Fichiers) ou Ouvrir le PDF.
11. **Spectateurs** (070) : lien public `feuille.html?id=…` (bloc « Lien spectateurs » pour le capitaine et les
    joueurs) : sans compte, score mis à jour toutes les 8 secondes, « Suivre » sur chaque match en cours au
    scorer, compositions visibles seulement après le lancement, rien de modifiable, signatures non affichées.
13. **Qui peut scorer** (078) : le capitaine et les joueurs de l'équipe, **tout membre du club connecté**
    (scorer complet ou saisie du score) et **quiconque a le lien du capitaine adverse**, même sans compte
    (**scorer complet** ou saisie du score : `scorer.html?id=…&code=…`, écritures par `volee_feuille_code`,
    `annuler_volees_feuille_code`, `statut_partie_feuille_code`, `valider_match_feuille_code`,
    `abandonner_partie_feuille_code` ; partie au nom du capitaine qui a créé la feuille, stats aux joueurs du club). Corriger un match saisi reste réservé au capitaine qui gère.
12. **Bilan des joueurs** (072) : dans l'espace capitaine › Statistiques, tableau « Championnat CPARD » cumulant
    les feuilles **validées** : matchs gagnés–perdus (simples, doubles), manches gagnées–perdues, rencontres
    jouées, selon la période choisie. Affichage (03/12/2026) : par joueur **journées**, **simples gagnés / joués**, **doubles gagnés / joués** et **%** de matchs gagnés (barre), tri au choix ; le nom ouvre le profil. Joueurs réellement alignés (remplacements compris), invités par leur nom.

### 6.6 Tournois

- Formats : **poules + phase finale** ou **élimination directe** ; individuel ou doublettes ; code d'accès + QR code.
- Inscriptions par code, ajout par l'organisateur (membres cochés, invités un par ligne).
- Lancement : format des matchs (jeu, manches, sets, **prolongation**), nombre de poules, cibles par poule et
  de phase finale. Poules : 3 pts victoire / 1 pt défaite, départage (077) : différence de manches, puis manches gagnées, puis matchs joués (le plus passe devant), puis confrontation directe ; ex aequo affiché seulement en cas d'égalité parfaite ;
  qualifiés croisés en phase finale (1er A contre 2e B…).
- En cours : lancer un match (tirage au bull), score en direct, validation, corriger le score, forfait,
  **clôturer un match** (nul / sans suite, pour les matchs sans suite d'arbre), format par tour, **ajouter un
  joueur** dans une poule, annuler le lancement tant que rien n'est joué.
- **Tableau B (poules)** : créé à la fin des poules avec les non-qualifiés (poule unique ou élimination directe), script 052 (+ correctif 066).
- **Tableau B en double élimination** (élimination directe, script 065) : option à la création ; chaque
  éliminé du A rejoint le B au tour qui lui correspond (ordre inversé), exemptions gérées, format du B choisi à
  part au lancement, **le B a son propre vainqueur** (pas de grande finale), pas de match pour la 3e place ;
  le finaliste du A ne descend pas dans le B (règle confirmée par le club le 31/10/2026).
- Admin › Tournois : liste et suppression (parties gardées ou supprimées).

### 6.7 Ligue interne et Masters

- Créée par l'admin (Admin › Tournois), **masquée** tant que l'admin ne l'ouvre pas.
- Au lancement : nombre de **poules**, **qualifiés par poule** pour le Master, format proposé **premier à 4
  avec prolongation (5 si 3-3)** ; poules **équilibrées selon le niveau** (serpentin), invités répartis en dernier.
- **Niveaux** (1 très fort → 5 débutant) : donnés par l'admin dans Admin › Membres ou sur la page de la ligue
  avant lancement ; jamais visibles des joueurs ; utilisés **uniquement** pour la ligue.
- Points : **victoire 3, défaite jouée 1, forfait 0, nul 1 chacun** ; forfait ou nul proposé par un joueur et
  confirmé par l'autre ; l'admin tranche si besoin.
- **Fin de saison** (date réglée par l'admin) ; rappels dans Mon compte et sur l'accueil (urgent : ≤ 30 jours ou réponse attendue).
- Vue joueur « Mes matchs » (une ligne par adversaire, Jouer, menu ⋯) ; grille complète repliée.
- **Contacter l'adversaire sur WhatsApp** (script 068) : icône à côté de « Jouer », message pré-rempli. Le
  téléphone reste privé tant que le joueur n'a pas accepté de le partager (bandeau « Partager » dans Mes matchs,
  ou case dans Mon compte) ; seuls ses adversaires de ligue le reçoivent.
- **Match à distance, avec caméra** (script 071) — ⏸ **en pause, non visible sur le site** (`MATCH_DISTANCE_ACTIF = false` dans `config.js` ; script 071 déjà exécuté : passer la constante à `true` suffit pour l'activer) : au lancement d'un match (tirage au bull), case « 📹 Match à
  distance ». Réservé à la ligue, en individuel, entre deux joueurs ayant un compte ; lancé par l'un des deux
  joueurs (ou l'organisateur). L'adversaire clique « Rejoindre » dans Mes matchs. Les deux téléphones partagent la
  partie : **chacun saisit uniquement ses volées** (contrôlé par la base), l'autre les reçoit aussitôt (canal
  Supabase Realtime + vérification toutes les 5 s). Chacun n'annule que sa propre dernière volée ; seul celui qui a
  lancé peut abandonner. Vidéo : caméra arrière qui filme la cible, image de l'adversaire en haut du scorer, micro,
  « Agrandir » ; **WebRTC de téléphone à téléphone, rien n'est enregistré**. Mise en relation par des serveurs
  STUN gratuits ; si la vidéo ne passe pas entre deux réseaux, on peut ajouter un relais TURN dans
  `config.js` (`SERVEURS_TURN`), les scores fonctionnent de toute façon. Un match à distance n'occupe pas de cible
  du club. Validation par l'un ou l'autre joueur ; règles de points inchangées.
- **Match en pause** (script 077) : un match lancé mais pas fini reste « en cours » (non validé) et peut être
  repris plus tard par l'un ou l'autre joueur (« Reprendre », il tient alors le score) ou l'organisateur ; en
  attendant, ses joueurs peuvent lancer d'autres matchs. Un match sans volée depuis 45 min n'occupe plus la cible.
- **Ordre des tournois** (077) : partout (accueil, Tournois, Admin) les tournois en cours d'abord, puis la ligue
  interne, puis les inscriptions ouvertes, puis les terminés.
- **Capitaines** (script 076) : les capitaines et vice-capitaines voient la ligue (ouverte aux membres) en
  **spectateur** : classement, Master, matchs et résultats, onglet Stats (récap du scoring) ; rien de modifiable,
  code caché. Raccourci « <ligue> : résultats et scoring » dans l'espace capitaine.
- **Ajouter un membre** après le lancement, même ligue complète (une place est créée) ; ses matchs contre sa poule sont créés.
- Puis **Master** (phase finale) avec les qualifiés. Têtes de série avec 2 poules : 1A, 1B, 2A, 2B, 3A, 3B…
  (script 069) ; arbre à la puissance de 2 supérieure, exemptions pour les mieux classés. Exemple 5 qualifiés
  par poule (10 joueurs, arbre de 16) : barrages 4B-5A et 4A-5B ; quarts 1A-(4B/5A), 2B-3A, 1B-(4A/5B), 2A-3B.

### 6.8 Jeux du club et entraînement

Pentadarts (5 jeux, 3 à 5 joueurs), Capital, Cricket (1 à 8 joueurs, en manches) avec reprise sur un autre
appareil. Le **cricket joué seul** suit les règles classiques (22/11/2026) : 20 à 15 et le centre, 3 touches pour
fermer, chaque touche en plus rapporte sa valeur (25 au centre) tant qu'un adversaire n'a pas fermé ; gagne la
manche, aussitôt, celui qui a tout fermé avec au moins autant de points que chacun des autres. Saisie : une ligne
par numéro avec simple / double / triple. Le jeu 2 « cricket » du **Pentadarts** garde les règles du club
(cases Double et Triple, sans points) ; Échauffement (20, 19, 18, 16, bulle puis doubles 20→1, normal/expert) ; Compter une manche
(dont match dartbot contre dartbot). « À venir » : exercices par niveau, défi du mois, tour de l'horloge.

### 6.9 Actualités, contact, administration

- **Actus** (admin) : rédaction, photo, brouillon/publication, article pré-rempli depuis une rencontre ;
  aperçus de partage `a/<id>.html` générés automatiquement.
- **Nous contacter** : demande enregistrée (anti-abus), moyen de recontact choisi ; traitée dans Admin › Demandes.
- **Admin** (menu en haut à droite) : Inscriptions (valider ou refuser les nouveaux comptes), Membres
  (rôles, statut, niveau, email, mot de passe provisoire, invités, parties, création d'un membre sans email), Équipes, Demandes (contact, équipe, mot de passe), Actus, Matchs, Tournois,
  Exports CSV, Sauvegarde. Après une modification la page **reste en place** (message en bandeau flottant en bas).

## 7. Base de données

### 7.1 Tables

| Table | Contenu |
|---|---|
| `profiles`, `profile_private` | Profil public, coordonnées privées (email, téléphone, accord de partage du téléphone en ligue) |
| `teams`, `team_members` | Équipes (capitaine, vice, ordre, logo, accueil) et rattachements |
| `articles` | Actualités (liées à une équipe possible) |
| `settings` | Réglages (seuil du classement…) |
| `games`, `game_sides`, `game_players`, `visits` | Parties X01, camps, joueurs, volées |
| `jeux_parties` | Pentadarts, Capital, Cricket |
| `tournaments`, `tournament_entries`, `tournament_matches` | Tournois / ligue, inscrits, matchs (arbres A et B, poules) |
| `propositions_ligue` | Forfaits / nuls proposés entre joueurs |
| `niveaux_joueurs` | Niveau des membres (admin seulement) |
| `rencontres`, `salles`, `clubs_adverses` | Calendrier CPARD, salles, logos adverses |
| `feuilles_match`, `feuille_matchs` | Feuilles CPARD et leurs 20 matchs |
| `contact_requests` | Demandes « Nous contacter » et mot de passe oublié |
| `rattachements_invites` | Historique des rattachements d'invités |

### 7.2 Scripts SQL (à exécuter dans l'ordre)

> État au 13/11/2026 : scripts **001 à 073 exécutés** en production ; **074 à 078 à exécuter**. Le match à distance (071) reste masqué sur le site.
> Pour chaque nouveau script : l'exécuter une fois, dans l'ordre, puis cocher sa ligne ici.
> Pour chaque nouveau script : l'exécuter une fois, dans l'ordre, puis cocher sa ligne ici.

| N° | Objet | Exécuté |
|---|---|---|
| 001 | Base de données v1 (profils, équipes, actus, parties, RLS) | ✅ |
| 002 | Premier administrateur (une seule fois) | ✅ |
| 003 | Correctif lien parties/joueurs | ✅ |
| 004 | Réinitialiser un mot de passe (outil admin, à la demande) | — |
| 005 | Administration (suppression de compte, toujours un admin) | ✅ |
| 006 | Stockage des images d'actualités | ✅ |
| 007 | Profil : marque des fléchettes | ✅ |
| 008 | Surnom affiché | ✅ |
| 009 | Jouer (création de partie) | ✅ |
| 011 | Suppression des parties abandonnées | ✅ |
| 012–017 | Tournois : création, tirage, accueil, guide de finish, matchs, corrections | ✅ |
| 018 | Nous contacter | ✅ |
| 019–023 | Stats, stats de tournoi, classement, sans parties seul, face-à-face | ✅ |
| 024 | Sauvegarde | ✅ |
| 025–026 | Photo de profil, RGPD | ✅ |
| 027–029 | Suppression de tournoi, une cible par poule, type club/ligue/amical | ✅ |
| 030–031 | Calendrier des équipes, saison 2026-2027 | ✅ |
| 032–034 | Records, préférence de contact, logos adverses | ✅ |
| 035–038 | Comptes sans email, vice-capitaine, espace capitaine, mot de passe provisoire | ✅ |
| 039–041 | Jeux du club, reprise, cricket | ✅ |
| 042 | Plusieurs cibles par poule | ✅ |
| 043 | Cibles de la phase finale | ✅ |
| 044 | Ligue interne (masquée) | ✅ |
| 045 | Classement : seulement ligue et tournois | ✅ |
| 046 | Dartbot toujours privé | ✅ |
| 047 | Fil du club | ✅ |
| 048 | Derniers tournois du club | ✅ |
| 049 | Fil du club : doubles | ✅ |
| 050 | Ligue : fin de saison, nuls, forfaits | ✅ |
| 051 | Ajouter un joueur pendant un tournoi | ✅ |
| 052 | Tableau B des non-qualifiés | ✅ |
| 053 | Clôturer un match (nul / sans suite) | ✅ |
| 054 | Rattacher un invité à un compte | ✅ |
| 055 | Logo propre à chaque équipe | ✅ |
| 056 | Feuille de match CPARD | ✅ |
| 057 | Feuille : compositions masquées jusqu'au lancement | ✅ |
| 058 | Équipe de test masquée de l'accueil | ✅ |
| 059 | Ligue : ajouter un membre après le lancement | ✅ |
| 060 | Niveaux des joueurs (têtes de série) | ✅ |
| 061 | Donner un email à un compte sans email | ✅ |
| 062 | Niveaux jamais montrés aux joueurs | ✅ |
| 063 | Niveaux : admin seulement, ligue seulement | ✅ |
| 064 | Feuille : l'équipe qui reçoit est toujours A | ✅ |
| 065 | Tableau B en double élimination | ✅ |
| 066 | Correctif tableau B (DELETE sans WHERE) | ✅ |
| 067 | Prolongation des matchs « premier à N » | ✅ |
| 068 | Ligue : contacter son adversaire sur WhatsApp (numéro partagé avec accord) | ✅ |
| 069 | Master / phase finale : têtes de série croisées avec 2 poules (1A, 1B, 2A, 2B…) | ✅ |
| 070 | Feuille CPARD : spectateurs en direct, signature à distance (`signer_feuille`) | ✅ |
| 071 | Ligue : match à distance avec caméra (`games.a_distance`, `camp_distance`, `statut_partie_distance`) | ✅ exécuté, option masquée sur le site (`MATCH_DISTANCE_ACTIF = false`) |
| 072 | Espace capitaine : bilan CPARD des joueurs (`stats_cpard_equipe`) | ✅ |
| 073 | Matchs « à vérifier » (saisie trop rapide) et « hors stats » (`statistiques_partie`) | ✅ |
| 074 | Répertoire des joueurs invités (`joueurs_invites`, enregistrement automatique) | ✅ |
| 075 | Bilan CPARD : manches gagnées/perdues en simples et en doubles | ✅ |
| 076 | Ligue interne visible des capitaines en lecture (`est_capitaine`, `ligue_ouverte_capitaine`) | ✅ |
| 077 | Ligue : matchs en pause (`partie_active`, `reprendre_partie_tournoi`), départage par différence de manches, ordre des tournois | ✅ |
| 078 | Feuille CPARD : scorer et saisie du score par le lien adverse (sans compte) et par tout membre du club | ✅ |
| 079 | Doublettes : choix du premier lanceur de chaque équipe (`choisir_premier_lanceur`) | ✅ |
| 080 | Sécurité : codes de feuille et de tournoi tirés au hasard sûr (`code_aleatoire`) | ✅ |
| 081 | Espace capitaine : ajouter un membre du club à son effectif (`capitaine_ajouter_joueur`) | ⏳ |
| 082 | Plusieurs vice-capitaines par équipe (`vice_captain_ids`, `modifier_vice_capitaine`) | ⏳ |

Le dossier `supabase/emails/` contient les modèles d'emails (confirmation, nouveau mot de passe) à coller dans
Supabase › Authentication › Email Templates le jour où les emails seront activés.

### 7.3 Principales fonctions (RPC appelées par le site)

| Domaine | Fonctions (script de la dernière version) |
|---|---|
| Comptes / admin | `admin_creer_membre` (035), `admin_changer_code` (035), `admin_mot_de_passe_provisoire` (038), `admin_ajouter_email` (061), `admin_delete_account` (026), `delete_my_account` (026), `mes_donnees` (026), `mot_de_passe_change` (038), `invites_correspondants` / `rattacher_invite` / `annuler_rattachements` (054), `definir_niveau_joueur` (060) |
| Stats | `stats_joueur` (022), `stats_tournoi` (020), `classement_membres` / `classement_doublettes` (045), `records_club` (032), `face_a_face*` / `liste_doublettes` (023), `fil_du_club` (049) |
| Tournois | `rejoindre_tournoi` / `apercu_tournoi` (044), `lancer_tournoi` (065), `annuler_lancement` (013), `tournoi_detail` (065), `tournois_en_cours` (044), `lancer_match_tournoi` (071, option à distance), `valider_match_tournoi` (071) / `forfait_match` / `reinitialiser_match` / `lancer_phase_finale` (016), `statut_partie_distance` (071), `corriger_score_match` (017), `definir_format_tour` (065), `definir_cibles_poule` (042), `definir_cibles_finale` (043), `cloturer_match` (053), `ajouter_joueur_en_cours` (059), `creer_tableau_b` (066), `derniers_tournois` (065), `supprimer_tournoi` (027) |
| Ligue | `definir_visibilite_ligue` / `definir_qualifies` (044), `definir_fin_saison` / `proposer_resultat_ligue` / `repondre_proposition_ligue` / `match_nul_ligue` / `propositions_ligue_en_cours` / `mes_rappels_ligue` (050), `niveaux_tournoi` (063), `contacts_ligue` (068) |
| Feuille CPARD | `creer_feuille` (064), `feuille_detail` (070), `feuilles_rencontres`, `enregistrer_compo` (057), `lancer_rencontre` / `annuler_lancement_feuille` (057), `definir_cibles_feuille`, `definir_remplacement` (057), `lancer_match_feuille`, `valider_match_feuille`, `saisir_resultat_feuille`, `remettre_match_feuille`, `signer_feuille` (070), `valider_feuille` (070), `stats_cpard_equipe` (072), `rouvrir_feuille`, `supprimer_feuille`, `feuille_de_partie` (056) |
| Divers | `envoyer_demande_contact_v2` (038), `sauvegarde_club` / `espace_utilise` (024), `definir_vice_capitaine` (036), `forme_equipe` (037) |

Les fonctions internes (non appelables depuis le site) gèrent les arbres (`creer_arbre`, `faire_avancer`,
`creer_tableau_b_double`, `b_resoudre`), les poules (`creer_poules`, `classement_poule`), les verrous
(`verrou_partie_tournoi`, `verrou_partie_feuille`…) et les droits (`is_admin`, `is_captain_of`,
`tournoi_organisateur`, `tournoi_participant`, `feuille_peut_gerer`, `feuille_peut_jouer`).

## 8. Publication et mises à jour

Fichier `.github/workflows/publier-site.yml` (« Publier le site ») :

1. Déclenché à chaque `push` sur `main`, toutes les 15 minutes (aperçus de partage des nouveaux articles), ou à la main (Actions › Run workflow).
2. Lance les tests du scorer (`node outils/test-x01.mjs`) : **un échec bloque la publication**.
3. `outils/generer-partage.mjs` remplace `__VERSION__`, crée `a/<id>.html` pour chaque article publié et ne republie que si quelque chose a changé.
4. Envoi sur GitHub Pages (réglage unique : Settings › Pages › Source : « GitHub Actions »).

**Modifier le site** : modifier/ajouter les fichiers → commit sur `main` → la publication part toute seule
(1 à 2 minutes). Vérifier dans l'onglet Actions qu'elle est verte. Un nouveau fichier : suffixe `?v=__VERSION__`
+ ajout dans `sw.js`. Une évolution de base : **nouveau script numéroté** (ne jamais modifier un script déjà
exécuté en production, sauf correctif identique repris dans un nouveau script).

### Variables d'environnement

Le site est statique : il ne lit **aucun** fichier `.env` (sa configuration publique est `assets/js/config.js`).
Le modèle `.env.example` (sans secret) liste les variables utiles aux outils : `SITE_URL` et les variables
d'Actions pour `outils/generer-partage.mjs`, `PG*` pour la base de test locale, et les noms des secrets FTP
(à créer uniquement dans GitHub). Copie locale : `cp .env.example .env` (le `.env` est ignoré par Git).

## 9. Tests automatiques

| Commande | Ce qu'elle vérifie | État au 31/10/2026 |
|---|---|---|
| `node outils/test-x01.mjs` | Règles du scorer (dont prolongation) | 18 réussis |
| `node outils/test-dartbot.mjs` | Dartbot | 45 réussis |
| `node outils/test-compter.mjs` | Compter une manche | 25 réussis |
| `node outils/test-pentadarts.mjs` | Pentadarts, Capital, Cricket | 67 réussis |
| `node outils/test-echauffement.mjs` | Échauffement | 20 réussis |
| `bash outils/test-base/tout-tester.sh` | **Toute la base** : droits, tournois, ligue, feuille, niveaux… (45 groupes, base neuve à chaque groupe) | **894 réussis, 0 échec** |

La base de test est un Postgres 16 local qui imite Supabase (`stub.sql`) : voir `outils/test-base/LISEZMOI.md`.
Utilisateurs de test : Tony (admin), Will, Franck, Gérald (membres), Paul (en attente).
**Règle** : toute nouvelle fonction SQL arrive avec son fichier `test-xxx.sql` ; lancer `tout-tester.sh` avant chaque publication d'un script.

## 10. Procédures courantes (pas à pas)

**Exécuter un script SQL** — Supabase › SQL Editor › New query → coller **tout** le fichier → Run → vérifier
« Success ». Un message d'erreur = ne pas passer au suivant, noter l'erreur.

**Valider un nouveau membre** — Admin › Inscriptions → Valider (puis l'équipe dans Admin › Membres si besoin).

**Mot de passe oublié** — Admin › Demandes (ou fiche du membre) → « Mot de passe provisoire » → envoyer par WhatsApp/SMS.

**Membre sans email** — Admin › Membres › bouton « + Créer un membre sans email » (en haut de la liste) (identifiant + code, ou profil géré).
Plus tard : fiche → « Passer à un compte avec email ».

**Rattacher des matchs joués comme invité** — Admin › Membres › fiche → « Matchs joués comme invité ».

**Équipe** — Admin › Équipes : créer, capitaine, vice, logo, « Équipe de test ».

**Préparer et lancer la ligue** — Admin › Tournois › créer la ligue → inscrire les membres → vérifier les
niveaux (page de la ligue ou Admin › Membres) → Lancer : 2 poules, qualifiés par poule, premier à 4 +
prolongation → régler la fin de saison → **ouvrir la ligue** (visibilité) quand tout est prêt. En cours de
saison : « + Ajouter un membre ». Fin : vérifier les résultats manquants (trancher), puis lancer le Master.

**Rencontre CPARD** — Jouer › Match officiel CPARD (ou Équipes › Feuille de match) → ouvrir/créer la
rencontre → saisir notre compo → envoyer le lien au capitaine adverse → Lancer la rencontre → matchs →
remplacement si besoin → signatures → Valider → Télécharger le PDF (« Enregistrer au format PDF ») → Envoyer au CPARD (joindre le PDF).

**Sauvegarde** — Admin › Sauvegarde → télécharger le fichier (au moins une fois par mois : l'offre gratuite
de Supabase ne sauvegarde pas). Les images ne sont pas dans le fichier (seulement leurs noms).

## 11. Sécurité

- `config.js` ne contient que la clé **publique** (`sb_publishable_…`), faite pour être visible.
- **Jamais** dans le dépôt ni dans une conversation : clé secrète Supabase (`sb_secret_…`, `service_role`),
  mot de passe de la base, mots de passe SMTP, mots de passe FTP / hébergement.
- Pour un déploiement FTP (§ 13) : uniquement par les **secrets GitHub** `FTP_SERVEUR`, `FTP_UTILISATEUR`,
  `FTP_MOT_DE_PASSE`, `FTP_DOSSIER`.
- Les droits sont garantis par la base (RLS + fonctions qui vérifient le rôle) : la page n'est qu'un affichage.
- Données sensibles masquées par la base : niveaux, code du lien adverse (feuille), compositions avant
  lancement, coordonnées privées, ligue masquée.
- **Audit du 30/11/2026** (`outils/test-base/test-securite.sql`, rejoué à chaque test) : visiteur, compte en
  attente et simple membre ne peuvent ni lire les données privées ni se donner des droits ; aucun texte
  saisi (noms, articles, feuille) ne s'exécute dans les pages.
- **Réglages du serveur** : `.htaccess` à la racine (lu par OVH, ignoré par GitHub Pages) : HTTPS forcé,
  HSTS 1 an (sans les autres sous-domaines de mydarts.org), interdiction d'afficher le site dans un cadre,
  **CSP** : scripts du site uniquement, données vers la base Supabase du club, polices Google. Note A/A+ sur
  securityheaders.com. ⚠️ Toute nouvelle ressource externe (script, image, API) doit être ajoutée à la CSP,
  sinon le navigateur la bloque. Aucun script en ligne dans les pages (`connexion-filet.js`).
- **Bibliothèques** copiées dans `assets/vendor/` (supabase-js 2.45.4 regroupé avec esbuild, jsPDF 2.5.1) :
  plus de dépendance au CDN. Pour changer de version : `npm i @supabase/supabase-js@X`, puis
  `esbuild e.js --bundle --format=esm --minify --target=es2019` avec `export * from '@supabase/supabase-js'`.
- **Publication** : actions GitHub épinglées par empreinte (commit). FTPS en `security: loose` car le FTP
  d'OVH présente un certificat auto-signé (essai `strict` refusé) : à passer en `strict` si l'hébergeur
  installe un vrai certificat.
- **Codes de partage** (script 080) : tirés au hasard sûr (`code_aleatoire`, à partir de `gen_random_uuid`).

### 11.1 Référencement

- Pages proposées aux moteurs : accueil, équipes, tournois, contact, mentions légales et chaque article
  (titre, description et adresse officielle `canonical` vers dolina.mydarts.org, ce qui évite le doublon avec
  la copie GitHub Pages). Toutes les autres pages portent `noindex`.
- `robots.txt` et `sitemap.xml` sont générés à chaque publication par `outils/generer-partage.mjs`
  (articles publiés compris).
- Accueil : titre et `<h1>` avec la ville, fiche `SportsClub` (schema.org : adresse, horaires, réseaux).
- **Page « Le club »** (`club.html`, texte fixe lisible par les moteurs) : présentation, entraînements,
  compétition, questions fréquentes (fiche `FAQPage` schema.org, à garder identique au texte affiché).
  Infos données par le club le 30/11/2026 : essai gratuit, fléchettes prêtées, débutants bienvenus,
  licence FFD obligatoire pour le championnat, au minimum 5 joueurs par entraînement.
- La fenêtre d'accueil des visiteurs n'apparaît pas aux robots des moteurs et des réseaux sociaux.

## 12. Dépannage et pièges connus

| Symptôme | Cause probable | Solution |
|---|---|---|
| Une nouveauté ne marche pas en ligne mais marche en test | Script SQL pas encore exécuté | Exécuter les scripts manquants (§ 7.2) |
| « Could not find the function … » / « column … not found » | Script manquant, ou cache de schéma Supabase | Exécuter le script ; sinon `notify pgrst, 'reload schema';` |
| « DELETE requires a WHERE clause » | Supabase refuse un DELETE/UPDATE sans condition | Toujours écrire `where …` (même `where true` sur une table temporaire) |
| Ancienne version affichée après publication | Cache du navigateur / appli installée | Recharger ; fermer et rouvrir l'onglet ; vérifier que le fichier a bien `?v=__VERSION__` |
| Le bouton « Se connecter » ne fait rien (vieux iPad) | Fonction JS trop récente | `compat.js` couvre iOS 14+ ; le message de la page de connexion indique la fonction en cause |
| Connexion perdue à chaque page sur iPhone/iPad | Safari « Bloquer tous les cookies » | Le désactiver ; pas de navigation privée (la page le signale) |
| « Mot de passe oublié » n'envoie rien | Emails inactifs | Mot de passe provisoire par l'admin ; activer les emails plus tard (§ 14) |
| Clic sur un bouton qui ouvre un profil | Attribut `data-profil` hors d'un `.lien-joueur` | Seuls les éléments `.lien-joueur[data-profil]` ouvrent un profil |
| Publication rouge dans Actions | Test du scorer en échec | Corriger le moteur ou le test avant de republier |

## 13. Migration vers dolina.mydarts.org

État : **faite le 18/11/2026**. Le site est servi par le serveur OVH du gestionnaire de mydarts.org (dossier `web`,
HTTPS automatique) ; la publication GitHub Actions l'y envoie en FTPS à chaque mise à jour.

- Secrets du dépôt : `FTP_SERVEUR`, `FTP_UTILISATEUR`, `FTP_MOT_DE_PASSE`, `FTP_DOSSIER` (= `/web/`) ; variable
  `SITE_URL` = `https://dolina.mydarts.org/` (aperçus de partage). Ne jamais les écrire ailleurs.
- Serveur : `web` = racine du site (le dossier `stats` de l'hébergeur est à garder), `private` = fichiers non
  publics, `log` = journaux. Sauvegardes du serveur : à demander à l'hébergeur (le code est sur GitHub, les
  données sur Supabase).
- Supabase › Authentication › URL Configuration : Site URL `https://dolina.mydarts.org`, Redirect URLs
  `https://dolina.mydarts.org/**` (+ l'ancienne adresse GitHub pendant la transition).
- Adresses mises à jour : balises og (`index.html`, `article.html`), `generer-partage.mjs`, message du code
  (`admin-sans-email.js`), README.
- Pas de CNAME : le DNS de mydarts.org appartient à la plateforme du gestionnaire. Supabase reste dans le cloud
  (pas de Supabase sous Docker sur le serveur pour l'instant).
- GitHub Pages continue d'être publié (copie de secours, mêmes données).

## 14. Suivi : à faire et en attente

**À faire par le club**
- Noter le niveau des membres de la ligue ; créer et lancer la ligue (2 poules, Master à 8 conseillé).
- Fournir les informations de l'association pour les mentions légales (RGPD).

**En attente d'un élément**
- Voix du commentateur : prompt et 345 annonces prêts ; brancher les fichiers MP3 quand ils sont générés.
- Emails automatiques : configurer un SMTP (domaine du club + Brevo, ou Gmail), puis `EMAILS_ACTIFS = true`
  et « Confirm email » dans Supabase.

**Idées notées, pas commencées** : exercices par niveau, défi du mois et classement mensuel Compter, tour de
l'horloge, mode hors ligne du scorer, notifications push, expiration des mots de passe provisoires, option
aller-retour pour la ligue.

## 15. Historique des versions

| Date | Principales évolutions |
|---|---|
| 15/10/2026 | Première version : accueil, direct, comptes, admin, actus, scorer X01, mes parties, tournois (T1-T3), contact, stats, classement, face-à-face, profils, sauvegarde, photos, RGPD |
| 16/10/2026 | Une cible par poule, QR code, voix, dartbot, calendrier des équipes (saison 2026-2027), records, exports CSV |
| 17-18/10/2026 | Espace capitaine, prochaines rencontres, refonte visuelle (verre, barres), Compter une manche, raccourcis du scorer |
| 19-20/10/2026 | Logos adverses, comptes sans email, vice-capitaine, mot de passe provisoire, jeux du club (Pentadarts, Capital, Cricket), échauffement, cibles multiples |
| 21-23/10/2026 | Ligue interne, fil du club, derniers tournois, fin de saison, tableau B, clôture de match, score live, liens profils, invités, gestion des équipes, logo d'équipe, **feuille de match CPARD** |
| 24-25/10/2026 | Retrait du choix ligue/amical, compatibilité iOS 14+, ajout en cours de ligue, niveaux, onglet Records, email pour les comptes sans email |
| 27/10/2026 | Niveaux réservés à l'admin et à la ligue, PDF CPARD (totaux, logos, une page), équipe qui reçoit = A, fenêtre de bienvenue, **tableau B en double élimination**, correctif tableau B |
| 30/10/2026 | Bouton « Accepter » corrigé, feuille sur rencontres jouées, admin sans remontée de page, niveaux sur la page de la ligue, **prolongation** |
| 31/10/2026 | Relecture complète, tests remis à jour (`tout-tester.sh`), documentation et cahier des charges v2 |
| 04/11/2026 | Feuille CPARD : vrai PDF d'une page (téléchargement réparé), signature plein écran et à distance, lien spectateurs en direct |
| 08/11/2026 | Ligue : match à distance avec caméra (script 071, en pause) ; accueil : tournoi privé cliquable pour ses participants ; espace capitaine : bilan CPARD des joueurs (072) |
| 03/12/2026 | Plusieurs vice-capitaines par équipe (082) |
| 03/12/2026 | Espace capitaine › stats CPARD : journées, simples et doubles gagnés / joués, % |
| 01/12/2026 | Scorer : la question « Nombre de tentatives aux doubles » (0 à 3) revient à 50 ou moins |
| 01/12/2026 | Espace capitaine : « Ajouter un joueur » à l'effectif (membres validés, recherche, équipe déjà occupée signalée sans bloquer) (081) |
| 30/11/2026 | Page « Le club » avec questions fréquentes (référencement) ; audit de sécurité ; `.htaccess` (HTTPS, en-têtes, CSP), bibliothèques en local, actions épinglées, codes sûrs (080) ; référencement (titres, descriptions, canonical, noindex, sitemap, robots, fiche SportsClub) |
| 22/11/2026 | Doublettes : premier lanceur choisi par chaque équipe, le même à chaque manche (079) ; cricket seul en règles classiques avec points et boutons simple / double / triple par numéro |
| 20/11/2026 | Feuille CPARD : tout le monde peut scorer (lien adverse sans compte, membres du club) (078) |
| 18/11/2026 | Migration vers https://dolina.mydarts.org (envoi FTPS automatique), adresses mises à jour |
| 17/11/2026 | Ligue : matchs en pause et reprise, départage par différence de manches, ordre des tournois (077) ; liens Instagram et Facebook sur l'accueil |
| 16/11/2026 | Ligue interne accessible aux capitaines en lecture, raccourci dans l'espace capitaine (076) |
| 13/11/2026 | Répertoire des joueurs invités : enregistrement automatique et recherche partout où l'on ajoute un joueur (074) |
| 11/11/2026 | Matchs bâclés : alerte « à vérifier » et « hors stats » (073) ; suppression des matchs de tournoi depuis Admin › Matchs |

Le détail de chaque changement est dans l'historique Git (`git log`).
