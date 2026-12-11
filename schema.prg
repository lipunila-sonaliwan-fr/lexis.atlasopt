&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : schéma des tables (colonnes, types, clés, index existants, volumétrie).
&&
&& Le schéma est décrit en DDL dans l'onglet « Schéma » :
&&   CREATE TABLE …, CREATE [UNIQUE] [NON]CLUSTERED INDEX … ON … (…) INCLUDE (…) WHERE …,
&&   ALTER TABLE … ADD [CONSTRAINT x] PRIMARY KEY …,
&&   -- @lignes dbo.Commande 2500000        (nombre de lignes)
&&   -- @distincts dbo.Commande.Statut 6    (valeurs distinctes d'une colonne)
&& Il s'obtient de trois façons : à la main, par le script de collecte à exécuter dans
&& SSMS (SCRIPT_COLLECTE), ou à partir d'un projet Atlas SQL (atlas.duckdb).

fonction SCHEMA_VIDE()
retourner {tables = {}, parnom = {}, nb = 0, nbindex = 0}

fonction CLE_TABLE(sch, nom)
retourner majuscule(sisinon(vide(sch), "dbo", sch)) + "." + majuscule(nom)

fonction TABLE_SCHEMA(S, sch, nom, creer)
  locale cle = CLE_TABLE(sch, nom)
  locale t = S.tables[cle]
  si t = nul et creer
    t = {sch = sisinon(vide(sch), "dbo", sch), nom = nom, lignes = nul, colonnes = {}, ordre = {}, index = {}, ;
         temp = commencepar(nom, "#") ou commencepar(nom, "@")}
    S.tables[cle] = t
    locale k = majuscule(nom)
    si S.parnom[k] = nul
      S.parnom[k] = {}
    finsi
    inserer(S.parnom[k], t)
    S.nb += 1
  finsi
retourner t

fonction TROUVER_TABLE(S, parties)
  && parties : {…, schéma, objet} ; le schéma manquant : dbo d'abord, sinon la seule table de ce nom
  si S = nul ou parties = nul ou #parties = 0
    retourner nul
  finsi
  locale nom = parties[#parties]
  si #parties >= 2 et parties[#parties - 1] <> ""
    retourner S.tables[CLE_TABLE(parties[#parties - 1], nom)]
  finsi
  locale l = S.parnom[majuscule(nom)]
  si l = nul
    retourner nul
  finsi
  si #l = 1
    retourner l[1]
  finsi
  pour chaque t dans l
    si majuscule(t.sch) = "DBO"
      retourner t
    finsi
  suivant
retourner nul

fonction COLONNE(t, nom)
  si t = nul
    retourner nul
  finsi
retourner t.colonnes[majuscule(nom)]

fonction AJOUTER_COLONNE(t, nom, ty)
  locale c = {nom = nom, type = sisinon(ty = nul, "", ty.nom), typetexte = sisinon(ty = nul, "", ty.texte), ;
              longueur = sisinon(ty = nul, nul, ty.longueur), nullable = vrai, pk = faux, identite = faux, ;
              distincts = nul, ordre = #t.ordre + 1}
  t.colonnes[majuscule(nom)] = c
  inserer(t.ordre, nom)
retourner c

fonction EST_TEXTE_ANSI(ty)
retourner ty = "VARCHAR" ou ty = "CHAR" ou ty = "TEXT"

fonction EST_TEXTE_UNICODE(ty)
retourner ty = "NVARCHAR" ou ty = "NCHAR" ou ty = "NTEXT" ou ty = "SYSNAME"

fonction EST_TEXTE(ty)
retourner EST_TEXTE_ANSI(ty) ou EST_TEXTE_UNICODE(ty)

fonction EST_NUMERIQUE(ty)
retourner contient({"INT", "BIGINT", "SMALLINT", "TINYINT", "DECIMAL", "NUMERIC", "MONEY", "SMALLMONEY", "FLOAT", "REAL", "BIT"}, ty)

fonction EST_DATE(ty)
retourner contient({"DATE", "DATETIME", "DATETIME2", "SMALLDATETIME", "DATETIMEOFFSET", "TIME"}, ty)

&&
&& Lecture du DDL
&&

fonction LIRE_SCHEMA(texte)
  locale S = SCHEMA_VIDE()
  si vide(texte)
    retourner S
  finsi
  locale toks = JETONS(texte)
  locale sig = SIGNIFICATIFS(toks)
  locale n = #sig
  locale i = 1
  tantque i <= n
    locale u = sig[i].u
    si u = "CREATE" et i + 1 <= n
      locale k = i + 1
      locale unique = faux, cluster = nul, colstore = faux
      tantque k <= n et contient({"UNIQUE", "CLUSTERED", "NONCLUSTERED", "COLUMNSTORE"}, sig[k].u)
        si sig[k].u = "UNIQUE"
          unique = vrai
        sinonsi sig[k].u = "CLUSTERED"
          cluster = vrai
        sinonsi sig[k].u = "NONCLUSTERED"
          cluster = faux
        sinon
          colstore = vrai
        finsi
        k += 1
      fintantque
      si k <= n et sig[k].u = "TABLE"
        i = LIRE_CREATE_TABLE(S, sig, k + 1)
        boucler
      finsi
      si k <= n et sig[k].u = "INDEX"
        i = LIRE_CREATE_INDEX(S, sig, k + 1, unique, cluster = vrai, colstore)
        boucler
      finsi
    finsi
    si u = "ALTER" et i + 2 <= n et sig[i + 1].u = "TABLE"
      i = LIRE_ALTER_TABLE(S, sig, i + 2)
      boucler
    finsi
    i += 1
  fintantque
  && directives en commentaire
  pour chaque j dans toks
    si j.k = "C" et (contient(j.u, "@LIGNES") ou contient(j.u, "@DISTINCTS"))
      DIRECTIVES(S, j.o)
    finsi
  suivant
  && clés primaires : colonnes marquées
  pour chaque cle, t dans S.tables
    pour chaque x dans t.index
      S.nbindex += 1
      si x.pk
        pour chaque kc dans x.cles
          locale c = COLONNE(t, kc.col)
          si c <> nul
            c.pk = vrai
          finsi
        suivant
      finsi
    suivant
  suivant
retourner S

procedure DIRECTIVES(S, texte)
  locale lignes = decouper(remplacertexte(remplacertexte(texte, "/*", " "), "*/", " "), car(10))
  pour chaque l dans lignes
    locale mots = {}
    pour chaque m dans decouper(remplacertexte(rogner(l), car(9), " "), " ")
      si rogner(m) <> "" et m <> "--"
        inserer(mots, rogner(m))
      finsi
    suivant
    locale i = 1
    tantque i <= #mots
      locale mu = majuscule(mots[i])
      si mu = "@LIGNES" et i + 2 <= #mots
        locale p = NOM_POINTE(mots[i + 1])
        locale nbl = nombre(remplacertexte(remplacertexte(mots[i + 2], "_", ""), " ", ""))
        si nbl <> nul et #p >= 1
          locale t = TABLE_SCHEMA(S, sisinon(#p >= 2, p[#p - 1], "dbo"), p[#p], vrai)
          t.lignes = nbl
        finsi
        i += 3
        boucler
      finsi
      si mu = "@DISTINCTS" et i + 2 <= #mots
        locale p = NOM_POINTE(mots[i + 1])
        locale nbd = nombre(mots[i + 2])
        si nbd <> nul et #p >= 2
          locale t = TABLE_SCHEMA(S, sisinon(#p >= 3, p[#p - 2], "dbo"), p[#p - 1], vrai)
          locale c = COLONNE(t, p[#p])
          si c = nul
            c = AJOUTER_COLONNE(t, p[#p], nul)
          finsi
          c.distincts = nbd
        finsi
        i += 3
        boucler
      finsi
      i += 1
    fintantque
  suivant
retourner

fonction NOM_POINTE(s)
  locale r = {}
  pour chaque p dans decouper(s, ".")
    inserer(r, NOM_NU(rogner(p)))
  suivant
retourner r

fonction FIN_PARENTHESE(sig, i)
  && i : rang d'un « ( » ; rend le rang du « ) » correspondant
  locale dp = 0
  pour k = i a #sig
    si sig[k].o = "("
      dp += 1
    sinonsi sig[k].o = ")"
      dp -= 1
      si dp = 0
        retourner k
      finsi
    finsi
  suivant
retourner #sig

fonction LISTE_COLONNES(sig, d, f)
  && ( a ASC, [b] DESC ) -> {{col, desc}}
  locale r = {}
  locale k = d
  tantque k <= f
    si sig[k].k = "W" ou sig[k].k = "I"
      si non contient({"ASC", "DESC"}, sig[k].u)
        locale dsc = k + 1 <= f et sig[k + 1].u = "DESC"
        inserer(r, {col = NOM_NU(sig[k].o), desc = dsc})
      finsi
    finsi
    k += 1
  fintantque
retourner r

fonction LIRE_CORPS_TABLE(t, sig, d, f)
  && contenu entre parenthèses d'un CREATE TABLE ou d'un DECLARE @t TABLE (d, f exclus)
  locale k = d
  tantque k <= f
    && un élément, jusqu'à la virgule de niveau 1
    locale e = k
    locale dp = 0
    tantque e <= f
      si sig[e].o = "("
        dp += 1
      sinonsi sig[e].o = ")"
        dp -= 1
      sinonsi sig[e].o = "," et dp = 0
        sortir
      finsi
      e += 1
    fintantque
    LIRE_ELEMENT_TABLE(t, sig, k, e - 1)
    k = e + 1
  fintantque
retourner

procedure LIRE_ELEMENT_TABLE(t, sig, d, f)
  si d > f
    retourner
  finsi
  locale u = sig[d].u
  locale k = d
  si u = "CONSTRAINT"
    k = d + 2
    u = sisinon(k <= f, sig[k].u, "")
  finsi
  si u = "PRIMARY" ou u = "UNIQUE"
    locale cl = (u = "PRIMARY")
    locale m = k + 1
    tantque m <= f et sig[m].o <> "("
      si sig[m].u = "NONCLUSTERED"
        cl = faux
      sinonsi sig[m].u = "CLUSTERED"
        cl = vrai
      finsi
      m += 1
    fintantque
    si m <= f
      locale fe = FIN_PARENTHESE(sig, m)
      locale nm = sisinon(sig[d].u = "CONSTRAINT", NOM_NU(sig[d + 1].o), sisinon(u = "PRIMARY", "PK_", "UQ_") + t.nom)
      AJOUTER_INDEX(t, {nom = nm, cluster = cl, unique = vrai, pk = (u = "PRIMARY"), cles = LISTE_COLONNES(sig, m + 1, fe - 1), ;
                        inclus = {}, filtre = ""})
    finsi
    retourner
  finsi
  si u = "INDEX" et k + 1 <= f
    && index en ligne : INDEX ix [UNIQUE] [CLUSTERED|NONCLUSTERED] (cols)
    locale nm = NOM_NU(sig[k + 1].o)
    locale cl = faux, un = faux
    locale m = k + 2
    tantque m <= f et sig[m].o <> "("
      si sig[m].u = "CLUSTERED"
        cl = vrai
      sinonsi sig[m].u = "UNIQUE"
        un = vrai
      finsi
      m += 1
    fintantque
    si m <= f
      locale fe = FIN_PARENTHESE(sig, m)
      AJOUTER_INDEX(t, {nom = nm, cluster = cl, unique = un, pk = faux, cles = LISTE_COLONNES(sig, m + 1, fe - 1), ;
                        inclus = {}, filtre = ""})
    finsi
    retourner
  finsi
  si contient({"FOREIGN", "CHECK", "PERIOD"}, u)
    retourner
  finsi
  && colonne : nom type [NULL | NOT NULL] [IDENTITY] [PRIMARY KEY [NONCLUSTERED]] [UNIQUE] …
  si sig[d].k <> "W" et sig[d].k <> "I"
    retourner
  finsi
  locale nom = NOM_NU(sig[d].o)
  locale ty = nul
  si d + 1 <= f et sig[d + 1].u <> "AS"
    ty = TYPE_A(sig, d + 1)
  finsi
  locale c = AJOUTER_COLONNE(t, nom, ty)
  locale m = sisinon(ty = nul, d + 1, ty.fin + 1)
  tantque m <= f
    locale w = sig[m].u
    si w = "NOT" et m + 1 <= f et sig[m + 1].u = "NULL"
      c.nullable = faux
      m += 1
    sinonsi w = "IDENTITY"
      c.identite = vrai
    sinonsi w = "PRIMARY"
      c.nullable = faux
      locale cl = vrai
      si m + 2 <= f et sig[m + 2].u = "NONCLUSTERED"
        cl = faux
      finsi
      AJOUTER_INDEX(t, {nom = "PK_" + t.nom, cluster = cl, unique = vrai, pk = vrai, cles = {{col = nom, desc = faux}}, ;
                        inclus = {}, filtre = ""})
    sinonsi w = "UNIQUE"
      AJOUTER_INDEX(t, {nom = "UQ_" + t.nom + "_" + nom, cluster = faux, unique = vrai, pk = faux, ;
                        cles = {{col = nom, desc = faux}}, inclus = {}, filtre = ""})
    finsi
    m += 1
  fintantque
retourner

procedure AJOUTER_INDEX(t, x)
  && remplace un index de même nom
  pour i = 1 a #t.index
    si majuscule(t.index[i].nom) = majuscule(x.nom)
      t.index[i] = x
      retourner
    finsi
  suivant
  inserer(t.index, x)
retourner

fonction LIRE_CREATE_TABLE(S, sig, i)
  locale nm = LIRE_NOM(sig, i)
  si nm = nul
    retourner i + 1
  finsi
  locale p = nm.parties
  locale t = TABLE_SCHEMA(S, sisinon(#p >= 2, p[#p - 1], "dbo"), p[#p], vrai)
  locale k = nm.fin + 1
  si k <= #sig et sig[k].o = "("
    locale fe = FIN_PARENTHESE(sig, k)
    LIRE_CORPS_TABLE(t, sig, k + 1, fe - 1)
    retourner fe + 1
  finsi
retourner k

fonction LIRE_CREATE_INDEX(S, sig, i, unique, cluster, colstore)
  && CREATE … INDEX nom ON table (cols) [INCLUDE (cols)] [WHERE filtre] [WITH (…)] [ON …]
  locale n = #sig
  si i + 2 > n
    retourner n + 1
  finsi
  locale nomx = NOM_NU(sig[i].o)
  si sig[i + 1].u <> "ON"
    retourner i + 1
  finsi
  locale nm = LIRE_NOM(sig, i + 2)
  si nm = nul
    retourner i + 2
  finsi
  locale p = nm.parties
  locale t = TABLE_SCHEMA(S, sisinon(#p >= 2, p[#p - 1], "dbo"), p[#p], vrai)
  locale k = nm.fin + 1
  locale x = {nom = nomx, cluster = cluster, unique = unique, pk = commencepar(majuscule(nomx), "PK"), cles = {}, ;
              inclus = {}, filtre = "", colstore = colstore}
  si k <= n et sig[k].o = "("
    locale fe = FIN_PARENTHESE(sig, k)
    x.cles = LISTE_COLONNES(sig, k + 1, fe - 1)
    k = fe + 1
  finsi
  si k <= n et sig[k].u = "INCLUDE" et k + 1 <= n et sig[k + 1].o = "("
    locale fe = FIN_PARENTHESE(sig, k + 1)
    pour chaque c dans LISTE_COLONNES(sig, k + 2, fe - 1)
      inserer(x.inclus, c.col)
    suivant
    k = fe + 1
  finsi
  si k <= n et sig[k].u = "WHERE"
    locale f = k + 1
    locale m = {}
    tantque f <= n et non contient({"WITH", "ON", ";", "CREATE", "ALTER", "GO"}, sig[f].u)
      inserer(m, sig[f].o)
      f += 1
    fintantque
    x.filtre = joindre(m, " ")
    k = f
  finsi
  si colstore
    && un index columnstore n'aide pas les recherches ponctuelles : gardé pour l'information
    x.cles = {}
  finsi
  AJOUTER_INDEX(t, x)
retourner k

fonction LIRE_ALTER_TABLE(S, sig, i)
  locale nm = LIRE_NOM(sig, i)
  si nm = nul
    retourner i + 1
  finsi
  locale p = nm.parties
  locale t = TABLE_SCHEMA(S, sisinon(#p >= 2, p[#p - 1], "dbo"), p[#p], vrai)
  locale k = nm.fin + 1
  si k <= #sig et sig[k].u = "ADD"
    && jusqu'à la fin de l'instruction
    locale f = k + 1
    locale dp = 0
    tantque f <= #sig
      si sig[f].o = "("
        dp += 1
      sinonsi sig[f].o = ")"
        dp -= 1
        si dp = 0
          sortir
        finsi
      sinonsi dp = 0 et (sig[f].o = ";" ou contient({"CREATE", "ALTER", "GO"}, sig[f].u))
        f -= 1
        sortir
      finsi
      f += 1
    fintantque
    LIRE_ELEMENT_TABLE(t, sig, k + 1, min(f, #sig))
    retourner f + 1
  finsi
retourner k

&&
&& Utilitaires sur les index
&&

fonction CLES_CLUSTER(t)
  pour chaque x dans t.index
    si x.cluster
      locale r = {}
      pour chaque c dans x.cles
        inserer(r, majuscule(c.col))
      suivant
      retourner r
    finsi
  suivant
retourner {}

fonction A_CLUSTER(t)
  pour chaque x dans t.index
    si x.cluster
      retourner vrai
    finsi
  suivant
retourner faux

fonction DESCRIPTION_INDEX(x)
  locale cl = {}
  pour chaque c dans x.cles
    inserer(cl, c.col + sisinon(c.desc, " DESC", ""))
  suivant
  locale s = sisinon(x.cluster, "CLUSTERED", "NONCLUSTERED") + " (" + joindre(cl, ", ") + ")"
  si #x.inclus > 0
    s = s + " INCLUDE (" + joindre(x.inclus, ", ") + ")"
  finsi
  si x.filtre <> ""
    s = s + " WHERE " + x.filtre
  finsi
retourner s

&&
&& Schéma depuis un projet Atlas SQL (atlas.duckdb) : produit le DDL équivalent
&&

fonction ATLAS_ATTACHER(chemin)
  && rend "" ou le message d'erreur
  essayer
    requete("detach database if exists atl")
  capturer e
  finessayer
  essayer
    requete("attach '" + remplacertexte(chemin, "'", "''") + "' as atl (read_only)")
  capturer e
    retourner texte(e)
  finessayer
retourner ""

fonction ATLAS_BASES()
retourner requete("select serveur, base, count(*) as n from atl.objets where genre = 'TABLE' " + ;
                  "group by serveur, base order by serveur, base")

fonction ATLAS_MODULES()
retourner requete("select id, serveur, base, sch, nom, genre, length(definition) as taille from atl.objets " + ;
                  "where definition is not null and genre in ('PROCEDURE', 'FONCTION', 'DECLENCHEUR', 'VUE') " + ;
                  "order by serveur, base, sch, nom")

fonction ATLAS_DEFINITION(id)
retourner valeursql("select definition from atl.objets where id = ?", id)

fonction ATLAS_DDL(serveur, nom_base)
  && DDL des tables d'une base d'Atlas : colonnes, clés, index, volumétrie, distincts
  locale nl = car(10)
  locale out = {"-- Schéma importé d'Atlas SQL : " + serveur + " › " + nom_base + " (" + date() + ")", ""}
  locale tables = requete("select sch, nom, lignes from atl.objets where genre = 'TABLE' and serveur = ? and base = ? " + ;
                          "order by sch, nom", {serveur, nom_base})
  locale cols = requete("select sch, table_nom, nom, type_sql, longueur, prec, echelle, nullable, pk, identite, distincts " + ;
                        "from atl.colonnes where serveur = ? and base = ? order by sch, table_nom, ordre", {serveur, nom_base})
  locale idx = requete("select sch, parent_nom, nom, definition, coalesce(detail, '') as detail from atl.objets " + ;
                       "where genre = 'INDEX' and serveur = ? and base = ? order by sch, parent_nom, nom", {serveur, nom_base})
  locale parT = {}
  pour chaque c dans cols
    locale k = majuscule(c.sch + "." + c.table_nom)
    si parT[k] = nul
      parT[k] = {}
    finsi
    inserer(parT[k], c)
  suivant
  locale parI = {}
  pour chaque x dans idx
    locale k = majuscule(x.sch + "." + x.parent_nom)
    si parI[k] = nul
      parI[k] = {}
    finsi
    inserer(parI[k], x)
  suivant
  pour chaque t dans tables
    locale k = majuscule(t.sch + "." + t.nom)
    inserer(out, "CREATE TABLE [" + t.sch + "].[" + t.nom + "] (")
    locale lc = parT[k] ou {}
    locale pk = {}
    pour i = 1 a #lc
      locale c = lc[i]
      inserer(out, "  [" + c.nom + "] " + TYPE_TEXTE_ATLAS(c) + sisinon(c.nullable = faux, " NOT NULL", " NULL") + ;
                   sisinon(i < #lc, ",", ""))
      si c.pk = vrai
        inserer(pk, "[" + c.nom + "]")
      finsi
    suivant
    inserer(out, ");")
    si t.lignes <> nul
      inserer(out, "-- @lignes " + t.sch + "." + t.nom + " " + chaine(t.lignes))
    finsi
    pour chaque c dans lc
      si c.distincts <> nul et c.distincts > 0
        inserer(out, "-- @distincts " + t.sch + "." + t.nom + "." + c.nom + " " + chaine(c.distincts))
      finsi
    suivant
    locale apk = faux
    pour chaque x dans parI[k] ou {}
      locale defn = x.definition ou ""
      locale p1 = position("(", defn)
      si p1 > 0
        locale genre = majuscule(gauche(defn, p1 - 1))
        si contient(genre, "COLUMNSTORE")
          inserer(out, "CREATE " + rogner(genre) + " INDEX [" + x.nom + "] ON [" + t.sch + "].[" + t.nom + "] " + souschaine(defn, p1) + ";")
        sinon
          locale un = commencepar(majuscule(x.nom), "PK") ou commencepar(majuscule(x.nom), "UQ") ou commencepar(majuscule(x.nom), "UX")
          inserer(out, "CREATE " + sisinon(un, "UNIQUE ", "") + rogner(genre) + " INDEX [" + x.nom + "] ON [" + t.sch + "].[" + ;
                       t.nom + "] " + souschaine(defn, p1) + ";")
          si commencepar(majuscule(x.nom), "PK")
            apk = vrai
          finsi
        finsi
      finsi
    suivant
    si non apk et #pk > 0
      inserer(out, "ALTER TABLE [" + t.sch + "].[" + t.nom + "] ADD CONSTRAINT [PK_" + t.nom + "] PRIMARY KEY CLUSTERED (" + joindre(pk, ", ") + ");")
    finsi
    inserer(out, "")
  suivant
retourner joindre(out, nl)

fonction TYPE_TEXTE_ATLAS(c)
  locale ty = minuscule(c.type_sql ou "sql_variant")
  si contient({"varchar", "char", "varbinary", "binary", "nvarchar", "nchar"}, ty)
    si c.longueur = nul
      retourner ty
    finsi
    retourner ty + "(" + sisinon(c.longueur < 0, "max", chaine(c.longueur)) + ")"
  finsi
  si (ty = "decimal" ou ty = "numeric") et c.prec <> nul
    retourner ty + "(" + chaine(c.prec) + ", " + chaine(c.echelle ou 0) + ")"
  finsi
retourner ty

&&
&& Script de collecte à exécuter dans SSMS (résultat à coller dans l'onglet Schéma)
&&

fonction SCRIPT_COLLECTE(tables)
  locale nl = car(10)
  locale filtre = ""
  si tables <> nul et #tables > 0
    locale l = {}
    pour chaque t dans tables
      inserer(l, "N'" + remplacertexte(t, "'", "''") + "'")
    suivant
    filtre = "  AND t.name IN (" + joindre(l, ", ") + ")" + nl
  finsi
  locale s = {}
  inserer(s, "/* Optimiseur T-SQL Lexis+ : collecte du schéma (SQL Server 2017 ou plus récent).")
  inserer(s, "   Exécuter dans la base concernée (SSMS : Ctrl+T, résultats en texte, ou copier la colonne")
  inserer(s, "   de la grille), puis coller le résultat dans l'onglet « Schéma » de l'optimiseur.")
  inserer(s, "   Résultats en texte : régler d'abord Outils > Options > Résultats de la requête > SQL Server >")
  inserer(s, "   Résultats au format texte > Nombre maximal de caractères affichés = 8192 (256 par défaut).")
  inserer(s, "   Lecture seule : catalogue système uniquement. */")
  inserer(s, "SET NOCOUNT ON;")
  inserer(s, "SELECT x.ligne AS [-- schéma]")
  inserer(s, "FROM (")
  inserer(s, "  SELECT s.name AS sch, t.name AS tb, 0 AS ord, 0 AS sous,")
  inserer(s, "         CAST(N'CREATE TABLE ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name) + N' (' AS nvarchar(max)) AS ligne")
  inserer(s, "  FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id")
  inserer(s, "  WHERE t.is_ms_shipped = 0" + sisinon(filtre = "", "", nl + rognerd(filtre)))
  inserer(s, "  UNION ALL")
  inserer(s, "  SELECT s.name, t.name, 1, c.column_id,")
  inserer(s, "         N'  ' + QUOTENAME(c.name) + N' ' + ty.name +")
  inserer(s, "         CASE WHEN ty.name IN (N'varchar', N'char', N'varbinary', N'binary')")
  inserer(s, "                THEN N'(' + CASE WHEN c.max_length = -1 THEN N'max' ELSE CAST(c.max_length AS nvarchar(10)) END + N')'")
  inserer(s, "              WHEN ty.name IN (N'nvarchar', N'nchar')")
  inserer(s, "                THEN N'(' + CASE WHEN c.max_length = -1 THEN N'max' ELSE CAST(c.max_length / 2 AS nvarchar(10)) END + N')'")
  inserer(s, "              WHEN ty.name IN (N'decimal', N'numeric')")
  inserer(s, "                THEN N'(' + CAST(c.precision AS nvarchar(5)) + N', ' + CAST(c.scale AS nvarchar(5)) + N')'")
  inserer(s, "              ELSE N'' END +")
  inserer(s, "         CASE WHEN c.is_nullable = 1 THEN N' NULL' ELSE N' NOT NULL' END + N','")
  inserer(s, "  FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id")
  inserer(s, "  JOIN sys.columns c ON c.object_id = t.object_id")
  inserer(s, "  JOIN sys.types ty ON ty.user_type_id = c.user_type_id")
  inserer(s, "  WHERE t.is_ms_shipped = 0" + sisinon(filtre = "", "", nl + rognerd(filtre)))
  inserer(s, "  UNION ALL")
  inserer(s, "  SELECT s.name, t.name, 2, 0, N');'")
  inserer(s, "  FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id")
  inserer(s, "  WHERE t.is_ms_shipped = 0" + sisinon(filtre = "", "", nl + rognerd(filtre)))
  inserer(s, "  UNION ALL")
  inserer(s, "  SELECT s.name, t.name, 3, 0, N'-- @lignes ' + s.name + N'.' + t.name + N' ' +")
  inserer(s, "         CAST((SELECT SUM(p.rows) FROM sys.partitions p WHERE p.object_id = t.object_id AND p.index_id IN (0, 1)) AS nvarchar(20))")
  inserer(s, "  FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id")
  inserer(s, "  WHERE t.is_ms_shipped = 0" + sisinon(filtre = "", "", nl + rognerd(filtre)))
  inserer(s, "  UNION ALL")
  inserer(s, "  SELECT s.name, t.name, 4, i.index_id,")
  inserer(s, "         N'CREATE ' + CASE WHEN i.is_unique = 1 THEN N'UNIQUE ' ELSE N'' END + i.type_desc COLLATE DATABASE_DEFAULT +")
  inserer(s, "         N' INDEX ' + QUOTENAME(i.name) + N' ON ' + QUOTENAME(s.name) + N'.' + QUOTENAME(t.name) + N' (' +")
  inserer(s, "         ISNULL((SELECT STRING_AGG(QUOTENAME(c.name) + CASE WHEN ic.is_descending_key = 1 THEN N' DESC' ELSE N'' END, N', ')")
  inserer(s, "                   WITHIN GROUP (ORDER BY ic.key_ordinal)")
  inserer(s, "                 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id")
  inserer(s, "                 WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal > 0), N'') + N')' +")
  inserer(s, "         ISNULL(N' INCLUDE (' + (SELECT STRING_AGG(QUOTENAME(c.name), N', ')")
  inserer(s, "                 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id")
  inserer(s, "                 WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 1) + N')', N'') +")
  inserer(s, "         ISNULL(N' WHERE ' + i.filter_definition, N'') + N';'")
  inserer(s, "  FROM sys.indexes i JOIN sys.tables t ON t.object_id = i.object_id")
  inserer(s, "  JOIN sys.schemas s ON s.schema_id = t.schema_id")
  inserer(s, "  WHERE t.is_ms_shipped = 0 AND i.index_id > 0 AND i.is_hypothetical = 0" + sisinon(filtre = "", "", nl + rognerd(filtre)))
  inserer(s, "  UNION ALL")
  inserer(s, "  -- valeurs distinctes estimées des colonnes en tête d'une statistique (histogramme)")
  inserer(s, "  SELECT s.name, t.name, 5, st.stats_id,")
  inserer(s, "         N'-- @distincts ' + s.name + N'.' + t.name + N'.' + c.name + N' ' + CAST(CAST(h.nd AS bigint) AS nvarchar(20))")
  inserer(s, "  FROM sys.stats st JOIN sys.tables t ON t.object_id = st.object_id")
  inserer(s, "  JOIN sys.schemas s ON s.schema_id = t.schema_id")
  inserer(s, "  JOIN sys.stats_columns sc ON sc.object_id = st.object_id AND sc.stats_id = st.stats_id AND sc.stats_column_id = 1")
  inserer(s, "  JOIN sys.columns c ON c.object_id = sc.object_id AND c.column_id = sc.column_id")
  inserer(s, "  CROSS APPLY (SELECT SUM(hh.distinct_range_rows) + COUNT(*) AS nd")
  inserer(s, "               FROM sys.dm_db_stats_histogram(st.object_id, st.stats_id) hh) h")
  inserer(s, "  WHERE t.is_ms_shipped = 0 AND h.nd IS NOT NULL" + sisinon(filtre = "", "", nl + rognerd(filtre)))
  inserer(s, ") x")
  inserer(s, "ORDER BY x.sch, x.tb, x.ord, x.sous;")
retourner joindre(s, nl)
