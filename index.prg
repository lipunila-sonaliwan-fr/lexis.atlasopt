&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : recommandations d'index.
&&
&& Pour chaque requête et chaque table lue :
&&   - colonnes d'égalité (=, IN, IS NULL, jointures)   -> début de la clé, dans un ordre
&&     commun à toute la table (les plus utilisées d'abord) pour que les index se partagent ;
&&   - première colonne de plage (<, >, BETWEEN, LIKE 'abc%') -> fin de la clé ;
&&   - à défaut de plage : colonnes de l'ORDER BY (ou du GROUP BY) -> tri évité ;
&&   - autres colonnes lues -> INCLUDE (index couvrant : pas de recherche de clé).
&& Les candidats d'une même table sont fusionnés quand les clés de l'un sont le début
&& de celles de l'autre, puis comparés aux index existants (couvert, à étendre, nouveau).

procedure INDEX_RECOMMANDES(A)
  locale cands = {}
  pour chaque ins dans A.instrs
    pour chaque BL dans ins.blocs
      si contient({"SELECT", "UPDATE", "DELETE", "MERGE"}, BL.genre)
        pour chaque s dans BL.sources
          si s.genre = "table" ou s.genre = "temp" ou s.genre = "variable"
            CANDIDATS_SOURCE(A, ins, BL, s, cands)
          finsi
        suivant
      finsi
    suivant
  suivant
  && ordre commun des colonnes d'égalité, par table
  locale freq = {}
  pour chaque c dans cands
    si freq[c.cle] = nul
      freq[c.cle] = {}
    finsi
    pour chaque col dans c.eq
      locale k = majuscule(col)
      freq[c.cle][k] = (freq[c.cle][k] ou 0) + c.poids
    suivant
  suivant
  pour chaque c dans cands
    ORDONNER_EGALITES(c, freq[c.cle])
    c.cles = {}
    locale vu = {}
    pour chaque col dans c.eq
      si vu[majuscule(col)] = nul
        vu[majuscule(col)] = vrai
        inserer(c.cles, {col = col, desc = faux})
      finsi
    suivant
    pour chaque x dans c.queue
      si vu[majuscule(x.col)] = nul
        vu[majuscule(x.col)] = vrai
        inserer(c.cles, x)
      finsi
    suivant
    locale inc = {}
    pour chaque k, col dans c.inc
      si vu[k] = nul
        inc[k] = col
      finsi
    suivant
    c.inc = inc
  suivant
  && fusion par table
  trier(cands, @CMP_CANDIDAT)
  locale fusion = {}
  pour chaque c dans cands
    locale m = nul
    pour chaque x dans fusion
      si x.cle = c.cle et PREFIXE_CLES(c.cles, x.cles)
        m = x
        sortir
      finsi
    suivant
    si m = nul
      c.usages = {c.usage}
      inserer(fusion, c)
    sinon
      pour chaque k, col dans c.inc
        si non DANS_CLES(m.cles, k)
          m.inc[k] = col
        finsi
      suivant
      m.etoile = m.etoile ou c.etoile
      m.poids += c.poids
      inserer(m.usages, c.usage)
      pour chaque k, v dans c.eqlit
        m.eqlit[k] = v
      suivant
    finsi
  suivant
  && index existants, priorité, nom, script
  locale noms = {}
  pour chaque c dans fusion
    EVALUER_CANDIDAT(A, c, noms)
  suivant
  trier(fusion, @CMP_PRIORITE)
  A.index = fusion
  && index existants redondants (tables utilisées)
  A.redondants = {}
  locale vues = {}
  pour chaque ins dans A.instrs
    pour chaque BL dans ins.blocs
      pour chaque s dans BL.sources
        si s.table <> nul et vues[s.table] = nul
          vues[s.table] = vrai
          REDONDANTS(A, s.table, ins, s.i1)
        finsi
      suivant
    suivant
  suivant
  && constats d'index
  pour chaque c dans fusion
    si c.statut = "nouveau" ou c.statut = "étendre"
      locale u = c.usages[1]
      locale k = CONSTAT(A, sisinon(c.temp, "R44", "R43"), u.ins, u.i, ;
                         c.nom_table + " : " + sisinon(c.statut = "étendre", "étendre " + c.existant + " → ", "") + ;
                         LIBELLE_CLES(c) + " (priorité " + minuscule(c.priorite) + ").")
      k.apres = c.script
      k.statut = "index"
      c.constat = k
    finsi
  suivant
  trier(A.constats, @CMP_CONSTAT)
retourner

fonction CMP_CANDIDAT(a, b)
  si a.cle <> b.cle
    retourner a.cle < b.cle
  finsi
  si #a.cles <> #b.cles
    retourner #a.cles > #b.cles
  finsi
retourner a.poids > b.poids

fonction CMP_PRIORITE(a, b)
  locale ra = RANG_STATUT(a.statut), rb = RANG_STATUT(b.statut)
  si ra <> rb
    retourner ra < rb
  finsi
  si a.score <> b.score
    retourner a.score > b.score
  finsi
retourner a.cle < b.cle

fonction RANG_STATUT(s)
  faire cas
  cas s = "nouveau"
    retourner 1
  cas s = "étendre"
    retourner 2
  cas s = "temporaire"
    retourner 3
  cas s = "couvert"
    retourner 5
  fincas
retourner 4

fonction PREFIXE_CLES(a, b)
  && les clés a sont le début des clés b
  si #a > #b
    retourner faux
  finsi
  pour i = 1 a #a
    si majuscule(a[i].col) <> majuscule(b[i].col) ou a[i].desc <> b[i].desc
      retourner faux
    finsi
  suivant
retourner vrai

fonction DANS_CLES(cles, k)
  pour chaque x dans cles
    si majuscule(x.col) = k
      retourner vrai
    finsi
  suivant
retourner faux

procedure ORDONNER_EGALITES(c, fr)
  locale l = {}
  pour chaque col dans c.eq
    inserer(l, {col = col, f = fr[majuscule(col)] ou 0, d = 0})
    si c.table <> nul
      locale cc = COLONNE(c.table, col)
      si cc <> nul et cc.distincts <> nul
        l[#l].d = cc.distincts
      finsi
    finsi
  suivant
  trier(l, @CMP_EGALITE)
  c.eq = {}
  pour chaque x dans l
    inserer(c.eq, x.col)
  suivant
retourner

fonction CMP_EGALITE(a, b)
  si a.f <> b.f
    retourner a.f > b.f
  finsi
  si a.d <> b.d
    retourner a.d > b.d
  finsi
retourner majuscule(a.col) < majuscule(b.col)

&&
&& Candidats d'une source
&&

procedure CANDIDATS_SOURCE(A, ins, BL, s, cands)
  locale TK = ins.toks
  locale eqW = {}, eqJ = {}, rng = nul, eqlit = {}
  locale partenaires = {}           && jointures : colonnes de s par source partenaire
  pour chaque t dans ins.preds
    si t.bloc <> BL ou t.ou ou t.fusionne
      boucler
    finsi
    locale cl = CLASSER_TERME(ins, BL, s, t)
    si cl = nul
      boucler
    finsi
    si cl.classe = "eq"
      si cl.jointure
        AJOUTER_UNIQUE(eqJ, cl.col)
        locale kp = majuscule(QUALIFIANT(cl.partenaire))
        si partenaires[kp] = nul
          partenaires[kp] = {src = cl.partenaire, cols = {}, cols_p = {}}
        finsi
        AJOUTER_UNIQUE(partenaires[kp].cols, cl.col)
        AJOUTER_UNIQUE(partenaires[kp].cols_p, cl.col_p)
      sinon
        AJOUTER_UNIQUE(eqW, cl.col)
        si cl.lit <> nul
          eqlit[majuscule(cl.col)] = cl.lit
        finsi
      finsi
    sinonsi cl.classe = "range" et rng = nul et non cl.jointure
      rng = cl.col
    finsi
  suivant
  && ORDER BY / GROUP BY propres à cette source
  locale ord = LISTE_TRI(ins, BL, s, "ORDER")
  locale grp = LISTE_TRI(ins, BL, s, "GROUP")
  && colonnes lues
  locale inc = {}
  pour chaque k, u dans s.cols
    inserer_cle(inc, k, u.nom)
  suivant
  si s.ecrite
    inc = {}
  finsi
  locale poids = 1
  si ins.boucle > 0
    poids = poids * 4
  finsi
  si ins.module.genre = "TRIGGER"
    poids = poids * 2
  finsi
  locale modele = {src = s, table = s.table, cle = CLE_SOURCE(s), nom_table = NOM_SOURCE(s), temp = s.genre <> "table", ;
                 variable = s.genre = "variable", inc = inc, etoile = s.etoile, eqlit = eqlit, poids = poids, ;
                 usage = {ins = ins, i = s.i1, ligne = TK[s.i1].l, module = ins.module.nom, boucle = ins.boucle > 0, ;
                          genre = BL.genre}}
  locale fait = faux
  locale filtre_propre = #eqW > 0 ou rng <> nul
  && égalités qui contiennent toute la clé d'un index unique : au plus une ligne, pas de tri à éviter
  locale unique = faux
  si s.table <> nul
    pour chaque x dans s.table.index
      si (x.unique ou x.pk) et #x.cles > 0 et x.filtre = ""
        locale tout = vrai
        pour chaque k dans x.cles
          si non DANS_LISTE(eqW, majuscule(k.col))
            tout = faux
          finsi
        suivant
        si tout
          unique = vrai
        finsi
      finsi
    suivant
  finsi
  si filtre_propre
    locale queue = {}
    si unique
      queue = {}
    sinonsi rng <> nul
      inserer(queue, {col = rng, desc = faux})
    sinonsi #ord > 0 et BL.genre = "SELECT"
      queue = ord
    sinonsi #grp > 0 et BL.genre = "SELECT"
      queue = grp
    finsi
    inserer(cands, CANDIDAT(modele, eqW, queue, "filtre"))
    fait = vrai
  sinonsi BL.top et #ord > 0 et #eqJ = 0
    inserer(cands, CANDIDAT(modele, {}, ord, "tri"))
    fait = vrai
  finsi
  && jointures : un candidat par table partenaire (recherche à chaque ligne de la table pilote)
  locale cle_propre = {}
  si s.table <> nul
    cle_propre = CLES_CLUSTER(s.table)
  finsi
  pour chaque kp, pa dans partenaires
    locale inutile = faux
    && la jointure se fait déjà sur la clé du cluster de s
    si #cle_propre > 0 et DANS_LISTE(pa.cols, cle_propre[1])
      inutile = vrai
    finsi
    && s a son propre filtre et rejoint la clé primaire du partenaire : s est la table pilote
    si filtre_propre et pa.src.table <> nul
      locale ckp = CLES_CLUSTER(pa.src.table)
      si #ckp > 0 et DANS_LISTE(pa.cols_p, ckp[1])
        inutile = vrai
      finsi
    finsi
    si non inutile
      locale eq2 = copier(pa.cols)
      pour chaque col dans eqW
        AJOUTER_UNIQUE(eq2, col)
      suivant
      locale queue = {}
      si rng <> nul
        inserer(queue, {col = rng, desc = faux})
      finsi
      inserer(cands, CANDIDAT(modele, eq2, queue, "jointure"))
      fait = vrai
    finsi
  suivant
  && grande agrégation sans filtre : columnstore
  si non fait et BL.clauses.GROUP <> nul et s.table <> nul et s.table.lignes <> nul et s.table.lignes >= 1000000
    si A.regles_vues["R41:" + CLE_SOURCE(s)] = nul
      A.regles_vues["R41:" + CLE_SOURCE(s)] = vrai
      CONSTAT(A, "R41", ins, BL.clauses.GROUP.i, "Regroupement sur " + NOM_SOURCE(s) + " (" + FORMAT_LIGNES(s.table.lignes) + " lignes) sans filtre sélectif.")
    finsi
  finsi
retourner

fonction CANDIDAT(modele, eq, queue, nature)
  locale c = copier(modele)
  c.eq = copier(eq)
  c.queue = copier(queue)
  c.inc = copier(modele.inc)
  c.eqlit = copier(modele.eqlit)
  c.nature = nature
retourner c

procedure inserer_cle(t, k, v)
  t[k] = v
retourner

procedure AJOUTER_UNIQUE(l, col)
  pour chaque x dans l
    si majuscule(x) = majuscule(col)
      retourner
    finsi
  suivant
  inserer(l, col)
retourner

fonction CLE_SOURCE(s)
  si s.table <> nul
    retourner majuscule(s.table.sch + "." + s.table.nom)
  finsi
  si #s.parties >= 2
    retourner majuscule(s.parties[#s.parties - 1] + "." + s.parties[#s.parties])
  finsi
  si s.genre = "table"
    retourner majuscule("dbo." + s.nom)
  finsi
retourner majuscule(s.nom)

fonction NOM_SOURCE(s)
  si s.table <> nul
    si s.table.temp
      retourner s.table.nom
    finsi
    retourner s.table.sch + "." + s.table.nom
  finsi
  si #s.parties >= 2
    retourner s.parties[#s.parties - 1] + "." + s.parties[#s.parties]
  finsi
  si s.genre = "table"
    retourner "dbo." + s.nom
  finsi
retourner s.nom

fonction CLASSER_TERME(ins, BL, s, t)
  && {col, classe (eq, range), jointure, lit} pour la source s, ou nul
  si t.sarg <> nul
    si t.sarg.src = s et (t.sarg.classe = "eq" ou t.sarg.classe = "range")
      retourner {col = t.sarg.col, classe = t.sarg.classe, jointure = faux, lit = nul}
    finsi
    si t.sarg.src = s et t.sarg.classe = "like"
      retourner {col = t.sarg.col, classe = "range", jointure = faux, lit = nul}
    finsi
    retourner nul
  finsi
  si t.g = nul ou t.dr = nul
    retourner nul
  finsi
  locale moi = nul, autre = nul, op = t.op
  si t.g.genre = "col" et t.g.src = s
    moi = t.g
    autre = t.dr
  sinonsi t.genre = "CMP" et t.dr.genre = "col" et t.dr.src = s
    moi = t.dr
    autre = t.g
    op = MIROIR(op)
  sinon
    retourner nul
  finsi
  locale jointure = faux
  si autre.genre = "col"
    si autre.src = s
      retourner nul                   && a.x = a.y
    finsi
    jointure = autre.src <> nul et autre.src.bloc = BL
  sinonsi autre.genre <> "const" et autre.genre <> "sous"
    retourner nul
  finsi
  locale TK = ins.toks
  locale lit = nul
  si autre.genre = "const" et autre.d = autre.f et (TK[autre.d].k = "S" ou TK[autre.d].k = "N")
    lit = TK[autre.d].o
  finsi
  faire cas
  cas t.genre = "CMP" et op = "="
    retourner {col = moi.col, classe = "eq", jointure = jointure, lit = lit, ;
               partenaire = sisinon(jointure, autre.src, nul), col_p = sisinon(jointure, majuscule(autre.col ou ""), nul)}
  cas t.genre = "CMP" et contient({"<", ">", "<=", ">=", "!<", "!>"}, op)
    retourner {col = moi.col, classe = "range", jointure = jointure, lit = nul}
  cas t.genre = "IN" ou t.genre = "ISNULL"
    retourner {col = moi.col, classe = "eq", jointure = faux, lit = sisinon(t.genre = "ISNULL", "NULL", nul)}
  cas t.genre = "BETWEEN"
    retourner {col = moi.col, classe = "range", jointure = faux, lit = nul}
  cas t.genre = "LIKE" et autre.genre = "const" et autre.d <= autre.f et TK[autre.d].k = "S"
    locale contenu = CONTENU_LITTERAL(TK[autre.d].o)
    si non commencepar(contenu, "%") et non commencepar(contenu, "_") et non commencepar(contenu, "[")
      retourner {col = moi.col, classe = "range", jointure = faux, lit = nul}
    finsi
  fincas
retourner nul

fonction LISTE_TRI(ins, BL, s, clause)
  && colonnes de l'ORDER BY / GROUP BY si elles sont toutes des colonnes de s
  locale c = BL.clauses[clause]
  locale r = {}
  si c = nul
    retourner r
  finsi
  locale TK = ins.toks
  locale d = c.d
  locale dp = 0
  pour i = c.d a c.f + 1
    locale fin_elem = i > c.f
    si non fin_elem
      si TK[i].o = "("
        dp += 1
      sinonsi TK[i].o = ")"
        dp -= 1
      finsi
      fin_elem = TK[i].o = "," et dp = 0
    finsi
    si fin_elem
      && élément d .. i-1 : colonne [ASC|DESC]
      locale f = i - 1
      locale desc = faux
      si f >= d et (TK[f].u = "DESC" ou TK[f].u = "ASC")
        desc = TK[f].u = "DESC"
        f -= 1
      finsi
      locale ref = ins.refs[d]
      si ref = nul ou ref.f <> f ou ref.src <> s
        retourner {}
      finsi
      inserer(r, {col = ref.col, desc = desc})
      d = i + 1
    finsi
  suivant
retourner r

&&
&& Évaluation d'un candidat fusionné
&&

procedure EVALUER_CANDIDAT(A, c, noms)
  locale t = c.table
  c.statut = "nouveau"
  c.existant = ""
  c.manquantes = {}
  c.note = ""
  && colonnes incluses : pas d'index couvrant avec SELECT *, ni avec trop de colonnes
  locale nb_inc = nbelements(c.inc)
  si c.etoile
    c.inc = {}
    c.note = "SELECT * : index non couvrant (recherches de clé) ; lister les colonnes pour le rendre couvrant."
  sinonsi nb_inc > 10
    c.inc = {}
    c.note = nb_inc + " colonnes lues : INCLUDE abandonné (index trop large), recherches de clé conservées."
  finsi
  && colonnes inconnues du schéma
  si t <> nul et #t.ordre > 0
    pour chaque x dans c.cles
      si COLONNE(t, x.col) = nul
        c.note = c.note + sisinon(c.note = "", "", " ") + "Colonne " + x.col + " absente du schéma."
      finsi
    suivant
    && noms exacts des colonnes (casse du schéma)
    pour chaque x dans c.cles
      locale cc = COLONNE(t, x.col)
      si cc <> nul
        x.col = cc.nom
      finsi
    suivant
    locale inc2 = {}
    pour chaque k, v dans c.inc
      locale cc = COLONNE(t, k)
      si cc <> nul
        inc2[k] = cc.nom
      finsi
    suivant
    c.inc = inc2
  finsi
  && clés du cluster : déjà présentes dans tout index non cluster
  si t <> nul
    locale ck = ENSEMBLE(CLES_CLUSTER(t))
    locale inc3 = {}
    pour chaque k, v dans c.inc
      si ck[k] = nul
        inc3[k] = v
      finsi
    suivant
    c.inc = inc3
  finsi
  && comparaison aux index existants
  si t <> nul
    pour chaque x dans t.index
      si #x.cles = 0
        boucler
      finsi
      locale r = COUVERTURE(c, x, t)
      si r = "couvert"
        c.statut = "couvert"
        c.existant = x.nom
        sortir
      sinonsi r = "étendre" et c.statut <> "couvert"
        c.statut = "étendre"
        c.existant = x.nom
        c.index_existant = x
      finsi
    suivant
  finsi
  si c.statut = "étendre"
    && colonnes à ajouter à l'INCLUDE de l'index existant
    locale x = c.index_existant
    pour chaque k, col dans c.inc
      si non DANS_CLES(x.cles, k) et non DANS_LISTE(x.inclus, k) et non x.cluster
        inserer(c.manquantes, col)
      finsi
    suivant
    si #c.manquantes = 0
      c.statut = "couvert"
    finsi
  finsi
  si c.temp et c.statut = "nouveau"
    c.statut = "temporaire"
  finsi
  && petite table
  si t <> nul et t.lignes <> nul et t.lignes < 1000 et (c.statut = "nouveau" ou c.statut = "étendre")
    c.statut = "inutile"
    c.note = "Table de " + t.lignes + " lignes : un parcours suffit."
  finsi
  && score et priorité
  locale facteur = 1
  si t <> nul et t.lignes <> nul et t.lignes > 0
    facteur = max(0.3, min(3, log(t.lignes, 10) - 2))
  finsi
  locale neq = #c.eq
  c.score = arrondi(c.poids * (1 + 0.5 * neq) * facteur, 2)
  si c.score >= 6
    c.priorite = "Haute"
  sinonsi c.score >= 3
    c.priorite = "Moyenne"
  sinon
    c.priorite = "Basse"
  finsi
  && nom de l'index
  locale modele = "IX_" + NOM_TABLE_SEUL(c) + "_"
  locale m = {}
  pour chaque x dans c.cles
    inserer(m, remplacertexte(x.col, " ", ""))
  suivant
  locale nom = gauche(modele + joindre(m, "_"), 110)
  locale n2 = nom
  locale k = 2
  tantque noms[majuscule(n2)] <> nul ou (t <> nul et INDEX_NOMME(t, n2))
    n2 = nom + "_" + k
    k += 1
  fintantque
  noms[majuscule(n2)] = vrai
  c.nom = n2
  c.script = SCRIPT_INDEX(A, c)
retourner

fonction NOM_TABLE_SEUL(c)
  locale n = c.nom_table
  locale p = decouper(n, ".")
  n = p[#p]
retourner remplacertexte(remplacertexte(n, "#", ""), "@", "")

fonction INDEX_NOMME(t, nom)
  pour chaque x dans t.index
    si majuscule(x.nom) = majuscule(nom)
      retourner vrai
    finsi
  suivant
retourner faux

fonction DANS_LISTE(l, k)
  pour chaque x dans l
    si majuscule(x) = k
      retourner vrai
    finsi
  suivant
retourner faux

fonction COUVERTURE(c, x, t)
  && "couvert", "étendre" (mêmes clés de tête, INCLUDE incomplet) ou ""
  locale ne = #c.eq
  locale xk = {}
  pour chaque k dans x.cles
    inserer(xk, majuscule(k.col))
  suivant
  si #xk < ne
    retourner ""
  finsi
  && égalités : mêmes colonnes en tête, dans n'importe quel ordre
  locale tete = {}
  pour i = 1 a ne
    tete[xk[i]] = vrai
  suivant
  pour chaque col dans c.eq
    si tete[majuscule(col)] = nul
      retourner ""
    finsi
  suivant
  && suite : dans l'ordre (le sens d'un tri peut être inversé en entier)
  locale suite_ok = vrai
  pour i = ne + 1 a #c.cles
    si i > #xk ou xk[i] <> majuscule(c.cles[i].col)
      suite_ok = faux
    finsi
  suivant
  si non suite_ok
    && les égalités seules suffisent si elles ramènent peu de lignes (densité connue)
    si ne = 0 ou t.lignes = nul
      retourner ""
    finsi
    locale dist = 1
    pour chaque col dans c.eq
      locale cc = COLONNE(t, col)
      si cc = nul ou cc.distincts = nul
        retourner ""
      finsi
      dist = dist * max(1, cc.distincts)
    suivant
    si t.lignes / dist > 200
      retourner ""
    finsi
  finsi
  && colonnes lues
  si x.cluster
    retourner "couvert"
  finsi
  locale dispo = {}
  pour chaque k dans xk
    dispo[k] = vrai
  suivant
  pour chaque k dans x.inclus
    dispo[majuscule(k)] = vrai
  suivant
  pour chaque k dans CLES_CLUSTER(t)
    dispo[k] = vrai
  suivant
  pour chaque k, col dans c.inc
    si dispo[k] = nul
      retourner "étendre"
    finsi
  suivant
retourner "couvert"

procedure REDONDANTS(A, t, ins, i)
  pour chaque x1 dans t.index
    si x1.cluster ou x1.unique ou #x1.cles = 0 ou x1.filtre <> ""
      boucler
    finsi
    pour chaque x2 dans t.index
      si x2 = x1 ou #x2.cles <= #x1.cles ou #x2.cles = 0 ou x2.filtre <> ""
        boucler
      finsi
      si PREFIXE_CLES(x1.cles, x2.cles)
        inserer(A.redondants, {table = t.sch + "." + t.nom, index = x1.nom, par = x2.nom, ;
                               cles1 = DESCRIPTION_INDEX(x1), cles2 = DESCRIPTION_INDEX(x2)})
        CONSTAT(A, "R42", ins, i, t.sch + "." + t.nom + " : " + x1.nom + " " + DESCRIPTION_INDEX(x1) + ;
                " est le début de " + x2.nom + " " + DESCRIPTION_INDEX(x2) + ".")
        sortir
      finsi
    suivant
  suivant
retourner

&&
&& Script
&&

fonction LIBELLE_CLES(c)
  locale m = {}
  pour chaque x dans c.cles
    inserer(m, x.col + sisinon(x.desc, " DESC", ""))
  suivant
  locale s = "(" + joindre(m, ", ") + ")"
  locale inc = LISTE_INC(c)
  si #inc > 0
    s = s + " INCLUDE (" + joindre(inc, ", ") + ")"
  finsi
retourner s

fonction LISTE_INC(c)
  locale l = {}
  pour chaque k, col dans c.inc
    inserer(l, col)
  suivant
  trier(l)
retourner l

fonction CROCHETS(nom)
retourner "[" + remplacertexte(nom, "]", "]]") + "]"

fonction TABLE_CROCHETS(c)
  locale p = decouper(c.nom_table, ".")
  locale m = {}
  pour chaque x dans p
    inserer(m, CROCHETS(x))
  suivant
retourner joindre(m, ".")

fonction SCRIPT_INDEX(A, c)
  locale nl = car(10)
  locale l = {}
  locale lignes = {}
  pour chaque u dans c.usages
    inserer(lignes, chaine(u.ligne) + sisinon(u.boucle, " (boucle)", ""))
  suivant
  locale tete = "-- [" + c.priorite + "] " + c.nom_table + " — lignes " + joindre(DEDOUBLER(lignes), ", ")
  si c.table <> nul et c.table.lignes <> nul
    tete = tete + " — " + FORMAT_LIGNES(c.table.lignes) + " lignes"
  finsi
  inserer(l, tete)
  si c.note <> ""
    inserer(l, "-- " + c.note)
  finsi
  locale cles = {}
  pour chaque x dans c.cles
    inserer(cles, CROCHETS(x.col) + sisinon(x.desc, " DESC", ""))
  suivant
  locale inc = {}
  pour chaque col dans LISTE_INC(c)
    inserer(inc, CROCHETS(col))
  suivant
  locale avec = {"SORT_IN_TEMPDB = ON"}
  si A.options.online
    inserer(avec, "ONLINE = ON")
  finsi
  si A.options.compression
    inserer(avec, "DATA_COMPRESSION = PAGE")
  finsi
  faire cas
  cas c.statut = "couvert"
    inserer(l, "-- Déjà couvert par l'index existant " + c.existant + " : rien à créer.")
    retourner joindre(l, nl)
  cas c.statut = "inutile"
    inserer(l, "-- Inutile : " + c.note)
    retourner joindre(l, nl)
  cas c.statut = "étendre"
    locale x = c.index_existant
    locale xk = {}
    pour chaque k dans x.cles
      inserer(xk, CROCHETS(k.col) + sisinon(k.desc, " DESC", ""))
    suivant
    locale xi = {}
    pour chaque k dans x.inclus
      inserer(xi, CROCHETS(k))
    suivant
    pour chaque k dans c.manquantes
      inserer(xi, CROCHETS(k))
    suivant
    inserer(l, "-- Étend l'index existant " + x.nom + " (mêmes clés) : ajout de " + joindre(c.manquantes, ", ") + " à l'INCLUDE.")
    inserer(avec, "DROP_EXISTING = ON", 1)
    inserer(l, "CREATE " + sisinon(x.unique, "UNIQUE ", "") + "NONCLUSTERED INDEX " + CROCHETS(x.nom))
    inserer(l, "    ON " + TABLE_CROCHETS(c) + " (" + joindre(xk, ", ") + ")")
    inserer(l, "    INCLUDE (" + joindre(xi, ", ") + ")")
    si x.filtre <> ""
      inserer(l, "    WHERE " + x.filtre)
    finsi
    inserer(l, "    WITH (" + joindre(avec, ", ") + ");")
    retourner joindre(l, nl)
  cas c.statut = "temporaire"
    si c.variable
      inserer(l, "-- Variable table : index déclaré dans le DECLARE (SQL Server 2014 ou plus récent) :")
      inserer(l, "--   DECLARE " + c.nom_table + " TABLE (…, INDEX " + CROCHETS(c.nom) + " (" + joindre(cles, ", ") + "));")
      inserer(l, "-- ou bien une table temporaire #t (statistiques) indexée après le remplissage.")
      retourner joindre(l, nl)
    finsi
    inserer(l, "-- À placer dans le module, après le remplissage de " + c.nom_table + " :")
    inserer(l, "CREATE NONCLUSTERED INDEX " + CROCHETS(c.nom) + " ON " + c.nom_table + " (" + joindre(cles, ", ") + ")" + ;
               sisinon(#inc > 0, " INCLUDE (" + joindre(inc, ", ") + ")", "") + ";")
    retourner joindre(l, nl)
  fincas
  && nouveau
  locale obj = sisinon(c.table <> nul, c.table.sch + "." + c.table.nom, c.nom_table)
  inserer(l, "IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'" + c.nom + "' AND object_id = OBJECT_ID(N'" + obj + "'))")
  inserer(l, "    CREATE NONCLUSTERED INDEX " + CROCHETS(c.nom))
  inserer(l, "        ON " + TABLE_CROCHETS(c) + " (" + joindre(cles, ", ") + ")")
  si #inc > 0
    inserer(l, "        INCLUDE (" + joindre(inc, ", ") + ")")
  finsi
  inserer(l, "        WITH (" + joindre(avec, ", ") + ");")
  && variante filtrée : égalité sur une constante
  pour chaque k, v dans c.eqlit
    si v <> nul et #c.cles >= 2
      locale col = k
      pour chaque x dans c.cles
        si majuscule(x.col) = k
          col = x.col
        finsi
      suivant
      locale reste = {}
      pour chaque x dans c.cles
        si majuscule(x.col) <> k
          inserer(reste, CROCHETS(x.col) + sisinon(x.desc, " DESC", ""))
        finsi
      suivant
      locale cond = sisinon(v = "NULL", CROCHETS(col) + " IS NULL", CROCHETS(col) + " = " + v)
      inserer(l, "-- Variante filtrée si la requête cherche toujours " + cond + " (index plus petit) :")
      inserer(l, "--   CREATE NONCLUSTERED INDEX " + CROCHETS(c.nom + "_F") + " ON " + TABLE_CROCHETS(c) + " (" + joindre(reste, ", ") + ")" + ;
                 sisinon(#inc > 0, " INCLUDE (" + joindre(inc, ", ") + ")", "") + " WHERE " + cond + ";")
      sortir
    finsi
  suivant
retourner joindre(l, nl)

fonction FORMAT_LIGNES(n)
  si n = nul
    retourner "?"
  finsi
  si n >= 1000000
    retourner chaine(arrondi(n / 1000000, 1)) + " M"
  finsi
  si n >= 10000
    retourner chaine(arrondi(n / 1000, 0)) + " k"
  finsi
retourner chaine(n)

fonction SCRIPT_INDEX_COMPLET(A)
  locale nl = car(10)
  locale l = {}
  inserer(l, "/* Optimiseur T-SQL Lexis+ — index recommandés (" + date() + ")")
  inserer(l, "   À vérifier avant la mise en production : volumétrie réelle, coût en écriture (chaque index")
  inserer(l, "   ralentit INSERT, UPDATE, DELETE), espace disque, fenêtre de maintenance.")
  si non A.options.online
    inserer(l, "   ONLINE = ON (éditions Enterprise, Developer, Azure SQL) évite de bloquer la table pendant la création.")
  finsi
  inserer(l, "*/")
  locale n = 0
  pour chaque c dans A.index
    si c.statut = "nouveau" ou c.statut = "étendre"
      inserer(l, "")
      inserer(l, c.script)
      inserer(l, "GO")
      n += 1
    finsi
  suivant
  locale temps = {}
  pour chaque c dans A.index
    si c.statut = "temporaire"
      inserer(temps, c.script)
    finsi
  suivant
  si #temps > 0
    inserer(l, "")
    inserer(l, "/* ---- Tables temporaires et variables tables (dans le code du module) ---- */")
    pour chaque s dans temps
      inserer(l, "")
      inserer(l, s)
    suivant
  finsi
  locale couverts = {}
  pour chaque c dans A.index
    si c.statut = "couvert" ou c.statut = "inutile"
      inserer(couverts, "--   " + c.nom_table + " " + LIBELLE_CLES(c) + " : " + ;
                        sisinon(c.statut = "couvert", "couvert par " + c.existant, c.note))
    finsi
  suivant
  si #couverts > 0
    inserer(l, "")
    inserer(l, "-- ---- Accès déjà servis par un index existant (ou tables trop petites) ----")
    pour chaque s dans couverts
      inserer(l, s)
    suivant
  finsi
  si #A.redondants > 0
    inserer(l, "")
    inserer(l, "-- ---- Index existants redondants (à confirmer par sys.dm_db_index_usage_stats) ----")
    pour chaque r dans A.redondants
      inserer(l, "--   " + r.table + " : " + r.index + " " + r.cles1 + " ⊂ " + r.par + " " + r.cles2)
      inserer(l, "--   DROP INDEX " + CROCHETS(r.index) + " ON " + r.table + ";")
    suivant
  finsi
  si n = 0 et #temps = 0
    inserer(l, "")
    inserer(l, "-- Aucun index à créer.")
  finsi
retourner joindre(l, nl)
