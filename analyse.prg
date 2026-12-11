&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : enchaînement de l'analyse d'un texte T-SQL.
&&
&&   ANALYSER(texte, schéma, options) -> A
&&     A.toks      jetons (sans perte)          A.instrs   instructions
&&     A.modules   procédures, fonctions, déclencheurs, vues, lots
&&     A.constats  constats des règles           A.edits    réécritures
&&     A.index     recommandations d'index       A.optimise code réécrit

fonction OPTIONS_DEFAUT()
retourner {ci = vrai, schema_prefixe = vrai, annoter = vrai, entete = vrai, recompile = vrai, notin = vrai, ;
           etoile = vrai, curseur = vrai, nocount = vrai, declencheur = vrai, conversions = vrai, sargable = vrai, ;
           exists = vrai, online = faux, compression = faux}

fonction ANALYSER(texte, schema, options)
  locale A = {texte = texte, schema = schema ou SCHEMA_VIDE(), options = options ou OPTIONS_DEFAUT(), ;
              constats = {}, edits = {}, index = {}, locales = {tables = {}, vars = {}}, debut = horodatage()}
  A.toks = JETONS(texte)
  A.sig = SIGNIFICATIFS(A.toks)
  A.instrs = INSTRUCTIONS(A.sig)
  STRUCTURER(A)
  LOCALES(A)
  pour chaque ins dans A.instrs
    ANALYSER_REQUETES(A, ins)
  suivant
  REGLES(A)
  INDEX_RECOMMANDES(A)
  REECRIRE(A)
  A.duree = horodatage() - A.debut
retourner A

&&
&& Objets locaux : tables temporaires, variables tables, variables et paramètres
&&

procedure LOCALES(A)
  locale L = A.locales
  locale TS = {tables = {}, parnom = {}, nb = 0, nbindex = 0}
  pour chaque mod dans A.modules
    pour chaque k, ty dans mod.params
      L.vars[k] = ty
    suivant
  suivant
  pour chaque ins dans A.instrs
    locale TK = ins.toks
    locale n = #TK
    si n >= 3 et TK[1].u = "CREATE" et TK[2].u = "TABLE" et TK[3].k = "T"
      locale t = TABLE_SCHEMA(TS, "", TK[3].o, vrai)
      t.temp = vrai
      t.ligne = TK[1].l
      si n >= 4 et TK[4].o = "("
        LIRE_CORPS_TABLE(t, TK, 5, FIN_PARENTHESE(TK, 4) - 1)
      finsi
      L.tables[majuscule(TK[3].o)] = t
    finsi
    si n >= 2 et TK[1].u = "CREATE" et contient(majuscule(TEXTE_JETONS(TK, 1, min(n, 6))), "INDEX")
      && CREATE INDEX … ON #t
      pour k = 2 a n
        si TK[k].u = "ON" et k + 1 <= n et TK[k + 1].k = "T"
          locale t = L.tables[majuscule(TK[k + 1].o)]
          si t <> nul
            locale S2 = LIRE_SCHEMA(TEXTE_PLAGE(A.toks, TK[1].p, TK[n].p))
            locale t2 = S2.tables[CLE_TABLE("", TK[k + 1].o)]
            si t2 <> nul
              pour chaque x dans t2.index
                AJOUTER_INDEX(t, x)
              suivant
            finsi
          finsi
          sortir
        finsi
      suivant
    finsi
    si n >= 3 et TK[1].u = "DECLARE"
      && DECLARE @a type [= x], @t TABLE (…), c CURSOR …
      locale k = 2
      tantque k <= n
        si TK[k].k = "V"
          si k + 1 <= n et TK[k + 1].u = "TABLE" et k + 2 <= n et TK[k + 2].o = "("
            locale fe = FIN_PARENTHESE(TK, k + 2)
            locale t = TABLE_SCHEMA(TS, "", TK[k].o, vrai)
            t.temp = vrai
            t.variable = vrai
            t.ligne = TK[k].l
            LIRE_CORPS_TABLE(t, TK, k + 3, fe - 1)
            L.tables[majuscule(TK[k].o)] = t
            k = fe + 1
            boucler
          finsi
          locale ty = TYPE_A(TK, k + 1)
          si ty <> nul
            L.vars[majuscule(TK[k].o)] = ty
            k = ty.fin + 1
          sinon
            k += 1
          finsi
          && jusqu'à la virgule suivante de niveau 0
          locale dp = 0
          tantque k <= n
            si TK[k].o = "("
              dp += 1
            sinonsi TK[k].o = ")"
              dp -= 1
            sinonsi TK[k].o = "," et dp = 0
              sortir
            finsi
            k += 1
          fintantque
        finsi
        k += 1
      fintantque
    finsi
    && SELECT … INTO #t : table temporaire aux colonnes inconnues
    pour i = 1 a n - 1
      si TK[i].u = "INTO" et TK[i + 1].k = "T" et L.tables[majuscule(TK[i + 1].o)] = nul
        si i > 1 et TK[1].u <> "INSERT"
          locale t = TABLE_SCHEMA(TS, "", TK[i + 1].o, vrai)
          t.temp = vrai
          t.ligne = TK[i].l
          L.tables[majuscule(TK[i + 1].o)] = t
        finsi
      finsi
    suivant
  suivant
retourner

fonction TEXTE_JETONS(TK, d, f)
  locale m = {}
  pour i = d a f
    inserer(m, TK[i].o)
  suivant
retourner joindre(m, " ")

&&
&& Constats et réécritures
&&

fonction TXT(A, ins, d, f)
  && texte d'origine des jetons significatifs d..f de l'instruction
  si d > f
    retourner ""
  finsi
retourner TEXTE_PLAGE(A.toks, ins.toks[d].p, ins.toks[f].p)

fonction TXTE(A, ins, d, f)
  && même texte, avec les réécritures déjà décidées à l'intérieur de la plage
  si d > f
    retourner ""
  finsi
retourner TEXTE_EDITE(A, ins.toks[d].p, ins.toks[f].p)

fonction CONSTAT(A, id, ins, i, message)
  locale r = REGLE(id)
  locale j = ins.toks[max(1, min(i, #ins.toks))]
  locale c = {id = #A.constats + 1, regle = id, titre = r.titre, categorie = r.categorie, gravite = r.gravite, ;
              ligne = j.l, colonne = j.c, longueur = #j.o, message = message, conseil = r.conseil, ;
              statut = "conseil", avant = "", apres = "", edits = {}, module = ins.module.nom, boucle = ins.boucle}
  inserer(A.constats, c)
retourner c

procedure EDIT(A, c, p1, p2, texte)
  && remplace les jetons p1..p2 (liste complète) ; p2 = p1 - 1 : insertion devant p1
  locale e = {p1 = p1, p2 = p2, texte = texte, ordre = #A.edits + 1, constat = c, integre = faux, applique = faux}
  inserer(A.edits, e)
  inserer(c.edits, e)
  c.statut = "réécrit"
retourner

fonction TEXTE_EDITE(A, p1, p2)
  && texte des jetons p1..p2 avec les réécritures contenues (les plus larges d'abord)
  locale dedans = {}
  pour chaque e dans A.edits
    si e.p1 >= p1 et e.p2 <= p2 et (e.p2 >= e.p1 ou (e.p1 > p1 et e.p1 <= p2))
      inserer(dedans, e)
    finsi
  suivant
  si #dedans = 0
    retourner TEXTE_PLAGE(A.toks, p1, p2)
  finsi
  trier(dedans, @CMP_EDIT)
  locale m = {}
  locale p = p1
  locale fin_ext = p1 - 1
  pour chaque e dans dedans
    si e.p1 <= fin_ext ou e.p1 < p
      boucler                  && contenu dans une réécriture déjà prise
    finsi
    inserer(m, TEXTE_PLAGE(A.toks, p, e.p1 - 1))
    inserer(m, e.texte)
    p = max(p, e.p2 + 1)
    si e.p2 >= e.p1
      fin_ext = e.p2
    finsi
    e.integre = vrai
  suivant
  inserer(m, TEXTE_PLAGE(A.toks, p, p2))
retourner joindre(m, "")

fonction CMP_EDIT(a, b)
  si a.p1 <> b.p1
    retourner a.p1 < b.p1
  finsi
  && insertions avant les remplacements, puis le plus large d'abord
  locale la = a.p2 - a.p1, lb = b.p2 - b.p1
  si (la < 0) <> (lb < 0)
    retourner la < 0
  finsi
  si la <> lb
    retourner la > lb
  finsi
retourner a.ordre < b.ordre
