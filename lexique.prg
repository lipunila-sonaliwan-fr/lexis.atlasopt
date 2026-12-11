&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : découpage lexical sans perte et découpage en instructions.
&&
&& Le texte est découpé par une expression régulière DuckDB (même principe que
&& sqlanalyse.prg d'Atlas SQL) mais les blancs et les commentaires sont gardés :
&& la concaténation des jetons redonne exactement le texte d'origine. La réécriture
&& travaille donc par remplacement de plages de jetons, sans toucher à la mise en
&& page du reste du code.
&&
&& Jeton : {o = texte, u = MAJUSCULES, k = genre, l = ligne, c = colonne, p = rang}
&& genres : B blanc, C commentaire, S chaîne, I [identifiant], W mot, V @variable,
&&          T #table, N nombre, P symbole

fonction REGEX_JETONS()
retourner "(\s+|--[^\n]*|/\*(?s:.*?)\*/|N?'(?:[^']|'')*'|\[[^\]]*\]|\"[^\"\n]*\"|@@?[\w$#]+|##?[\w$#]+|" + ;
  "[A-Za-z_\x{00C0}-\x{024F}][\w$#\x{00C0}-\x{024F}]*|0[xX][0-9A-Fa-f]*|[0-9]+(?:\.[0-9]*)?(?:[eE][-+]?[0-9]+)?|\.[0-9]+|" + ;
  "<>|!=|>=|<=|!<|!>|\+=|-=|\*=|/=|%=|&=|\|=|\^=|::|[^\s\w]|.)"

fonction JETONS(texte)
  && liste complète (sans perte) des jetons d'un texte
  locale re = remplacertexte(REGEX_JETONS(), "'", "''")
  locale r = requete("select unnest(regexp_extract_all(?::varchar, '" + re + "')) as t", {texte})
  locale toks = {}
  locale l = 1, c = 1
  locale nl = car(10)
  pour chaque x dans r
    locale o = x.t
    locale j = {o = o, u = majuscule(o), k = GENRE_JETON(o), l = l, c = c, p = #toks + 1}
    inserer(toks, j)
    && position du jeton suivant
    si j.k = "B" ou j.k = "C" ou j.k = "S" ou j.k = "I"
      locale morceaux = decouper(o, nl)
      si #morceaux > 1
        l += #morceaux - 1
        c = #morceaux[#morceaux] + 1
      sinon
        c += #o
      finsi
    sinon
      c += #o
    finsi
  suivant
retourner toks

fonction GENRE_JETON(o)
  locale c1 = gauche(o, 1)
  locale cd = code(o, 1)
  si rogner(o) = ""
    retourner "B"
  finsi
  si commencepar(o, "--") ou commencepar(o, "/*")
    retourner "C"
  finsi
  si c1 = "'" ou (commencepar(majuscule(o), "N'") et #o > 1)
    retourner "S"
  finsi
  si c1 = "[" ou c1 = car(34)
    retourner "I"
  finsi
  si c1 = "@"
    retourner "V"
  finsi
  si c1 = "#" et #o > 1
    retourner "T"
  finsi
  si (cd >= 48 et cd <= 57) ou (c1 = "." et #o > 1)
    retourner "N"
  finsi
  si c1 = "_" ou (cd >= 65 et cd <= 90) ou (cd >= 97 et cd <= 122) ou (cd >= 192 et cd <= 591)
    retourner "W"
  finsi
retourner "P"

fonction SIGNIFICATIFS(toks)
  locale s = {}
  pour chaque j dans toks
    si j.k <> "B" et j.k <> "C"
      inserer(s, j)
    finsi
  suivant
retourner s

fonction TEXTE_PLAGE(toks, p1, p2)
  && texte d'origine des jetons p1..p2 (rangs dans la liste complète)
  locale m = {}
  pour i = max(1, p1) a min(p2, #toks)
    inserer(m, toks[i].o)
  suivant
retourner joindre(m, "")

fonction NOM_NU(o)
  && [Nom] ou "Nom" -> Nom
  si (commencepar(o, "[") et finitpar(o, "]")) ou (commencepar(o, car(34)) et finitpar(o, car(34)) et #o > 1)
    retourner souschaine(o, 2, #o - 2)
  finsi
retourner o

fonction CLE_NOM(o)
retourner majuscule(NOM_NU(o))

fonction INDENTATION(toks, p)
  && blancs en tête de la ligne du jeton p
  locale i = p - 1
  tantque i >= 1
    locale o = toks[i].o
    si toks[i].k = "B" et contient(o, car(10))
      locale m = decouper(o, car(10))
      retourner remplacertexte(m[#m], car(13), "")
    finsi
    si toks[i].k <> "B"
      && un autre jeton sur la même ligne avant : on cherche plus haut
      i -= 1
      boucler
    finsi
    i -= 1
  fintantque
  si p > 1 et toks[1].k = "B"
    retourner toks[1].o
  finsi
retourner ""

&&
&& Vocabulaire
&&

fonction ENSEMBLE(liste)
  locale e = {}
  pour chaque m dans liste
    e[m] = vrai
  suivant
retourner e

fonction DEBUTS()
retourner ENSEMBLE({"SELECT", "INSERT", "UPDATE", "DELETE", "MERGE", "EXEC", "EXECUTE", "DECLARE", "SET", "IF", ;
  "ELSE", "WHILE", "BEGIN", "END", "RETURN", "RAISERROR", "THROW", "PRINT", "OPEN", "FETCH", "CLOSE", ;
  "DEALLOCATE", "CREATE", "ALTER", "DROP", "TRUNCATE", "WITH", "BREAK", "CONTINUE", "COMMIT", "ROLLBACK", ;
  "GOTO", "WAITFOR", "USE", "GO", "SAVE", "BULK", "GRANT", "REVOKE", "DENY", "ENABLE", "DISABLE"})

fonction MOTS_RESERVES()
retourner ENSEMBLE({"SELECT", "FROM", "WHERE", "JOIN", "INNER", "LEFT", "RIGHT", "FULL", "OUTER", "CROSS", "ON", ;
  "AND", "OR", "NOT", "AS", "GROUP", "BY", "ORDER", "HAVING", "UNION", "ALL", "INTO", "VALUES", "SET", "WITH", ;
  "NOLOCK", "APPLY", "OUTPUT", "WHEN", "THEN", "ELSE", "END", "CASE", "IS", "NULL", "IN", "EXISTS", "TOP", ;
  "DISTINCT", "OPTION", "PIVOT", "UNPIVOT", "USING", "MATCHED", "BETWEEN", "LIKE", "EXCEPT", "INTERSECT", "FOR", ;
  "WHILE", "IF", "BEGIN", "RETURN", "DECLARE", "EXEC", "EXECUTE", "UPDATE", "DELETE", "INSERT", "MERGE", "TABLE", ;
  "OVER", "PARTITION", "ROWS", "RANGE", "OFFSET", "FETCH", "NEXT", "ONLY", "TABLESAMPLE", "GO", "WAITFOR", ;
  "ASC", "DESC", "PERCENT", "TIES", "UNBOUNDED", "PRECEDING", "FOLLOWING", "CURRENT", "ROW", "COLLATE", ;
  "DEFAULT", "TRUE", "FALSE", "CURRENT_TIMESTAMP", "CURRENT_USER", "SESSION_USER", "SYSTEM_USER", "USER", ;
  "ESCAPE", "WITHIN", "RECOMPILE", "MAXDOP", "HOLDLOCK", "UPDLOCK", "ROWLOCK", "READPAST", "TABLOCK", ;
  "TABLOCKX", "PAGLOCK", "XLOCK", "SERIALIZABLE", "READUNCOMMITTED", "READCOMMITTED", "REPEATABLEREAD", ;
  "FORCESEEK", "FORCESCAN", "NOEXPAND", "INDEX", "LOOP", "HASH", "REMOTE", "XML", "JSON", "PATH", "RAW", "AUTO", ;
  "ELEMENTS", "ROOT", "TYPE", "OF", "SOURCE", "TARGET", "INSERTED", "DELETED", "CURSOR", "KEY", "PRIMARY", ;
  "CONSTRAINT", "REFERENCES", "FOREIGN", "CHECK", "UNIQUE", "CLUSTERED", "NONCLUSTERED", "IDENTITY", "NOCOUNT", ;
  "TRAN", "TRANSACTION", "COMMIT", "ROLLBACK", "TRY", "CATCH", "OPTIMIZE", "UNKNOWN", "FAST", "FORCE", "ORDER", ;
  "NOWAIT", "SNAPSHOT", "GLOBAL", "LOCAL", "STATIC", "KEYSET", "DYNAMIC", "FAST_FORWARD", "FORWARD_ONLY", ;
  "READ_ONLY", "SCROLL_LOCKS", "OPTIMISTIC", "TYPE_WARNING", "SCROLL"})

fonction PARTIES_DATE()
retourner ENSEMBLE({"YEAR", "YY", "YYYY", "QUARTER", "QQ", "Q", "MONTH", "MM", "M", "DAYOFYEAR", "DY", "Y", "DAY", ;
  "DD", "D", "WEEK", "WK", "WW", "WEEKDAY", "DW", "HOUR", "HH", "MINUTE", "MI", "N", "SECOND", "SS", "S", ;
  "MILLISECOND", "MS", "MICROSECOND", "MCS", "NANOSECOND", "NS", "ISO_WEEK", "ISOWK", "ISOWW", "TZOFFSET", "TZ"})

fonction FONCTIONS_PARTIE_DATE()
retourner ENSEMBLE({"DATEADD", "DATEDIFF", "DATEDIFF_BIG", "DATEPART", "DATENAME", "DATETRUNC", "DATE_BUCKET"})

&&
&& Découpage en instructions (T-SQL n'impose pas le « ; »), repris d'Atlas SQL.
&& Chaque instruction : {toks (jetons significatifs), kw, l1, l2, entete, vue, dp}
&&

fonction INSTRUCTIONS(sig)
  locale debuts = DEBUTS()
  locale liste = {}
  locale cur = INSTR_VIDE()
  locale dp = 0, cd = 0
  locale n = #sig
  locale i = 1
  tantque i <= n
    locale j = sig[i]
    locale u = j.u
    locale prec = sisinon(#cur.toks > 0, cur.toks[#cur.toks].u, "")
    si j.o = "("
      dp += 1
    sinonsi j.o = ")"
      dp = max(0, dp - 1)
    finsi
    si u = "CASE" et j.k = "W"
      cd += 1
    finsi
    locale coupe = faux
    si j.o = ";" et dp = 0
      si #cur.toks > 0
        cur.pv = j.p
        inserer(liste, cur)
      finsi
      cur = INSTR_VIDE()
      cd = 0
      i += 1
      boucler
    finsi
    si u = "END" et j.k = "W" et cd > 0
      cd -= 1
    sinonsi j.k = "W" et dp = 0 et cd = 0 et debuts[u] <> nul et #cur.toks > 0
      coupe = non CONTINUE_INSTR(cur, u, prec, sig, i)
    finsi
    && en-tête CREATE PROCEDURE / FUNCTION / TRIGGER / VIEW : coupé après le AS
    si coupe = faux et cur.entete et u = "AS" et j.k = "W" et dp = 0 et prec <> "EXECUTE" et prec <> "EXEC" et i < n
      locale suiv = sig[i + 1].u
      si debuts[suiv] <> nul ou suiv = "RETURN" ou cur.vue
        inserer(cur.toks, j)
        cur.l2 = j.l
        inserer(liste, cur)
        cur = INSTR_VIDE()
        i += 1
        boucler
      finsi
    finsi
    si coupe
      inserer(liste, cur)
      cur = INSTR_VIDE()
      cd = 0
    finsi
    si #cur.toks = 0
      cur.kw = u
      cur.l1 = j.l
      si u = "CREATE" ou u = "ALTER"
        locale m = i + 1
        si m + 1 <= n et sig[m].u = "OR"
          m += 2
        finsi
        si m <= n
          locale g = sig[m].u
          si g = "PROC" ou g = "PROCEDURE" ou g = "FUNCTION" ou g = "TRIGGER" ou g = "VIEW"
            cur.entete = vrai
            cur.vue = g = "VIEW"
            cur.genre_module = g
          finsi
        finsi
      finsi
    finsi
    inserer(cur.toks, j)
    cur.l2 = j.l
    MARQUER_INSTR(cur, u, dp)
    i += 1
  fintantque
  si #cur.toks > 0
    inserer(liste, cur)
  finsi
  locale num = 0
  pour chaque ins dans liste
    num += 1
    ins.num = num
  suivant
retourner liste

fonction INSTR_VIDE()
retourner {toks = {}, kw = "", l1 = 0, l2 = 0, entete = faux, vue = faux, aselect = faux, aset = faux, ;
           principal = faux, principal_kw = "", wins_sel = faux, pv = 0, genre_module = "", boucle = 0}

procedure MARQUER_INSTR(cur, u, dp)
  si dp = 0
    si u = "SELECT" ou u = "VALUES" ou u = "EXEC" ou u = "EXECUTE"
      cur.aselect = vrai
    finsi
    si u = "SET"
      cur.aset = vrai
    finsi
    si cur.kw = "WITH" et cur.principal et cur.principal_kw = "INSERT" et (u = "SELECT" ou u = "VALUES" ou u = "EXEC")
      cur.wins_sel = vrai
    finsi
    si cur.kw = "WITH" et non cur.principal et (u = "SELECT" ou u = "INSERT" ou u = "UPDATE" ou u = "DELETE" ou u = "MERGE")
      cur.principal = vrai
      cur.principal_kw = u
    finsi
  finsi
retourner

fonction CONTINUE_INSTR(cur, u, prec, sig, i)
  locale kw = cur.kw
  si kw = "MERGE"
    retourner vrai
  finsi
  si prec = "UNION" ou prec = "ALL" ou prec = "EXCEPT" ou prec = "INTERSECT" ou prec = "(" ou prec = "THEN"
    retourner vrai
  finsi
  si prec = "ON" et (u = "DELETE" ou u = "UPDATE")
    retourner vrai
  finsi
  si (prec = "DELETE" ou prec = "UPDATE") et u = "SET"
    retourner vrai
  finsi
  si u = "WITH"
    retourner vrai
  finsi
  si prec = "WITH" et (u = "EXECUTE" ou u = "EXEC")
    retourner vrai
  finsi
  si cur.entete
    retourner vrai
  finsi
  si u = "SELECT"
    si kw = "INSERT" et non cur.aselect
      retourner vrai
    finsi
    si kw = "WITH" et non cur.principal
      retourner vrai
    finsi
    si kw = "WITH" et cur.principal_kw = "INSERT" et cur.wins_sel <> vrai
      retourner vrai
    finsi
    si kw = "DECLARE" et prec = "FOR"
      retourner vrai
    finsi
    si kw = "SET" et prec = "="
      retourner vrai
    finsi
    retourner faux
  finsi
  si u = "EXEC" ou u = "EXECUTE"
    si kw = "INSERT" et non cur.aselect
      retourner vrai
    finsi
    retourner faux
  finsi
  si u = "SET"
    si kw = "UPDATE" et non cur.aset
      retourner vrai
    finsi
    retourner faux
  finsi
  si kw = "WITH" et non cur.principal et (u = "INSERT" ou u = "UPDATE" ou u = "DELETE" ou u = "MERGE")
    retourner vrai
  finsi
  si u = "OPEN" ou u = "CLOSE" ou u = "FETCH"
    si prec = "ROWS" ou prec = "ROW" ou prec = "OFFSET"
      retourner vrai
    finsi
  finsi
retourner faux

&&
&& Modules (CREATE PROCEDURE / FUNCTION / TRIGGER / VIEW) et boucles
&&

procedure STRUCTURER(A)
  && A.instrs : rattache chaque instruction à son module, repère les boucles (WHILE)
  locale mods = {}
  locale mod = {genre = "LOT", nom = "(script)", i1 = 1, i2 = 0, entete = nul, params = {}, cible = ""}
  inserer(mods, mod)
  locale pile = {}             && blocs BEGIN … END : {boucle}
  locale attente_boucle = faux
  locale boucle_simple = faux
  locale profondeur = 0
  pour chaque ins dans A.instrs
    && module
    si ins.entete
      mod = {genre = ins.genre_module, nom = "", i1 = ins.num, i2 = 0, entete = ins, params = {}, cible = ""}
      INFO_ENTETE(mod, ins)
      inserer(mods, mod)
      pile = {}
      profondeur = 0
      attente_boucle = faux
    sinonsi ins.kw = "GO"
      mod = {genre = "LOT", nom = "(script)", i1 = ins.num, i2 = 0, entete = nul, params = {}, cible = ""}
      inserer(mods, mod)
      pile = {}
      profondeur = 0
    finsi
    ins.module = mod
    mod.i2 = ins.num
    && boucles
    locale dans_boucle = profondeur
    si boucle_simple
      dans_boucle += 1
      boucle_simple = faux
    finsi
    si ins.kw = "BEGIN"
      locale s2 = sisinon(#ins.toks >= 2, ins.toks[2].u, "")
      si s2 <> "TRAN" et s2 <> "TRANSACTION" et s2 <> "DISTRIBUTED" et s2 <> "DIALOG" et s2 <> "CONVERSATION"
        inserer(pile, {boucle = attente_boucle})
        si attente_boucle
          profondeur += 1
        finsi
        attente_boucle = faux
      finsi
    sinonsi ins.kw = "END"
      si #pile > 0
        locale b = retirer(pile)
        si b.boucle
          profondeur = max(0, profondeur - 1)
        finsi
      finsi
    sinonsi ins.kw = "WHILE"
      attente_boucle = vrai
    sinon
      si attente_boucle
        && WHILE sans BEGIN : la seule instruction suivante est répétée
        dans_boucle += 1
        attente_boucle = faux
      finsi
    finsi
    ins.boucle = dans_boucle
  suivant
  A.modules = mods
retourner

procedure INFO_ENTETE(mod, ins)
  && nom du module, cible d'un déclencheur, paramètres et leurs types
  locale t = ins.toks
  locale n = #t
  locale i = 2
  si i <= n et t[i].u = "OR"
    i += 2
  finsi
  i += 1                         && PROC / FUNCTION / TRIGGER / VIEW
  locale nm = LIRE_NOM(t, i)
  si nm <> nul
    mod.nom = nm.texte
    mod.parties = nm.parties
    i = nm.fin + 1
  finsi
  si mod.genre = "TRIGGER"
    pour k = i a n
      si t[k].u = "ON"
        locale cb = LIRE_NOM(t, k + 1)
        si cb <> nul
          mod.cible = cb.texte
        finsi
        sortir
      finsi
    suivant
  finsi
  && paramètres : @p type[(…)] [= défaut] [OUTPUT] jusqu'au AS / RETURNS / WITH
  locale k = i
  locale dp = 0
  tantque k <= n
    locale u = t[k].u
    si t[k].o = "("
      dp += 1
    sinonsi t[k].o = ")"
      dp -= 1
    finsi
    si dp <= 1 et (u = "AS" ou u = "RETURNS" ou (u = "WITH" et dp = 0))
      sortir
    finsi
    si t[k].k = "V" et k + 1 <= n
      locale ty = TYPE_A(t, k + 1)
      si ty <> nul
        mod.params[majuscule(t[k].o)] = ty
      finsi
    finsi
    k += 1
  fintantque
retourner

fonction TYPE_A(t, i)
  && type SQL à partir du jeton i : nvarchar(50), decimal(10, 2), dbo.TType, varchar(max)
  && rend {nom, longueur, texte, fin}
  locale n = #t
  si i > n ou (t[i].k <> "W" et t[i].k <> "I")
    retourner nul
  finsi
  si t[i].u = "AS"
    i += 1
    si i > n
      retourner nul
    finsi
  finsi
  locale nm = LIRE_NOM(t, i)
  si nm = nul
    retourner nul
  finsi
  locale r = {nom = majuscule(nm.parties[#nm.parties]), longueur = nul, texte = nm.texte, fin = nm.fin}
  locale k = nm.fin + 1
  si k <= n et t[k].o = "("
    locale args = {}
    locale m = k + 1
    tantque m <= n et t[m].o <> ")"
      si t[m].o <> ","
        inserer(args, t[m].o)
      finsi
      m += 1
    fintantque
    r.texte = r.texte + "(" + joindre(args, ", ") + ")"
    si #args >= 1
      r.longueur = sisinon(majuscule(args[1]) = "MAX", -1, nombre(args[1]))
    finsi
    r.fin = m
  finsi
retourner r

&&
&& Noms qualifiés : [srv].[base].[schéma].[objet], a..b
&& rend {texte, parties (de gauche à droite), fin}
&&

fonction LIRE_NOM(t, i)
  locale n = #t
  si i < 1 ou i > n
    retourner nul
  finsi
  locale j = t[i]
  si j.k <> "W" et j.k <> "I" et j.k <> "T" et j.k <> "V"
    retourner nul
  finsi
  locale parties = {NOM_NU(j.o)}
  locale k = i
  tantque k + 1 <= n et t[k + 1].o = "."
    si k + 2 <= n et t[k + 2].o = "."
      inserer(parties, "")
      k += 1
    sinonsi k + 2 <= n et (t[k + 2].k = "W" ou t[k + 2].k = "I")
      inserer(parties, NOM_NU(t[k + 2].o))
      k += 2
    sinon
      sortir
    finsi
  fintantque
  si k > i et t[k].o = "."
    k += 1
    si k <= n
      inserer(parties, NOM_NU(t[k].o))
    finsi
  finsi
retourner {texte = joindre(parties, "."), parties = parties, fin = k}
