&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : modèle des requêtes d'une instruction.
&&
&& Une instruction est découpée en blocs de requête : chaque SELECT (à toute profondeur :
&& sous-requêtes, CTE, EXISTS, IN), et l'UPDATE / DELETE / MERGE / INSERT de tête.
&& Pour chaque bloc : clauses (SELECT, FROM, WHERE, GROUP BY, ORDER BY…), sources
&& (tables, tables temporaires, variables tables, CTE, tables dérivées, fonctions) avec
&& leurs alias, colonnes utilisées par source, et prédicats (conjonctions du WHERE et
&& des ON) classés : égalité, plage, LIKE préfixe, fonction sur colonne (non SARGable)…
&&
&& Les rangs « i » désignent les jetons significatifs de l'instruction (ins.toks) ;
&& ins.toks[i].p est le rang du jeton dans la liste complète (réécriture).

fonction MOTS_JOINTURE()
retourner ENSEMBLE({"INNER", "LEFT", "RIGHT", "FULL", "OUTER", "CROSS", "JOIN", "APPLY", ","})

fonction OPS_COMPARAISON()
retourner ENSEMBLE({"=", "<>", "!=", "<", ">", "<=", ">=", "!<", "!>"})

procedure ANALYSER_REQUETES(A, ins)
  locale TK = ins.toks
  locale n = #TK
  locale dep = {}
  locale d = 0
  pour i = 1 a n
    si TK[i].o = ")"
      d = max(0, d - 1)
    finsi
    inserer(dep, d)
    si TK[i].o = "("
      d += 1
    finsi
  suivant
  ins.dep = dep
  ins.blocs = {}
  ins.ctes = {}
  ins.refs = {}
  ins.preds = {}
  si n = 0
    retourner
  finsi
  && CTE : WITH nom [(cols)] AS ( … ), nom AS ( … )
  si TK[1].u = "WITH"
    locale k = 2
    tantque k <= n
      si (TK[k].k = "W" ou TK[k].k = "I") et dep[k] = 0
        locale m = k + 1
        si m <= n et TK[m].o = "("
          m = FIN_PARENTHESE(TK, m) + 1
        finsi
        si m <= n et TK[m].u = "AS" et m + 1 <= n et TK[m + 1].o = "("
          ins.ctes[CLE_NOM(TK[k].o)] = vrai
          k = FIN_PARENTHESE(TK, m + 1) + 1
          si k <= n et TK[k].o = ","
            k += 1
            boucler
          finsi
        finsi
      finsi
      sortir
    fintantque
  finsi
  && blocs
  locale blocs = {}
  && DML de tête
  locale dml = ""
  locale im = 0
  pour i = 1 a n
    si dep[i] = 0 et contient({"UPDATE", "DELETE", "MERGE", "INSERT"}, TK[i].u) et TK[i].k = "W"
      si i = 1 ou TK[1].u = "WITH"
        dml = TK[i].u
        im = i
        sortir
      finsi
    finsi
  suivant
  si dml <> ""
    locale fin = n
    si dml = "INSERT"
      && la cible seule : la source (SELECT, VALUES, EXEC) forme son propre bloc
      pour i = im + 1 a n
        si dep[i] = 0 et contient({"SELECT", "VALUES", "EXEC", "EXECUTE", "DEFAULT"}, TK[i].u)
          fin = i - 1
          sortir
        finsi
      suivant
    finsi
    inserer(blocs, {genre = dml, i1 = im, i2 = fin, D = 0})
  finsi
  pour i = 1 a n
    si TK[i].u = "SELECT" et TK[i].k = "W"
      locale dprof = dep[i]
      locale j = i + 1
      tantque j <= n
        si dep[j] < dprof
          sortir
        finsi
        si dep[j] = dprof et contient({"UNION", "EXCEPT", "INTERSECT"}, TK[j].u)
          sortir
        finsi
        j += 1
      fintantque
      inserer(blocs, {genre = "SELECT", i1 = i, i2 = j - 1, D = dprof})
    finsi
  suivant
  && appartenance des jetons au bloc le plus intérieur
  trier(blocs, @CMP_BLOC_TAILLE)
  locale own = {}
  pour i = 1 a n
    inserer(own, 0)
  suivant
  pour b = 1 a #blocs
    blocs[b].num = b
    pour i = blocs[b].i1 a blocs[b].i2
      own[i] = b
    suivant
  suivant
  ins.own = own
  && parents
  pour b = 1 a #blocs
    locale BL = blocs[b]
    BL.parent = nul
    pour c = b - 1 a 1 pas -1
      si blocs[c].i1 <= BL.i1 et blocs[c].i2 >= BL.i2
        BL.parent = blocs[c]
        sortir
      finsi
    suivant
    BL.ins = ins
    BL.sources = {}
    BL.clauses = {}
    BL.alias_select = {}
    BL.etoile = faux
    BL.top = faux
    BL.distinct = faux
    BL.ignorer = {}         && rangs à ne pas lire comme colonnes (noms de tables, alias…)
  suivant
  ins.blocs = blocs
  && clauses et sources (du bloc extérieur vers l'intérieur : les alias des parents d'abord)
  pour chaque BL dans blocs
    CLAUSES_BLOC(ins, BL)
    SOURCES_BLOC(A, ins, BL)
  suivant
  && colonnes
  pour chaque BL dans blocs
    COLONNES_BLOC(A, ins, BL)
  suivant
  && prédicats
  pour chaque BL dans blocs
    PREDICATS_BLOC(A, ins, BL)
  suivant
retourner

fonction CMP_BLOC_TAILLE(a, b)
  && plus grand d'abord, puis le plus à gauche
  si (a.i2 - a.i1) <> (b.i2 - b.i1)
    retourner (a.i2 - a.i1) > (b.i2 - b.i1)
  finsi
retourner a.i1 < b.i1

fonction PROPRE(ins, BL, i)
  && jeton i du bloc B, au niveau du bloc
retourner ins.own[i] = BL.num et ins.dep[i] = BL.D

procedure CLAUSES_BLOC(ins, BL)
  locale TK = ins.toks
  locale marques = {}
  pour i = BL.i1 a BL.i2
    si PROPRE(ins, BL, i) et TK[i].k = "W"
      locale u = TK[i].u
      locale nom = ""
      locale saut = 1
      faire cas
      cas u = "SELECT" et i = BL.i1
        nom = "SELECT"
      cas u = "INTO" et BL.genre = "SELECT"
        nom = "INTO"
      cas u = "FROM"
        && DELETE FROM t : la cible ; le second FROM : les sources
        si BL.genre = "DELETE" et i = BL.i1 + 1
          nom = ""
        sinon
          nom = "FROM"
        finsi
      cas u = "WHERE"
        nom = "WHERE"
      cas u = "GROUP" et i < BL.i2 et TK[i + 1].u = "BY"
        nom = "GROUP"
        saut = 2
      cas u = "HAVING"
        nom = "HAVING"
      cas u = "ORDER" et i < BL.i2 et TK[i + 1].u = "BY"
        nom = "ORDER"
        saut = 2
      cas u = "OPTION"
        nom = "OPTION"
      cas u = "SET" et BL.genre = "UPDATE"
        nom = "SET"
      cas u = "OUTPUT"
        nom = "OUTPUT"
      cas u = "USING" et BL.genre = "MERGE"
        nom = "USING"
      cas u = "WHEN" et BL.genre = "MERGE"
        nom = "WHEN"
      cas u = "OFFSET"
        nom = "OFFSET"
      cas u = "FOR" et BL.genre = "SELECT" et i < BL.i2 et contient({"XML", "JSON", "BROWSE"}, TK[i + 1].u)
        nom = "FOR"
      fincas
      si nom <> "" et BL.clauses[nom] = nul
        inserer(marques, {nom = nom, i = i, d = i + saut})
      finsi
      si u = "TOP" et BL.genre = "SELECT"
        BL.top = vrai
      finsi
      si u = "DISTINCT" et i = BL.i1 + 1
        BL.distinct = vrai
      finsi
    finsi
  suivant
  pour k = 1 a #marques
    locale m = marques[k]
    locale f = sisinon(k < #marques, marques[k + 1].i - 1, BL.i2)
    BL.clauses[m.nom] = {i = m.i, d = m.d, f = f}
  suivant
  && début du bloc DML : la cible
  si BL.genre <> "SELECT"
    locale f = BL.i2
    si #marques > 0
      f = marques[1].i - 1
    finsi
    BL.clauses["CIBLE"] = {i = BL.i1, d = BL.i1 + 1, f = f}
  finsi
retourner

procedure SOURCES_BLOC(A, ins, BL)
  locale TK = ins.toks
  locale c = BL.clauses.FROM
  si c <> nul
    LIRE_SOURCES(A, ins, BL, c.d, c.f, "FROM")
  finsi
  si BL.genre = "MERGE"
    && MERGE [INTO] cible [AS] t USING source [AS] s ON …
    locale cc = BL.clauses.CIBLE
    locale d = cc.d
    si d <= cc.f et TK[d].u = "INTO"
      d += 1
    finsi
    LIRE_SOURCES(A, ins, BL, d, cc.f, "CIBLE")
    locale cu = BL.clauses.USING
    si cu <> nul
      LIRE_SOURCES(A, ins, BL, cu.d, cu.f, "USING")
    finsi
  sinonsi BL.genre = "UPDATE" ou BL.genre = "DELETE" ou BL.genre = "INSERT"
    && cible : un alias d'une source du FROM, ou une table
    locale cc = BL.clauses.CIBLE
    locale d = cc.d
    si d <= cc.f et (TK[d].u = "FROM" ou TK[d].u = "INTO")
      d += 1
    finsi
    si d <= cc.f et TK[d].u = "TOP"
      d += 1
      si d <= cc.f et TK[d].o = "("
        d = FIN_PARENTHESE(TK, d) + 1
      finsi
      si d <= cc.f et TK[d].u = "PERCENT"
        d += 1
      finsi
    finsi
    locale nm = LIRE_NOM(TK, d)
    si nm <> nul
      locale cle = majuscule(nm.parties[#nm.parties])
      locale src = nul
      si #nm.parties = 1
        src = SOURCE_ALIAS(BL, cle, faux)
      finsi
      si src = nul
        LIRE_SOURCES(A, ins, BL, d, min(cc.f, nm.fin), "CIBLE")
        si #BL.sources > 0
          src = BL.sources[#BL.sources]
        finsi
      sinon
        pour k = d a nm.fin
          BL.ignorer[k] = vrai
        suivant
      finsi
      BL.cible = src
      si src <> nul
        src.ecrite = vrai
      finsi
    finsi
  finsi
  && SELECT … INTO #t : table écrite
  locale ci = BL.clauses.INTO
  si ci <> nul
    pour k = ci.d a ci.f
      BL.ignorer[k] = vrai
    suivant
    locale nm = LIRE_NOM(TK, ci.d)
    si nm <> nul
      BL.into = nm.texte
    finsi
  finsi
retourner

procedure LIRE_SOURCES(A, ins, BL, da, fb, origine)
  locale TK = ins.toks
  locale mj = MOTS_JOINTURE()
  locale res = MOTS_RESERVES()
  locale k = da
  locale jointure = ""
  locale dernier = nul
  tantque k <= fb
    si ins.own[k] <> BL.num
      k += 1
      boucler
    finsi
    locale u = TK[k].u
    si mj[u] <> nul
      si u = "," ou u = "JOIN" ou u = "APPLY"
        si u = ","
          jointure = "CROSS"
        sinon
          jointure = joindre_jointure(jointure, u)
        finsi
      sinon
        jointure = joindre_jointure(jointure, u)
      finsi
      k += 1
      boucler
    finsi
    si u = "ON" et dernier <> nul
      locale e = k + 1
      tantque e <= fb
        si ins.dep[e] = BL.D et ins.own[e] = BL.num et (mj[TK[e].u] <> nul)
          sortir
        finsi
        e += 1
      fintantque
      dernier.on = {d = k + 1, f = e - 1}
      k = e
      boucler
    finsi
    locale src = {genre = "table", nom = "", parties = {}, alias = "", i1 = k, i2 = k, table = nul, hints = {}, ;
                  on = nul, bloc = BL, cols = {}, etoile = faux, jointure = jointure, origine = origine, ecrite = faux}
    si TK[k].o = "("
      locale fe = FIN_PARENTHESE(TK, k)
      src.genre = "derivee"
      src.i2 = fe
      k = fe + 1
    sinonsi TK[k].k = "W" ou TK[k].k = "I" ou TK[k].k = "T" ou TK[k].k = "V"
      locale nm = LIRE_NOM(TK, k)
      src.nom = nm.texte
      src.parties = nm.parties
      src.i2 = nm.fin
      k = nm.fin + 1
      si k <= fb et TK[k].o = "("
        src.genre = "fonction"
        k = FIN_PARENTHESE(TK, k) + 1
        src.i2 = k - 1
      sinonsi TK[src.i1].k = "T"
        src.genre = "temp"
      sinonsi TK[src.i1].k = "V"
        src.genre = "variable"
      sinonsi #nm.parties = 1 et ins.ctes[majuscule(nm.parties[1])] <> nul
        src.genre = "cte"
      sinonsi #nm.parties = 1 et contient({"INSERTED", "DELETED"}, majuscule(nm.parties[1]))
        src.genre = "pseudo"
      finsi
    sinon
      k += 1
      boucler
    finsi
    && alias
    si k <= fb et TK[k].u = "AS" et k + 1 <= fb
      src.alias = NOM_NU(TK[k + 1].o)
      BL.ignorer[k + 1] = vrai
      k += 2
    sinonsi k <= fb et (TK[k].k = "W" ou TK[k].k = "I") et res[TK[k].u] = nul
      src.alias = NOM_NU(TK[k].o)
      BL.ignorer[k] = vrai
      k += 1
    finsi
    && liste de colonnes d'une table dérivée : AS x (a, b)
    si k <= fb et TK[k].o = "(" et src.genre = "derivee"
      locale fe = FIN_PARENTHESE(TK, k)
      pour m = k a fe
        BL.ignorer[m] = vrai
      suivant
      k = fe + 1
    finsi
    && indications de table : WITH (NOLOCK, INDEX(…)) ou (NOLOCK)
    si k + 1 <= fb et TK[k].u = "WITH" et TK[k + 1].o = "("
      locale fe = FIN_PARENTHESE(TK, k + 1)
      pour m = k + 2 a fe - 1
        si TK[m].k = "W"
          inserer(src.hints, TK[m].u)
        finsi
        BL.ignorer[m] = vrai
      suivant
      src.hints_plage = {d = k, f = fe}
      k = fe + 1
    sinonsi k + 1 <= fb et TK[k].o = "(" et contient({"NOLOCK", "READUNCOMMITTED", "UPDLOCK", "HOLDLOCK", "ROWLOCK", "TABLOCK"}, TK[k + 1].u)
      locale fe = FIN_PARENTHESE(TK, k)
      pour m = k + 1 a fe - 1
        si TK[m].k = "W"
          inserer(src.hints, TK[m].u)
        finsi
        BL.ignorer[m] = vrai
      suivant
      src.hints_plage = {d = k, f = fe}
      k = fe + 1
    finsi
    pour m = src.i1 a src.i2
      si src.genre <> "derivee" et src.genre <> "fonction"
        BL.ignorer[m] = vrai
      finsi
    suivant
    si src.genre = "fonction"
      && le nom de la fonction seulement ; ses arguments peuvent contenir des colonnes
      locale nm2 = LIRE_NOM(TK, src.i1)
      pour m = src.i1 a nm2.fin
        BL.ignorer[m] = vrai
      suivant
    finsi
    si src.genre = "table" ou src.genre = "temp" ou src.genre = "variable"
      src.table = TROUVER_TABLE_CODE(A, src.parties)
    finsi
    src.cle = majuscule(sisinon(src.alias <> "", src.alias, sisinon(#src.parties > 0, src.parties[#src.parties], "")))
    src.ligne = TK[src.i1].l
    inserer(BL.sources, src)
    dernier = src
    jointure = ""
  fintantque
retourner

fonction joindre_jointure(a, u)
  si a = ""
    retourner u
  finsi
retourner a + " " + u

fonction TROUVER_TABLE_CODE(A, parties)
  && tables temporaires et variables tables déclarées dans le code, puis le schéma
  si #parties = 1 et (commencepar(parties[1], "#") ou commencepar(parties[1], "@"))
    retourner A.locales.tables[majuscule(parties[1])]
  finsi
retourner TROUVER_TABLE(A.schema, parties)

fonction SOURCE_ALIAS(BL, cle, remonter)
  && source du bloc (ou de ses parents) désignée par cet alias ou ce nom
  locale b = BL
  tantque b <> nul
    pour chaque s dans b.sources
      si s.cle = cle
        retourner s
      finsi
    suivant
    pour chaque s dans b.sources
      si s.alias = "" et #s.parties > 0 et majuscule(s.parties[#s.parties]) = cle
        retourner s
      finsi
    suivant
    si non remonter
      retourner nul
    finsi
    b = b.parent
  fintantque
retourner nul

&&
&& Colonnes
&&

procedure COLONNES_BLOC(A, ins, BL)
  locale TK = ins.toks
  locale res = MOTS_RESERVES()
  locale fdp = FONCTIONS_PARTIE_DATE()
  && alias des expressions du SELECT
  locale cs = BL.clauses.SELECT
  si cs <> nul
    pour i = cs.d a cs.f
      si PROPRE(ins, BL, i) et TK[i].u = "AS" et i + 1 <= cs.f
        BL.alias_select[CLE_NOM(TK[i + 1].o)] = vrai
        BL.ignorer[i + 1] = vrai
      finsi
      && SELECT Total = SUM(x) (alias = expression)
      si PROPRE(ins, BL, i) et (TK[i].k = "W" ou TK[i].k = "I") et i + 1 <= cs.f et TK[i + 1].o = "=" ;
         et (i = cs.d ou TK[i - 1].o = ",")
        BL.alias_select[CLE_NOM(TK[i].o)] = vrai
        BL.ignorer[i] = vrai
      finsi
      && SELECT *
      si TK[i].o = "*" et PROPRE(ins, BL, i) et i > 1 et (contient({"SELECT", "DISTINCT", ",", "ALL"}, TK[i - 1].u) ou TK[i - 1].o = ")")
        BL.etoile = vrai
        BL.etoile_i = i
        pour chaque s dans BL.sources
          s.etoile = vrai
        suivant
      finsi
    suivant
  finsi
  && clauses à ignorer
  pour chaque nom dans {"OPTION", "FOR", "INTO"}
    locale c = BL.clauses[nom]
    si c <> nul
      pour i = c.i a c.f
        BL.ignorer[i] = vrai
      suivant
    finsi
  suivant
  locale i = BL.i1
  tantque i <= BL.i2
    si ins.own[i] <> BL.num ou BL.ignorer[i]
      i += 1
      boucler
    finsi
    locale j = TK[i]
    si (j.k = "W" ou j.k = "I") et (j.k = "I" ou res[j.u] = nul)
      && début d'une chaîne a.b.c (pas après un point)
      si i > 1 et TK[i - 1].o = "."
        i += 1
        boucler
      finsi
      locale parties = {NOM_NU(j.o)}
      locale k = i
      tantque k + 2 <= BL.i2 et TK[k + 1].o = "." et (TK[k + 2].k = "W" ou TK[k + 2].k = "I" ou TK[k + 2].o = "*")
        inserer(parties, NOM_NU(TK[k + 2].o))
        k += 2
      fintantque
      && appel de fonction, type, partie de date…
      locale ignorer = faux
      si k + 1 <= #TK et TK[k + 1].o = "("
        ignorer = vrai
      finsi
      si i > 1 et TK[i - 1].u = "AS"
        ignorer = vrai                                  && CAST(x AS type), alias
      finsi
      si i > 2 et TK[i - 1].o = "(" et (fdp[TK[i - 2].u] <> nul ou TK[i - 2].u = "CONVERT" ou TK[i - 2].u = "TRY_CONVERT")
        ignorer = vrai                                  && DATEADD(day, …), CONVERT(type, …)
      finsi
      si i > 1 et TK[i - 1].u = "COLLATE"
        ignorer = vrai
      finsi
      si #parties = 1 et BL.alias_select[majuscule(parties[1])] <> nul et (BL.clauses.ORDER <> nul et i >= BL.clauses.ORDER.d)
        ignorer = vrai                                  && ORDER BY alias
      finsi
      si non ignorer
        RESOUDRE_COLONNE(A, ins, BL, parties, i, k)
      finsi
      i = k + 1
      boucler
    finsi
    i += 1
  fintantque
retourner

fonction CLAUSE_DE(BL, i)
  locale meilleur = "", di = 0
  pour chaque nom, c dans BL.clauses
    si i >= c.i et i <= c.f et c.i >= di
      meilleur = nom
      di = c.i
    finsi
  suivant
  && dans un ON de jointure
  pour chaque s dans BL.sources
    si s.on <> nul et i >= s.on.d et i <= s.on.f
      retourner "ON"
    finsi
  suivant
retourner meilleur

procedure RESOUDRE_COLONNE(A, ins, BL, parties, i, k)
  locale np = #parties
  locale col = parties[np]
  locale src = nul
  si np >= 2
    src = SOURCE_ALIAS(BL, majuscule(parties[np - 1]), vrai)
    si src = nul
      retourner                    && pas une colonne (fonction à 2 parties, séquence…)
    finsi
  sinon
    && sans préfixe : la table du bloc qui a cette colonne, sinon la seule source
    locale cand = {}
    locale b = BL
    tantque b <> nul et #cand = 0
      pour chaque s dans b.sources
        si s.table <> nul et COLONNE(s.table, col) <> nul
          inserer(cand, s)
        finsi
      suivant
      si #cand = 0 et b = BL
        && une seule source dont on ne connaît pas les colonnes
        locale inconnues = {}
        pour chaque s dans b.sources
          si s.table = nul ou #s.table.ordre = 0
            inserer(inconnues, s)
          finsi
        suivant
        si #inconnues = 1 et #b.sources = 1
          inserer(cand, inconnues[1])
        finsi
      finsi
      si #cand = 0 et A.schema.nb > 0 et b = BL
        && colonne absente des tables connues : on regarde les parents (corrélation)
        b = b.parent
      sinonsi #cand = 0
        sortir
      finsi
    fintantque
    si #cand = 1
      src = cand[1]
    finsi
  finsi
  si col = "*"
    si src <> nul
      src.etoile = vrai
      src.etoile_i = k
    finsi
    retourner
  finsi
  locale r = {i = i, f = k, col = col, src = src, bloc = BL, clause = CLAUSE_DE(BL, i), externe = faux}
  si src <> nul
    r.externe = src.bloc <> BL
    locale cu = majuscule(col)
    si src.cols[cu] = nul
      src.cols[cu] = {nom = col, n = 0, clauses = {}}
    finsi
    src.cols[cu].n += 1
    src.cols[cu].clauses[r.clause] = vrai
  finsi
  ins.refs[i] = r
retourner

&&
&& Prédicats
&&

procedure PREDICATS_BLOC(A, ins, BL)
  locale cw = BL.clauses.WHERE
  si cw <> nul et cw.d <= cw.f
    BL.conj_where = CONJONCTIONS(ins, BL, cw.d, cw.f)
    pour chaque t dans BL.conj_where
      ANALYSER_CONJONCTION(A, ins, BL, t, "WHERE", nul)
    suivant
  finsi
  pour chaque s dans BL.sources
    si s.on <> nul et s.on.d <= s.on.f
      s.conj_on = CONJONCTIONS(ins, BL, s.on.d, s.on.f)
      pour chaque t dans s.conj_on
        ANALYSER_CONJONCTION(A, ins, BL, t, "ON", s)
      suivant
    finsi
  suivant
  && MERGE : condition ON de la clause USING
  si BL.genre = "MERGE"
    locale cu = BL.clauses.USING
    si cu <> nul
      pour i = cu.d a cu.f
        si PROPRE(ins, BL, i) et ins.toks[i].u = "ON"
          locale conj = CONJONCTIONS(ins, BL, i + 1, cu.f)
          pour chaque t dans conj
            ANALYSER_CONJONCTION(A, ins, BL, t, "ON", nul)
          suivant
          sortir
        finsi
      suivant
    finsi
  finsi
retourner

fonction CONJONCTIONS(ins, BL, a, b)
  && termes reliés par AND au niveau de la plage ; (x AND y) entre parenthèses : déplié
  locale TK = ins.toks
  locale res = {}
  si a > b
    retourner res
  finsi
  && parenthèses englobantes
  tantque TK[a].o = "(" et FIN_PARENTHESE(TK, a) = b et ins.own[a + 1] = ins.own[a]
    a += 1
    b -= 1
    si a > b
      retourner res
    finsi
  fintantque
  locale db = ins.dep[a]
  locale entre = faux
  locale d = a
  locale sep = 0
  pour i = a a b
    si ins.dep[i] = db
      si TK[i].u = "BETWEEN"
        entre = vrai
      sinonsi TK[i].u = "AND"
        si entre
          entre = faux
        sinon
          ANNEXER_TERME(ins, BL, res, d, i - 1, sep, db)
          sep = i
          d = i + 1
        finsi
      finsi
    finsi
  suivant
  ANNEXER_TERME(ins, BL, res, d, b, sep, db)
retourner res

procedure ANNEXER_TERME(ins, BL, res, d, f, sep, db)
  si d > f
    retourner
  finsi
  locale TK = ins.toks
  && terme entièrement entre parenthèses et sans OR : déplié (AND imbriqués)
  si TK[d].o = "(" et FIN_PARENTHESE(TK, d) = f et ins.own[d + 1] = ins.own[d]
    locale aor = faux
    pour i = d + 1 a f - 1
      si ins.dep[i] = db + 1 et TK[i].u = "OR"
        aor = vrai
      finsi
    suivant
    si non aor
      pour chaque t dans CONJONCTIONS(ins, BL, d + 1, f - 1)
        inserer(res, t)
      suivant
      retourner
    finsi
  finsi
  locale t = {d = d, f = f, sep = sep, db = db, ou = faux, disj = {}}
  && disjonction au niveau du terme (éventuellement entre parenthèses)
  locale a = d, b = f
  si TK[a].o = "(" et FIN_PARENTHESE(TK, a) = b
    a += 1
    b -= 1
  finsi
  locale dd = ins.dep[a]
  locale p = a
  pour i = a a b
    si ins.dep[i] = dd et TK[i].u = "OR"
      t.ou = vrai
      inserer(t.disj, {d = p, f = i - 1})
      p = i + 1
    finsi
  suivant
  si t.ou
    inserer(t.disj, {d = p, f = b})
  finsi
  inserer(res, t)
retourner

procedure ANALYSER_CONJONCTION(A, ins, BL, t, origine, src_on)
  si t.ou
    t.genre = "OU"
    t.termes = {}
    pour chaque dj dans t.disj
      inserer(t.termes, TERME(A, ins, BL, dj.d, dj.f))
    suivant
  sinon
    locale x = TERME(A, ins, BL, t.d, t.f)
    pour chaque k, v dans x
      t[k] = v
    suivant
  finsi
  t.origine = origine
  t.bloc = BL
  t.src_on = src_on
  t.ligne = ins.toks[t.d].l
  inserer(ins.preds, t)
retourner

fonction TERME(A, ins, BL, da, fb)
  && {genre (CMP, IN, NOTIN, BETWEEN, LIKE, NOTLIKE, ISNULL, ISNOTNULL, EXISTS, NOTEXISTS, AUTRE),
  &&  op, iop, g = côté gauche, dr = côté droit (voir COTE), neg}
  locale TK = ins.toks
  locale r = {d = da, f = fb, genre = "AUTRE", op = "", iop = 0, g = nul, dr = nul, neg = faux}
  locale db = ins.dep[da]
  locale ops = OPS_COMPARAISON()
  locale k = da
  si TK[da].u = "NOT" et da < fb
    r.neg = vrai
    k = da + 1
  finsi
  si TK[k].u = "EXISTS"
    r.genre = sisinon(r.neg, "NOTEXISTS", "EXISTS")
    r.iop = k
    retourner r
  finsi
  pour i = k a fb
    si ins.dep[i] = db et ins.own[i] = ins.own[da]
      locale u = TK[i].u
      si ops[TK[i].o] <> nul
        r.genre = "CMP"
        r.op = TK[i].o
        r.iop = i
        sortir
      finsi
      si u = "LIKE"
        r.genre = sisinon(i > da et TK[i - 1].u = "NOT", "NOTLIKE", "LIKE")
        r.op = "LIKE"
        r.iop = i
        sortir
      finsi
      si u = "IN"
        r.genre = sisinon(i > da et TK[i - 1].u = "NOT", "NOTIN", "IN")
        r.op = "IN"
        r.iop = i
        sortir
      finsi
      si u = "BETWEEN"
        r.genre = sisinon(i > da et TK[i - 1].u = "NOT", "NOTBETWEEN", "BETWEEN")
        r.op = "BETWEEN"
        r.iop = i
        sortir
      finsi
      si u = "IS"
        r.genre = sisinon(i < fb et TK[i + 1].u = "NOT", "ISNOTNULL", "ISNULL")
        r.op = "IS"
        r.iop = i
        sortir
      finsi
    finsi
  suivant
  si r.iop = 0
    retourner r
  finsi
  locale gf = r.iop - 1
  si contient({"NOTLIKE", "NOTIN", "NOTBETWEEN"}, r.genre)
    gf -= 1
  finsi
  r.g = COTE(A, ins, BL, k, gf)
  si r.genre = "BETWEEN" ou r.genre = "NOTBETWEEN"
    && bornes : … BETWEEN x AND y
    locale ia = 0
    pour i = r.iop + 1 a fb
      si ins.dep[i] = db et TK[i].u = "AND"
        ia = i
        sortir
      finsi
    suivant
    si ia > 0
      r.dr = COTE(A, ins, BL, r.iop + 1, ia - 1)
      r.dr2 = COTE(A, ins, BL, ia + 1, fb)
      r.iand = ia
    finsi
  sinonsi r.genre = "ISNULL" ou r.genre = "ISNOTNULL"
    r.dr = {genre = "const", d = r.iop + 1, f = fb, cols = {}}
  sinon
    r.dr = COTE(A, ins, BL, r.iop + 1, fb)
  finsi
retourner r

fonction COTE(A, ins, BL, da, fb)
  && description d'une expression : col (colonne seule du bloc), fonc (fonction appliquée
  && à une colonne du bloc), arith (colonne ± constante), const (rien du bloc), sous (sous-requête),
  && expr (autre expression avec des colonnes du bloc)
  locale TK = ins.toks
  locale r = {genre = "expr", d = da, f = fb, cols = {}, src = nul, col = nul}
  si da > fb
    r.genre = "vide"
    retourner r
  finsi
  && colonnes du bloc dans la plage
  locale ext = 0
  pour i = da a fb
    locale ref = ins.refs[i]
    si ref <> nul et ins.own[i] = BL.num
      si ref.src <> nul et ref.src.bloc = BL
        inserer(r.cols, ref)
      sinon
        ext += 1
      finsi
    finsi
  suivant
  && sous-requête
  si TK[da].o = "(" et FIN_PARENTHESE(TK, da) = fb et da < fb et TK[da + 1].u = "SELECT"
    r.genre = "sous"
    r.bloc_sous = ins.own[da + 1]
    retourner r
  finsi
  si #r.cols = 0
    r.genre = "const"
    r.externe = ext > 0
    retourner r
  finsi
  locale c1 = r.cols[1]
  si #r.cols = 1 et c1.i = da et c1.f = fb
    r.genre = "col"
    r.src = c1.src
    r.col = c1.col
    r.ref = c1
    retourner r
  finsi
  && colonne entre parenthèses
  si TK[da].o = "(" et FIN_PARENTHESE(TK, da) = fb
    locale x = COTE(A, ins, BL, da + 1, fb - 1)
    si x.genre = "col"
      retourner x
    finsi
  finsi
  && fonction(…colonne…)
  si (TK[da].k = "W" ou TK[da].k = "I") et da + 1 <= fb et TK[da + 1].o = "(" et FIN_PARENTHESE(TK, da + 1) = fb
    r.genre = "fonc"
    r.fonc = TK[da].u
    r.src = c1.src
    r.col = c1.col
    r.ref = c1
    r.args = ARGUMENTS(ins, da + 1, fb)
    retourner r
  finsi
  && fonction à nom qualifié : dbo.f(col)
  locale nm = LIRE_NOM(TK, da)
  si nm <> nul et nm.fin > da et nm.fin + 1 <= fb et TK[nm.fin + 1].o = "(" et FIN_PARENTHESE(TK, nm.fin + 1) = fb
    r.genre = "fonc"
    r.fonc = majuscule(nm.texte)
    r.udf = vrai
    r.src = c1.src
    r.col = c1.col
    r.ref = c1
    r.args = ARGUMENTS(ins, nm.fin + 1, fb)
    retourner r
  finsi
  && colonne ± constante
  si #r.cols = 1 et c1.i = da et c1.f + 2 <= fb et (TK[c1.f + 1].o = "+" ou TK[c1.f + 1].o = "-")
    locale reste = COTE(A, ins, BL, c1.f + 2, fb)
    si reste.genre = "const"
      r.genre = "arith"
      r.src = c1.src
      r.col = c1.col
      r.ref = c1
      r.signe = TK[c1.f + 1].o
      r.k = {d = c1.f + 2, f = fb}
      retourner r
    finsi
  finsi
  r.src = c1.src
  r.col = c1.col
  r.ref = c1
retourner r

fonction ARGUMENTS(ins, po, pf)
  && arguments d'un appel : plages entre la parenthèse ouvrante po et la fermante pf
  locale TK = ins.toks
  locale r = {}
  locale d = po + 1
  locale dp = 0
  pour i = po + 1 a pf - 1
    si TK[i].o = "("
      dp += 1
    sinonsi TK[i].o = ")"
      dp -= 1
    sinonsi TK[i].o = "," et dp = 0
      inserer(r, {d = d, f = i - 1})
      d = i + 1
    finsi
  suivant
  si d <= pf - 1
    inserer(r, {d = d, f = pf - 1})
  finsi
retourner r
