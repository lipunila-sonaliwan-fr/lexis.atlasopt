&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL Lexis+ : complément d'Atlas SQL.
&&
&& Analyse un code T-SQL (procédure, fonction, déclencheur, vue, script), le réécrit pour de
&& meilleurs temps de réponse et recommande les index à créer sur les tables.
&&
&&   principal.prg  fenêtre : code source, schéma, constats, code optimisé, index, rapport, options
&&   lexique.prg    découpage lexical sans perte, instructions, modules, boucles
&&   schema.prg     schéma (DDL, script de collecte SSMS, import d'un projet Atlas SQL)
&&   requetes.prg   blocs de requête, sources, colonnes, prédicats
&&   regles.prg     catalogue des règles, détection, réécritures
&&   index.prg      recommandations d'index (clés, INCLUDE, fusion, index existants)
&&   reecriture.prg application des réécritures, rapport Markdown
&&   analyse.prg    enchaînement de l'analyse
&&   GUIDE.md       guide d'utilisation (onglet Aide)

ui = paquet("interface")
APP_NOM = "Optimiseur T-SQL Lexis+"
APP_VERSION = "1.0"
ouvrirbase(":memoire:")
DOSSIER_APP = systeme.dossierprogramme()
FICHIER_REGLAGES = fichier.joindre(fichier.dossierperso(), ".optimiseur_tsql.json")
REGLAGES = LIRE_REGLAGES()
OPTS = REGLAGES.options
ANALYSE_COURANTE = nul
SCHEMA_COURANT = SCHEMA_VIDE()
SCHEMA_TEXTE_ANALYSE = nul
CHEMIN_SOURCE = ""
TITRE_SOURCE = "sans titre"
MODIFIE_DEPUIS = 0
DERNIER_SRC = nul
DERNIER_SCH = nul
MAJ_PROGRAMME = faux
CONSTATS_VUS = {}
INDEX_VUS = {}
ATLAS_CHEMIN = ""
ATLAS_AU_DEMARRAGE = faux
ATLAS_LISTE = {}
ATLAS_BASES_L = {}
EXEMPLES = {{"Exemple…", ""}, {"Procédure de recherche (ps_commandes.sql)", "ps_commandes.sql"}, ;
            {"Déclencheur (trg_lignes.sql)", "trg_lignes.sql"}, {"Fonction et vue (fn_vue.sql)", "fn_vue.sql"}, ;
            {"Lot divers : CTE, MERGE, #temp (divers.sql)", "divers.sql"}}
OPTIONS_LIBELLES = {{"sargable", "Réécrire les prédicats non SARGables (fonction ou calcul sur une colonne filtrée)"}, ;
                    {"ci", "Collation insensible à la casse : UPPER() et LOWER() sur une colonne sont inutiles"}, ;
                    {"conversions", "Corriger les conversions implicites (N'…' ou variable nvarchar face à une colonne varchar)"}, ;
                    {"notin", "NOT IN (sous-requête) → NOT EXISTS"}, ;
                    {"exists", "IF (SELECT COUNT(*) …) > 0 → IF EXISTS (SELECT 1 …)"}, ;
                    {"recompile", "OPTION (RECOMPILE) sur les requêtes « attrape-tout » (@p IS NULL OR col = @p)"}, ;
                    {"etoile", "Développer SELECT * en liste de colonnes (schéma connu)"}, ;
                    {"curseur", "Curseurs sans option → LOCAL FAST_FORWARD"}, ;
                    {"nocount", "SET NOCOUNT ON dans les procédures et déclencheurs"}, ;
                    {"declencheur", "Sortie immédiate des déclencheurs quand aucune ligne n'est touchée"}, ;
                    {"schema_prefixe", "Préfixer les tables par leur schéma (schéma connu)"}, ;
                    {"annoter", "Annoter chaque réécriture d'un commentaire /* Rxx */"}, ;
                    {"entete", "Commentaire d'en-tête résumant les réécritures"}, ;
                    {"online", "Index : ONLINE = ON (éditions Enterprise, Developer, Azure SQL)"}, ;
                    {"compression", "Index : DATA_COMPRESSION = PAGE"}}

essayer
  ui.icone(fichier.joindre(DOSSIER_APP, "ressources", "optimiseur.png"))
capturer e
finessayer

&& ------------------------------------------------------------------------------ fenêtre
fen = ui.fenetre{titre = APP_NOM, largeur = 1560, hauteur = 960, disposition = "bordure", densite = "compacte"}
fen.surtouchebas = @TOUCHE

lbl_etat = fen:ajouter(ui.etiquette("Ouvrez un fichier .sql, collez du code T-SQL ou choisissez un exemple, puis Analyser (F5)."))
lbl_etat.ancrage = "bas"

bo = fen:ajouter(ui.rangee())
bo.ancrage = "haut"
bo.espacement = 2
OUTIL_BOUTON(bo, "Ouvrir…", @OUVRIR_SOURCE, "Ouvrir un fichier T-SQL (.sql, UTF-8 ou UTF-16 comme les exports de SSMS)")
c_exemple = bo:ajouter(ui.combo("Exemple…"))
pour i = 2 a #EXEMPLES
  c_exemple:ajouter(EXEMPLES[i][1])
suivant
c_exemple:selectionner(1)
c_exemple.largeurfixe = 300
c_exemple.surselection = @CHARGER_EXEMPLE
c_exemple.infobulle = "Exemples fictifs (base VENTES de démonstration), avec leur schéma"
OUTIL_BOUTON(bo, "Atlas SQL…", @ATLAS_OUVRIR, "Prendre un module et le schéma de sa base dans un projet Atlas SQL (atlas.duckdb)")
OUTIL_BOUTON(bo, "│", nul, "")
b_analyser = OUTIL_BOUTON(bo, "▶ Analyser", @ANALYSER_UI, "Analyser et optimiser le code (F5)")
OUTIL_BOUTON(bo, "│", nul, "")
OUTIL_BOUTON(bo, "Enregistrer le code…", @ENREGISTRER_OPTIMISE, "Enregistrer le code optimisé (.sql)")
OUTIL_BOUTON(bo, "Script d'index…", @ENREGISTRER_INDEX, "Enregistrer le script des index recommandés (.sql)")
OUTIL_BOUTON(bo, "Rapport…", @ENREGISTRER_RAPPORT, "Enregistrer le rapport (.md)")
OUTIL_BOUTON(bo, "│", nul, "")
OUTIL_BOUTON(bo, "Collecte SSMS…", @COLLECTE_OUVRIR, "Script à exécuter dans SSMS pour obtenir le schéma (tables, index, volumétrie)")
lbl_resume = bo:ajouter(ui.etiquette(""))
lbl_resume.poids = 1
lbl_resume.couleur = "#6B7280"
OUTIL_BOUTON(bo, "À propos", @APROPOS, "À propos de l'Optimiseur T-SQL")

sep = fen:ajouter(ui.separateur{position = 0.47})
sep.ancrage = "centre"

&& ---- gauche : code source et schéma
og = sep:ajouter(ui.onglets())
p_src = og:ajouterpage("Code source", "bordure")
ed_src = p_src:ajouter(ui.editeur{minicarte = faux, onglets = faux, numeros = "simples"})
ed_src.ancrage = "centre"
UID_SRC = ed_src:nouveau("source.sql")
ed_src:langage("sql", UID_SRC)
ed_src.surchangement = @SOURCE_MODIFIEE

p_sch = og:ajouterpage("Schéma", "bordure")
rs = p_sch:ajouter(ui.rangee())
rs.ancrage = "haut"
rs.espacement = 2
OUTIL_BOUTON(rs, "Ouvrir un DDL…", @SCHEMA_OUVRIR, "Lire un script de création (CREATE TABLE, CREATE INDEX…) ou le résultat du script de collecte")
OUTIL_BOUTON(rs, "Collecte SSMS…", @COLLECTE_OUVRIR, "Script qui produit ce DDL dans SSMS, volumétrie comprise")
OUTIL_BOUTON(rs, "Atlas SQL…", @ATLAS_OUVRIR, "Importer le schéma d'une base d'un projet Atlas SQL")
OUTIL_BOUTON(rs, "Effacer", @SCHEMA_EFFACER, "Analyser sans schéma")
lbl_schema = rs:ajouter(ui.etiquette(""))
lbl_schema.poids = 1
lbl_schema.couleur = "#6B7280"
ed_sch = p_sch:ajouter(ui.editeur{minicarte = faux, onglets = faux, numeros = "simples"})
ed_sch.ancrage = "centre"
UID_SCH = ed_sch:nouveau("schema.sql")
ed_sch:langage("sql", UID_SCH)
ed_sch.surchangement = @SCHEMA_MODIFIE

p_aide = og:ajouterpage("Aide", "bordure")
md_aide = p_aide:ajouter(ui.markdown{fichier = "GUIDE.md"})
md_aide.ancrage = "centre"

&& ---- droite : résultats
od = sep:ajouter(ui.onglets())
p_const = od:ajouterpage("Constats", "bordure")
sc = p_const:ajouter(ui.separateur{vertical = faux, position = 0.58})
sc.ancrage = "centre"
g_const = sc:ajouter(ui.grille())
g_const:ajoutercolonne{nom = "ligne", titre = "Ligne", largeur = 70, genre = "nombre"}
g_const:ajoutercolonne{nom = "gravite", titre = "Gravité", largeur = 92}
g_const:ajoutercolonne{nom = "regle", titre = "Règle", largeur = 250}
g_const:ajoutercolonne{nom = "etat", titre = "Traitement", largeur = 86}
g_const:ajoutercolonne{nom = "message", titre = "Constat", largeur = 520}
g_const:ajouterformat("gravite", "=", "⛔ critique", {texte = "#DC2626", ligneentiere = vrai})
g_const:ajouterformat("gravite", "=", "▲ majeure", {texte = "#C2410C"})
g_const:ajouterformat("etat", "=", "réécrit", {texte = "#15803D"})
g_const:ajouterformat("etat", "=", "index", {texte = "#1D4ED8"})
g_const.surselection = @CONSTAT_CHOISI
md_detail = sc:ajouter(ui.markdown("Les constats de l'analyse s'affichent ici : choisissez-en un pour voir l'explication et la réécriture."))

p_opt = od:ajouterpage("Code optimisé", "bordure")
ro = p_opt:ajouter(ui.rangee())
ro.ancrage = "haut"
ro.espacement = 2
OUTIL_BOUTON(ro, "Copier", @COPIER_OPTIMISE, "Copier le code optimisé dans le presse-papiers")
OUTIL_BOUTON(ro, "Enregistrer…", @ENREGISTRER_OPTIMISE, "Enregistrer le code optimisé (.sql)")
OUTIL_BOUTON(ro, "Reprendre comme source", @REPRENDRE_OPTIMISE, "Remplacer le code source par le code optimisé (pour l'analyser à nouveau ou le retoucher)")
lbl_opt = ro:ajouter(ui.etiquette(""))
lbl_opt.poids = 1
lbl_opt.couleur = "#6B7280"
ed_opt = p_opt:ajouter(ui.editeur{minicarte = faux, onglets = faux, numeros = "simples"})
ed_opt.ancrage = "centre"
UID_OPT = ed_opt:nouveau("optimise.sql")
ed_opt:langage("sql", UID_OPT)

p_idx = od:ajouterpage("Index", "bordure")
si_ = p_idx:ajouter(ui.separateur{vertical = faux, position = 0.42})
si_.ancrage = "centre"
g_idx = si_:ajouter(ui.grille())
g_idx:ajoutercolonne{nom = "priorite", titre = "Priorité", largeur = 86}
g_idx:ajoutercolonne{nom = "table", titre = "Table", largeur = 150}
g_idx:ajoutercolonne{nom = "cles", titre = "Clés", largeur = 220}
g_idx:ajoutercolonne{nom = "inclus", titre = "INCLUDE", largeur = 200}
g_idx:ajoutercolonne{nom = "etat", titre = "État", largeur = 190}
g_idx:ajoutercolonne{nom = "lignes", titre = "Lignes du code", largeur = 110}
g_idx:ajouterformat("priorite", "=", "Haute", {texte = "#DC2626"})
g_idx:ajouterformat("priorite", "=", "Moyenne", {texte = "#C2410C"})
g_idx.surselection = @INDEX_CHOISI
pi_ = si_:ajouter(ui.colonne())
pi_.marge = 0
ri = pi_:ajouter(ui.rangee())
ri.espacement = 2
OUTIL_BOUTON(ri, "Copier le script", @COPIER_INDEX, "Copier le script des index dans le presse-papiers")
OUTIL_BOUTON(ri, "Enregistrer…", @ENREGISTRER_INDEX, "Enregistrer le script des index (.sql)")
ed_idx = pi_:ajouter(ui.editeur{minicarte = faux, onglets = faux, numeros = "simples"})
ed_idx.poids = 1
UID_IDX = ed_idx:nouveau("index.sql")
ed_idx:langage("sql", UID_IDX)

p_rap = od:ajouterpage("Rapport", "bordure")
md_rapport = p_rap:ajouter(ui.markdown("Le rapport apparaît après l'analyse."))
md_rapport.ancrage = "centre"

p_options = od:ajouterpage("Options", "bordure")
po = p_options:ajouter(ui.panneau{disposition = "vertical", defilement = "vertical"})
po.ancrage = "centre"
po:ajouter(ui.etiquette("Réécritures appliquées au code (les autres constats restent des conseils) :"))
LIBS = {}
pour chaque o dans OPTIONS_LIBELLES
  inserer(LIBS, o[2])
suivant
c_options = po:ajouter(ui.cases(LIBS))
pour i = 1 a #OPTIONS_LIBELLES
  c_options:cocher(i, OPTS[majuscule(OPTIONS_LIBELLES[i][1])] = vrai)
suivant
c_options.surchangement = @OPTIONS_MODIFIEES
c_auto = po:ajouter(ui.cases("Analyser automatiquement pendant la saisie (après une courte pause)"))
c_auto:cocher(1, REGLAGES.auto <> faux)
c_auto.surchangement = @OPTIONS_MODIFIEES
po:ajouter(ui.etiquette(""))
po:ajouter(ui.markdown{texte = CATALOGUE_MD(), ajuster = vrai})

&& ---- état initial
si REGLAGES.schema <> nul et REGLAGES.schema <> ""
  MAJ_PROGRAMME = vrai
  ed_sch:fixertexte(REGLAGES.schema, UID_SCH, vrai)
  MAJ_PROGRAMME = faux
finsi
SCHEMA_RELIRE()
si #systeme.args >= 1
  pour chaque arg_l dans systeme.args
    si commencepar(arg_l, "--schema=") et fichier.existe(souschaine(arg_l, 10))
      MAJ_PROGRAMME = vrai
      ed_sch:fixertexte(LIRE_SQL(souschaine(arg_l, 10)), UID_SCH, vrai)
      MAJ_PROGRAMME = faux
      SCHEMA_RELIRE()
    sinonsi commencepar(arg_l, "--atlas=") et fichier.existe(souschaine(arg_l, 9))
      ATLAS_CHEMIN = souschaine(arg_l, 9)
      ATLAS_AU_DEMARRAGE = vrai
    sinonsi finitpar(minuscule(arg_l), ".sql") et fichier.existe(arg_l)
      CHARGER_SOURCE(arg_l)
    finsi
  suivant
finsi
fen.surfermeture = @FERMETURE
fen.surdepot = @DEPOT
MINUTERIE = ui.minuterie(400, @TIC)
fen:premierplan()
si ATLAS_AU_DEMARRAGE
  ATLAS_OUVRIR(nul)
finsi
ui.executer()

&& ============================================================================== outils

fonction OUTIL_BOUTON(parent, libelle, proc, aide)
  si libelle = "│"
    locale s = parent:ajouter(ui.etiquette("|"))
    s.couleur = "#9CA3AF"
    retourner s
  finsi
  locale b = parent:ajouter(ui.bouton(libelle, {plat = vrai}))
  si proc <> nul
    b.surclic = proc
  finsi
  b.infobulle = aide
retourner b

procedure STATUT_MSG(msg)
  lbl_etat.valeur = msg
retourner

fonction LIRE_REGLAGES()
  locale r = {options = OPTIONS_DEFAUT(), schema = "", auto = vrai, dossier = ""}
  essayer
    si fichier.existe(FICHIER_REGLAGES)
      locale j = dejson(fichier.lire(FICHIER_REGLAGES))
      si j <> nul
        si j.OPTIONS <> nul
          pour chaque k, v dans j.OPTIONS
            r.options[majuscule(k)] = v
          suivant
        finsi
        r.schema = j.SCHEMA ou ""
        r.auto = j.AUTO <> faux
        r.dossier = j.DOSSIER ou ""
      finsi
    finsi
  capturer e
  finessayer
retourner r

procedure ECRIRE_REGLAGES
  essayer
    REGLAGES.options = OPTS
    REGLAGES.schema = ed_sch:texte(UID_SCH)
    fichier.ecrire(FICHIER_REGLAGES, json(REGLAGES))
    fichier.proteger(FICHIER_REGLAGES)
  capturer e
  finessayer
retourner

fonction LIRE_SQL(chemin)
  && UTF-8 (avec ou sans BOM) ou UTF-16 petit-boutiste (exports de SSMS)
  locale d = fichier.lireoctets(chemin)
  locale b1 = binaire.octet(d, 1), b2 = binaire.octet(d, 2), b3 = binaire.octet(d, 3)
  si b1 = 255 et b2 = 254
    locale mots = binaire.mots(binaire.extraire(d, 3))
    locale m = {}
    pour chaque w dans mots
      si w <> 13
        inserer(m, car(w))
      finsi
    suivant
    retourner joindre(m, "")
  finsi
  locale texte = fichier.lire(chemin)
  si b1 = 239 et b2 = 187 et b3 = 191
    texte = souschaine(texte, 2)
  finsi
retourner remplacertexte(texte, car(13) + car(10), car(10))

procedure ECRIRE_SQL(chemin, texte)
  && UTF-8 avec BOM : SSMS reconnaît alors l'encodage (accents des commentaires)
  locale t = texte
  si systeme.plateforme() = "windows"
    t = remplacertexte(t, car(10), car(13) + car(10))
  finsi
  fichier.ecrire(chemin, binaire.depuisoctets({239, 187, 191}) + t)
retourner

&& ============================================================================== source

procedure CHARGER_SOURCE(chemin)
  locale contenu = ""
  essayer
    contenu = LIRE_SQL(chemin)
  capturer e
    ui.alerte("Lecture impossible : " + chemin + car(10) + chaine(e), "stop", APP_NOM)
    retourner
  finessayer
  CHEMIN_SOURCE = chemin
  TITRE_SOURCE = fichier.nom(chemin)
  REGLAGES.dossier = fichier.dossier(chemin)
  MAJ_PROGRAMME = vrai
  ed_src:fixertexte(contenu, UID_SRC, vrai)
  MAJ_PROGRAMME = faux
  og.valeur = 1
  fen.titre = APP_NOM + " — " + TITRE_SOURCE
  ANALYSER_UI(nul)
retourner

procedure OUVRIR_SOURCE(ev)
  locale p = ui.ouvrirfichier{titre = "Code T-SQL", filtre = "T-SQL|*.sql;*.txt|Tous|*.*", dossier = REGLAGES.dossier}
  fen:premierplan()
  si p <> nul
    CHARGER_SOURCE(p)
  finsi
retourner

procedure DEPOT(ev)
  si ev.texte <> nul et finitpar(minuscule(ev.texte), ".sql")
    CHARGER_SOURCE(ev.texte)
  sinonsi ev.texte <> nul et finitpar(minuscule(ev.texte), ".duckdb")
    ATLAS_CHEMIN = ev.texte
    ATLAS_OUVRIR(nul)
  finsi
retourner

procedure CHARGER_EXEMPLE(ev)
  locale i = c_exemple:selection()
  si i = nul ou i < 2
    retourner
  finsi
  locale nom = EXEMPLES[i][2]
  && le schéma de démonstration accompagne les exemples
  locale sch = fichier.joindre(DOSSIER_APP, "exemples", "schema_ventes.sql")
  si fichier.existe(sch)
    MAJ_PROGRAMME = vrai
    ed_sch:fixertexte(LIRE_SQL(sch), UID_SCH, vrai)
    MAJ_PROGRAMME = faux
    SCHEMA_RELIRE()
  finsi
  CHARGER_SOURCE(fichier.joindre(DOSSIER_APP, "exemples", nom))
  c_exemple:selectionner(1)
retourner

procedure SOURCE_MODIFIEE(ev)
  si MAJ_PROGRAMME
    retourner
  finsi
  MODIFIE_DEPUIS = horodatage()
retourner

procedure TIC(ev)
  && analyse automatique après une pause de frappe
  si MODIFIE_DEPUIS > 0 et horodatage() - MODIFIE_DEPUIS > 0.9
    MODIFIE_DEPUIS = 0
    locale src_txt = ed_src:texte(UID_SRC)
    locale sch_txt = ed_sch:texte(UID_SCH)
    si c_auto:coche(1) et #src_txt < 60000 et rogner(src_txt) <> "" et (src_txt <> DERNIER_SRC ou sch_txt <> DERNIER_SCH)
      ANALYSER_UI(nul)
    finsi
  finsi
retourner

procedure TOUCHE(ev)
  si ev.touche = 1073741886              && F5
    ANALYSER_UI(nul)
  finsi
retourner

procedure FERMETURE(ev)
  ECRIRE_REGLAGES()
retourner

&& ============================================================================== schéma

procedure SCHEMA_RELIRE
  locale ddl = ed_sch:texte(UID_SCH)
  si ddl = SCHEMA_TEXTE_ANALYSE
    retourner
  finsi
  essayer
    SCHEMA_COURANT = LIRE_SCHEMA(ddl)
  capturer e
    SCHEMA_COURANT = SCHEMA_VIDE()
    STATUT_MSG("Schéma illisible : " + chaine(e))
  finessayer
  SCHEMA_TEXTE_ANALYSE = ddl
  si SCHEMA_COURANT.nb = 0
    lbl_schema.valeur = "aucun schéma : analyse sans types ni index existants"
  sinon
    locale nl = 0
    pour chaque k, t dans SCHEMA_COURANT.tables
      si t.lignes <> nul
        nl += 1
      finsi
    suivant
    lbl_schema.valeur = SCHEMA_COURANT.nb + " table(s), " + SCHEMA_COURANT.nbindex + " index, volumétrie de " + nl + " table(s)"
  finsi
retourner

procedure SCHEMA_MODIFIE(ev)
  si MAJ_PROGRAMME
    retourner
  finsi
  MODIFIE_DEPUIS = horodatage()
retourner

procedure SCHEMA_OUVRIR(ev)
  locale p = ui.ouvrirfichier{titre = "Schéma (DDL)", filtre = "T-SQL|*.sql;*.txt|Tous|*.*", dossier = REGLAGES.dossier}
  fen:premierplan()
  si p = nul
    retourner
  finsi
  MAJ_PROGRAMME = vrai
  ed_sch:fixertexte(LIRE_SQL(p), UID_SCH, vrai)
  MAJ_PROGRAMME = faux
  og.valeur = 2
  ANALYSER_UI(nul)
retourner

procedure SCHEMA_EFFACER(ev)
  MAJ_PROGRAMME = vrai
  ed_sch:fixertexte("", UID_SCH, vrai)
  MAJ_PROGRAMME = faux
  ANALYSER_UI(nul)
retourner

&& ============================================================================== analyse

procedure ANALYSER_UI(ev)
  locale code_src = ed_src:texte(UID_SRC)
  SCHEMA_RELIRE()
  si rogner(code_src) = ""
    STATUT_MSG("Aucun code à analyser.")
    retourner
  finsi
  locale A = nul
  essayer
    A = ANALYSER(code_src, SCHEMA_COURANT, OPTS)
  capturer e
    STATUT_MSG("Analyse impossible : " + chaine(e))
    ? pileerreur()
    retourner
  finessayer
  ANALYSE_COURANTE = A
  DERNIER_SRC = code_src
  DERNIER_SCH = ed_sch:texte(UID_SCH)
  AFFICHER_ANALYSE(A)
retourner

procedure AFFICHER_ANALYSE(A)
  locale k = COMPTES(A)
  && constats
  g_const:vider()
  CONSTATS_VUS = {}
  locale diags = {}
  pour chaque c dans A.constats
    g_const:ajouterligne(c.ligne, ICONE_GRAVITE(c.gravite) + " " + c.gravite, c.regle + " " + c.titre, c.statut, c.message)
    inserer(CONSTATS_VUS, c)
    inserer(diags, {ligne = c.ligne, colonne = c.colonne, longueur = max(1, c.longueur), ;
                    genre = sisinon(c.gravite = "critique", "erreur", sisinon(c.gravite = "info", "info", "avertissement")), ;
                    message = c.regle + " " + c.titre + " : " + c.message})
  suivant
  essayer
    ed_src:diagnostics(diags, UID_SRC)
  capturer e
  finessayer
  && code optimisé
  ed_opt:fixertexte(A.optimise, UID_OPT, vrai)
  lbl_opt.valeur = A.nb_reecritures + " réécriture(s) appliquée(s)" + sisinon(A.nb_reecritures > 0 et OPTS.annoter, " — repérées par /* Rxx */", "")
  && index
  g_idx:vider()
  INDEX_VUS = {}
  pour chaque c dans A.index
    locale cles = {}
    pour chaque x dans c.cles
      inserer(cles, x.col + sisinon(x.desc, " DESC", ""))
    suivant
    locale lignes = {}
    pour chaque u dans c.usages
      inserer(lignes, chaine(u.ligne))
    suivant
    locale etat = c.statut
    si c.statut = "couvert"
      etat = "couvert par " + c.existant
    sinonsi c.statut = "étendre"
      etat = "étendre " + c.existant
    sinonsi c.statut = "temporaire"
      etat = sisinon(c.variable, "variable table", "table temporaire")
    finsi
    g_idx:ajouterligne(sisinon(c.statut = "nouveau" ou c.statut = "étendre" ou c.statut = "temporaire", c.priorite, "—"), ;
                       c.nom_table, joindre(cles, ", "), joindre(LISTE_INC(c), ", "), etat, joindre(DEDOUBLER(lignes), ", "))
    inserer(INDEX_VUS, c)
  suivant
  ed_idx:fixertexte(SCRIPT_INDEX_COMPLET(A), UID_IDX, vrai)
  && rapport
  md_rapport.valeur = RAPPORT_MD(A, TITRE_SOURCE)
  md_detail.valeur = "**" + #A.constats + " constat(s)** : " + k.reecrits + " réécrit(s), " + k.conseils + " conseil(s), " + ;
                     k.index + " recommandation(s) d'index." + car(10) + car(10) + "Choisissez un constat pour voir l'explication."
  locale nnew = 0
  pour chaque c dans A.index
    si c.statut = "nouveau" ou c.statut = "étendre"
      nnew += 1
    finsi
  suivant
  lbl_resume.valeur = "⛔ " + k.critique + "   ▲ " + k.majeure + "   ● " + k.mineure + "   ℹ " + k.info + ;
                      "   ·   " + A.nb_reecritures + " réécriture(s)   ·   " + nnew + " index"
  STATUT_MSG(TITRE_SOURCE + " : " + #A.instrs + " instructions analysées en " + chaine(arrondi(A.duree * 1000, 0)) + " ms" + ;
       sisinon(SCHEMA_COURANT.nb = 0, " — sans schéma (onglet Schéma) : types, index existants et volumétrie ignorés.", ;
               " — schéma : " + SCHEMA_COURANT.nb + " table(s)."))
retourner

procedure CONSTAT_CHOISI(ev)
  locale i = g_const:selection()
  si i = nul ou i < 1 ou i > #CONSTATS_VUS
    retourner
  finsi
  locale c = CONSTATS_VUS[i]
  locale nl = car(10)
  locale md = {"### " + ICONE_GRAVITE(c.gravite) + " " + c.regle + " — " + c.titre, "", ;
               "*Ligne " + c.ligne + " · " + c.categorie + " · gravité " + c.gravite + " · " + c.statut + ;
               sisinon(c.boucle > 0, " · dans une boucle", "") + "*", "", "**" + c.message + "**", "", c.conseil, ""}
  si c.avant <> "" ou c.apres <> ""
    inserer(md, "```sql")
    si c.avant <> ""
      inserer(md, "-- avant")
      inserer(md, c.avant)
    finsi
    inserer(md, sisinon(c.statut = "index", "-- script", sisinon(c.statut = "réécrit", "-- après", "-- proposition")))
    inserer(md, c.apres)
    inserer(md, "```")
  finsi
  md_detail.valeur = joindre(md, nl)
  essayer
    ed_src:aller(c.ligne, c.colonne, UID_SRC)
  capturer e
  finessayer
retourner

procedure INDEX_CHOISI(ev)
  locale i = g_idx:selection()
  si i = nul ou i < 1 ou i > #INDEX_VUS
    retourner
  finsi
  locale c = INDEX_VUS[i]
  && ligne de l'index dans le script complet
  locale lignes = decouper(ed_idx:texte(UID_IDX), car(10))
  pour k = 1 a #lignes
    si contient(lignes[k], "[" + c.nom + "]") ou (c.statut = "couvert" et contient(lignes[k], c.nom_table) et contient(lignes[k], c.existant))
      ed_idx:aller(max(1, k - 1), 1, UID_IDX)
      ed_idx:defilement(max(1, k - 2), UID_IDX)
      sortir
    finsi
  suivant
  si #c.usages > 0
    essayer
      ed_src:aller(c.usages[1].ligne, 1, UID_SRC)
    capturer e
    finessayer
  finsi
  STATUT_MSG(c.nom_table + " : " + LIBELLE_CLES(c) + sisinon(c.note <> "", " — " + c.note, ""))
retourner

procedure OPTIONS_MODIFIEES(ev)
  pour i = 1 a #OPTIONS_LIBELLES
    OPTS[majuscule(OPTIONS_LIBELLES[i][1])] = c_options:coche(i)
  suivant
  REGLAGES.auto = c_auto:coche(1)
  ECRIRE_REGLAGES()
  si ANALYSE_COURANTE <> nul
    ANALYSER_UI(nul)
  finsi
retourner

fonction CATALOGUE_MD()
  locale l = {"### Règles", "", "| Règle | Catégorie | Gravité | Traitement |", "|:--|:--|:--|:--|"}
  pour chaque r dans CATALOGUE().liste
    inserer(l, "| " + r.id + " " + r.titre + " | " + r.categorie + " | " + r.gravite + " | " + ;
               sisinon(r.mode = "auto", "réécriture", "conseil") + " |")
  suivant
retourner joindre(l, car(10))

&& ============================================================================== résultats

procedure COPIER_OPTIMISE(ev)
  si ANALYSE_COURANTE = nul
    retourner
  finsi
  ed_opt:pressepapiers(ed_opt:texte(UID_OPT))
  STATUT_MSG("Code optimisé copié dans le presse-papiers.")
retourner

procedure COPIER_INDEX(ev)
  ed_idx:pressepapiers(ed_idx:texte(UID_IDX))
  STATUT_MSG("Script des index copié dans le presse-papiers.")
retourner

procedure REPRENDRE_OPTIMISE(ev)
  si ANALYSE_COURANTE = nul
    retourner
  finsi
  si non ui.confirmer("Remplacer le code source par le code optimisé ?", "question")
    fen:premierplan()
    retourner
  finsi
  fen:premierplan()
  MAJ_PROGRAMME = vrai
  ed_src:fixertexte(ed_opt:texte(UID_OPT), UID_SRC)
  MAJ_PROGRAMME = faux
  og.valeur = 1
  ANALYSER_UI(nul)
retourner

fonction NOM_BASE()
  locale n = TITRE_SOURCE
  si finitpar(minuscule(n), ".sql")
    n = gauche(n, #n - 4)
  finsi
  si n = "sans titre"
    n = "code"
  finsi
retourner n

procedure ENREGISTRER_OPTIMISE(ev)
  si ANALYSE_COURANTE = nul
    ui.alerte("Analysez d'abord un code.", "information", APP_NOM)
    fen:premierplan()
    retourner
  finsi
  locale p = ui.enregistrerfichier{titre = "Code optimisé", nom = NOM_BASE() + "_optimise.sql", filtre = "SQL|*.sql", dossier = REGLAGES.dossier}
  fen:premierplan()
  si p <> nul
    ECRIRE_SQL(p, ed_opt:texte(UID_OPT))
    STATUT_MSG("Code optimisé enregistré : " + p)
  finsi
retourner

procedure ENREGISTRER_INDEX(ev)
  si ANALYSE_COURANTE = nul
    ui.alerte("Analysez d'abord un code.", "information", APP_NOM)
    fen:premierplan()
    retourner
  finsi
  locale p = ui.enregistrerfichier{titre = "Script des index", nom = NOM_BASE() + "_index.sql", filtre = "SQL|*.sql", dossier = REGLAGES.dossier}
  fen:premierplan()
  si p <> nul
    ECRIRE_SQL(p, ed_idx:texte(UID_IDX))
    STATUT_MSG("Script des index enregistré : " + p)
  finsi
retourner

procedure ENREGISTRER_RAPPORT(ev)
  si ANALYSE_COURANTE = nul
    ui.alerte("Analysez d'abord un code.", "information", APP_NOM)
    fen:premierplan()
    retourner
  finsi
  locale p = ui.enregistrerfichier{titre = "Rapport", nom = NOM_BASE() + "_rapport.md", filtre = "Markdown|*.md", dossier = REGLAGES.dossier}
  fen:premierplan()
  si p <> nul
    locale nl = car(10)
    locale md = RAPPORT_MD(ANALYSE_COURANTE, TITRE_SOURCE) + nl + nl + "## Code optimisé" + nl + nl + "```sql" + nl + ;
                ANALYSE_COURANTE.optimise + nl + "```" + nl + nl + "## Script des index" + nl + nl + "```sql" + nl + ;
                SCRIPT_INDEX_COMPLET(ANALYSE_COURANTE) + nl + "```" + nl
    fichier.ecrire(p, md)
    STATUT_MSG("Rapport enregistré : " + p)
  finsi
retourner

&& ============================================================================== collecte SSMS

procedure COLLECTE_OUVRIR(ev)
  globale col_fen, col_ed, col_uid, col_cases
  col_fen = ui.fenetre{titre = "Script de collecte du schéma (SSMS)", largeur = 980, hauteur = 700, disposition = "bordure", ;
                       parent = fen, densite = "compacte"}
  locale haut = col_fen:ajouter(ui.colonne())
  haut.ancrage = "haut"
  haut:ajouter(ui.markdown{texte = "Exécuter ce script **dans la base concernée** (SSMS, lecture seule du catalogue), " + ;
    "copier toute la colonne du résultat, puis la coller dans l'onglet **Schéma**. Il produit les `CREATE TABLE`, " + ;
    "les `CREATE INDEX` existants, le nombre de lignes (`-- @lignes`) et les valeurs distinctes des colonnes " + ;
    "statistiques (`-- @distincts`). SQL Server 2017 ou plus récent (STRING_AGG).", ajuster = vrai})
  col_cases = haut:ajouter(ui.cases("Seulement les tables utilisées par le code analysé"))
  col_cases:cocher(1, ANALYSE_COURANTE <> nul)
  col_cases.surchangement = @COLLECTE_REMPLIR
  locale bas = col_fen:ajouter(ui.rangee())
  bas.ancrage = "bas"
  OUTIL_BOUTON(bas, "Copier", @COLLECTE_COPIER, "Copier le script")
  OUTIL_BOUTON(bas, "Enregistrer…", @COLLECTE_ENREGISTRER, "Enregistrer le script (.sql)")
  locale vide_ = bas:ajouter(ui.etiquette(""))
  vide_.poids = 1
  OUTIL_BOUTON(bas, "Fermer", @COLLECTE_FERMER, "")
  col_ed = col_fen:ajouter(ui.editeur{minicarte = faux, onglets = faux, numeros = "simples"})
  col_ed.ancrage = "centre"
  col_uid = col_ed:nouveau("collecte.sql")
  col_ed:langage("sql", col_uid)
  COLLECTE_REMPLIR(nul)
  col_fen:premierplan()
retourner

fonction TABLES_DU_CODE()
  locale r = {}
  locale vu = {}
  si ANALYSE_COURANTE = nul
    retourner r
  finsi
  pour chaque ins dans ANALYSE_COURANTE.instrs
    pour chaque bq dans ins.blocs ou {}
      pour chaque s dans bq.sources
        si s.genre = "table" et #s.parties > 0
          locale nm = s.parties[#s.parties]
          si vu[majuscule(nm)] = nul
            vu[majuscule(nm)] = vrai
            inserer(r, nm)
          finsi
        finsi
      suivant
    suivant
  suivant
retourner r

procedure COLLECTE_REMPLIR(ev)
  locale tables = nul
  si col_cases:coche(1)
    tables = TABLES_DU_CODE()
  finsi
  col_ed:fixertexte(SCRIPT_COLLECTE(tables), col_uid, vrai)
retourner

procedure COLLECTE_COPIER(ev)
  col_ed:pressepapiers(col_ed:texte(col_uid))
retourner

procedure COLLECTE_ENREGISTRER(ev)
  locale p = ui.enregistrerfichier{titre = "Script de collecte", nom = "collecte_schema.sql", filtre = "SQL|*.sql", dossier = REGLAGES.dossier}
  col_fen:premierplan()
  si p <> nul
    ECRIRE_SQL(p, col_ed:texte(col_uid))
  finsi
retourner

procedure COLLECTE_FERMER(ev)
  col_fen:fermer()
  fen:premierplan()
retourner

&& ============================================================================== Atlas SQL

procedure ATLAS_OUVRIR(ev)
  globale atl_fen, atl_bases, atl_filtre, atl_grille, atl_info
  si ATLAS_CHEMIN = "" ou non fichier.existe(ATLAS_CHEMIN)
    locale p = ui.ouvrirfichier{titre = "Entrepôt d'un projet Atlas SQL (atlas.duckdb)", filtre = "Atlas SQL|atlas.duckdb;*.duckdb|Tous|*.*", ;
                                dossier = REGLAGES.dossier}
    fen:premierplan()
    si p = nul
      retourner
    finsi
    ATLAS_CHEMIN = p
  finsi
  locale err = ATLAS_ATTACHER(ATLAS_CHEMIN)
  si err <> ""
    ui.alerte("Impossible d'ouvrir " + ATLAS_CHEMIN + car(10) + car(10) + err + car(10) + car(10) + ;
              "Atlas SQL est peut-être ouvert sur ce projet : fermez-le, puis recommencez.", "stop", APP_NOM)
    fen:premierplan()
    ATLAS_CHEMIN = ""
    retourner
  finsi
  atl_fen = ui.fenetre{titre = "Atlas SQL — " + fichier.nom(fichier.dossier(ATLAS_CHEMIN)), largeur = 1000, hauteur = 660, ;
                       disposition = "bordure", parent = fen, densite = "compacte"}
  locale haut = atl_fen:ajouter(ui.rangee())
  haut.ancrage = "haut"
  haut.espacement = 4
  haut:ajouter(ui.etiquette("Base"))
  atl_bases = haut:ajouter(ui.combo("Toutes"))
  atl_bases.largeurfixe = 300
  ATLAS_BASES_L = {}
  essayer
    pour chaque b dans ATLAS_BASES()
      atl_bases:ajouter(b.serveur + " › " + b.base + "  (" + b.n + " tables)")
      inserer(ATLAS_BASES_L, b)
    suivant
  capturer e
  finessayer
  atl_bases:selectionner(1)
  atl_bases.surselection = @ATLAS_REMPLIR
  haut:ajouter(ui.etiquette("Filtre"))
  atl_filtre = haut:ajouter(ui.saisie{indication = "nom du module"})
  atl_filtre.poids = 1
  atl_filtre.surchangement = @ATLAS_REMPLIR
  OUTIL_BOUTON(haut, "Importer le schéma", @ATLAS_SCHEMA, "Importer seulement le schéma de la base choisie")
  locale bas = atl_fen:ajouter(ui.rangee())
  bas.ancrage = "bas"
  atl_info = bas:ajouter(ui.etiquette("Double-clic : ouvrir le module et importer le schéma de sa base."))
  atl_info.poids = 1
  OUTIL_BOUTON(bas, "Ouvrir le module", @ATLAS_PRENDRE, "Ouvrir le module choisi (et le schéma de sa base)")
  OUTIL_BOUTON(bas, "Fermer", @ATLAS_FERMER, "")
  atl_grille = atl_fen:ajouter(ui.grille())
  atl_grille.ancrage = "centre"
  atl_grille:ajoutercolonne{nom = "serveur", titre = "Serveur", largeur = 120}
  atl_grille:ajoutercolonne{nom = "base", titre = "Base", largeur = 120}
  atl_grille:ajoutercolonne{nom = "objet", titre = "Module", largeur = 330}
  atl_grille:ajoutercolonne{nom = "genre", titre = "Genre", largeur = 110}
  atl_grille:ajoutercolonne{nom = "taille", titre = "Caractères", largeur = 90, genre = "nombre"}
  atl_grille.surdoubleclic = @ATLAS_PRENDRE
  ATLAS_REMPLIR(nul)
  atl_fen:premierplan()
retourner

procedure ATLAS_REMPLIR(ev)
  locale ib = atl_bases:selection()
  locale b = nul
  si ib <> nul et ib >= 2
    b = ATLAS_BASES_L[ib - 1]
  finsi
  locale f = minuscule(atl_filtre.valeur ou "")
  atl_grille:vider()
  ATLAS_LISTE = {}
  locale tout = {}
  essayer
    tout = ATLAS_MODULES()
  capturer e
    atl_info.valeur = "Lecture impossible : " + chaine(e)
  finessayer
  pour chaque m dans tout
    si (b = nul ou (m.serveur = b.serveur et m.base = b.base)) et (f = "" ou contient(minuscule(m.sch + "." + m.nom), f))
      atl_grille:ajouterligne(m.serveur, m.base, m.sch + "." + m.nom, minuscule(m.genre), m.taille)
      inserer(ATLAS_LISTE, m)
    finsi
  suivant
  atl_info.valeur = #ATLAS_LISTE + " module(s). Double-clic : ouvrir le module et importer le schéma de sa base."
retourner

procedure ATLAS_IMPORTER(serveur, base_atlas)
  locale ddl = ATLAS_DDL(serveur, base_atlas)
  MAJ_PROGRAMME = vrai
  ed_sch:fixertexte(ddl, UID_SCH, vrai)
  MAJ_PROGRAMME = faux
  SCHEMA_RELIRE()
retourner

procedure ATLAS_SCHEMA(ev)
  locale ib = atl_bases:selection()
  si ib = nul ou ib < 2
    ui.alerte("Choisissez une base.", "information", APP_NOM)
    atl_fen:premierplan()
    retourner
  finsi
  locale b = ATLAS_BASES_L[ib - 1]
  ATLAS_IMPORTER(b.serveur, b.base)
  atl_info.valeur = "Schéma de " + b.serveur + " › " + b.base + " importé : " + SCHEMA_COURANT.nb + " table(s)."
  og.valeur = 2
retourner

procedure ATLAS_PRENDRE(ev)
  locale i = atl_grille:selection()
  si i = nul ou i < 1 ou i > #ATLAS_LISTE
    retourner
  finsi
  locale m = ATLAS_LISTE[i]
  locale def = ATLAS_DEFINITION(m.id)
  si def = nul
    retourner
  finsi
  ATLAS_IMPORTER(m.serveur, m.base)
  CHEMIN_SOURCE = ""
  TITRE_SOURCE = m.sch + "." + m.nom
  MAJ_PROGRAMME = vrai
  ed_src:fixertexte(remplacertexte(def, car(13) + car(10), car(10)), UID_SRC, vrai)
  MAJ_PROGRAMME = faux
  fen.titre = APP_NOM + " — " + TITRE_SOURCE + " (" + m.serveur + " › " + m.base + ")"
  ATLAS_FERMER(nul)
  og.valeur = 1
  ANALYSER_UI(nul)
retourner

procedure ATLAS_FERMER(ev)
  atl_fen:fermer()
  fen:premierplan()
retourner

&& ============================================================================== à propos

procedure APROPOS(ev)
  ui.alerte(APP_NOM + " " + APP_VERSION + " (Atlas SQL)" + car(10) + car(10) + ;
            "Analyse un code T-SQL (procédure, fonction, déclencheur, vue, script), le réécrit pour de meilleurs " + ;
            "temps de réponse et recommande" + car(10) + "les index à créer." + car(10) + car(10) + ;
            #CATALOGUE().liste + " règles · analyse locale, aucun accès au serveur." + car(10) + car(10) + ;            
            "Tous droits réservés 2026 - Jean-Marc QUÉRÉ" + car(10) +
            "⛶ https://sonaliwan.fr  ✉ metalab(at)sonaliwan.fr" + car(10) +
            "SIRET 13033319800013", "information", "À propos")
  fen:premierplan()
retourner
