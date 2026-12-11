&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : catalogue des règles, détection et réécritures.
&&
&& Chaque règle a une gravité (critique, majeure, mineure, info) et un mode :
&&   auto     le code est réécrit (équivalence garantie, ou à valider si précisé)
&&   conseil  la correction demande un choix de conception : explication et exemple

fonction CATALOGUE()
  si CATALOGUE_CACHE <> nul
    retourner CATALOGUE_CACHE
  finsi
  locale l = {}
  inserer(l, {id = "R01", titre = "SET NOCOUNT ON absent", categorie = "Réseau", gravite = "mineure", mode = "auto", ;
    conseil = "Chaque instruction renvoie au client un message « n lignes affectées » : trafic réseau inutile et, dans certains pilotes, des jeux de résultats parasites. SET NOCOUNT ON en tête de procédure ou de déclencheur les supprime."})
  inserer(l, {id = "R02", titre = "Fonction appliquée à une colonne filtrée", categorie = "SARGabilité", gravite = "majeure", mode = "conseil", ;
    conseil = "Une fonction autour d'une colonne empêche la recherche dans l'index (seek) : chaque ligne est lue puis calculée. Réécrire le prédicat sur la colonne nue, ou indexer une colonne calculée persistée qui porte l'expression."})
  inserer(l, {id = "R03", titre = "YEAR() / MONTH() sur une colonne date", categorie = "SARGabilité", gravite = "majeure", mode = "auto", ;
    conseil = "YEAR(col) = 2024 oblige à parcourir toute la table. L'intervalle col >= '20240101' AND col < '20250101' est équivalent et permet une recherche par plage dans l'index."})
  inserer(l, {id = "R04", titre = "CAST / CONVERT en date sur une colonne", categorie = "SARGabilité", gravite = "mineure", mode = "auto", ;
    conseil = "CAST(col AS date) = @j reste utilisable par un index, mais l'estimation des lignes est mauvaise (plan inadapté). La plage col >= @j AND col < DATEADD(day, 1, @j) est exacte et bien estimée."})
  inserer(l, {id = "R05", titre = "ISNULL / COALESCE sur une colonne filtrée", categorie = "SARGabilité", gravite = "majeure", mode = "auto", ;
    conseil = "ISNULL(col, x) = @v n'utilise pas l'index. Forme équivalente : (col = @v OR (col IS NULL AND x = @v)), réduite à col = @v quand x et @v sont des constantes différentes."})
  inserer(l, {id = "R06", titre = "LEFT / SUBSTRING au lieu d'un LIKE préfixe", categorie = "SARGabilité", gravite = "majeure", mode = "auto", ;
    conseil = "LEFT(col, 3) = 'ABC' interdit la recherche dans l'index ; col LIKE 'ABC%' est équivalent et donne une recherche par plage."})
  inserer(l, {id = "R07", titre = "DATEDIFF sur une colonne", categorie = "SARGabilité", gravite = "majeure", mode = "auto", ;
    conseil = "DATEDIFF(day, col, GETDATE()) < 30 calcule la différence pour chaque ligne. La borne est déplacée de l'autre côté : col >= DATEADD(day, -29, CAST(GETDATE() AS date)), même résultat (frontières de jours comprises)."})
  inserer(l, {id = "R08", titre = "LEN(col) comparé à 0", categorie = "SARGabilité", gravite = "mineure", mode = "auto", ;
    conseil = "LEN(col) > 0 équivaut à col <> '' (les espaces de fin sont ignorés dans les deux cas) ; LEN(col) = 0 à col = ''."})
  inserer(l, {id = "R09", titre = "UPPER / LOWER / RTRIM sur une colonne", categorie = "SARGabilité", gravite = "majeure", mode = "auto", ;
    conseil = "Avec une collation insensible à la casse (cas par défaut, …_CI_AS), UPPER et LOWER sont inutiles ; RTRIM l'est toujours pour = et <> (les espaces de fin sont ignorés). La colonne nue permet la recherche dans l'index."})
  inserer(l, {id = "R10", titre = "Calcul sur une colonne filtrée", categorie = "SARGabilité", gravite = "mineure", mode = "auto", ;
    conseil = "col + 1 > @x n'utilise pas l'index ; le calcul est reporté de l'autre côté : col > @x - 1."})
  inserer(l, {id = "R11", titre = "LIKE commençant par un joker", categorie = "SARGabilité", gravite = "majeure", mode = "conseil", ;
    conseil = "LIKE '%texte' parcourt tout l'index. Pistes : recherche plein texte (CONTAINS), colonne calculée inversée REVERSE(col) indexée pour les recherches par suffixe, table de n-grammes, ou exiger un préfixe."})
  inserer(l, {id = "R12", titre = "COUNT(*) pour tester l'existence", categorie = "Logique", gravite = "majeure", mode = "auto", ;
    conseil = "IF (SELECT COUNT(*) …) > 0 compte toutes les lignes ; IF EXISTS (SELECT 1 …) s'arrête à la première."})
  inserer(l, {id = "R13", titre = "NOT IN (sous-requête)", categorie = "Logique", gravite = "majeure", mode = "auto", ;
    conseil = "NOT IN est mal optimisé (anti-semi-jointure avec traitement des NULL, souvent un spool) et ne renvoie aucune ligne si la sous-requête contient un NULL. NOT EXISTS donne une anti-semi-jointure directe. Équivalence exacte si les deux colonnes sont NOT NULL ; sinon, vérifier le comportement voulu."})
  inserer(l, {id = "R14", titre = "DISTINCT inutile dans IN / EXISTS", categorie = "Logique", gravite = "mineure", mode = "auto", ;
    conseil = "IN (SELECT DISTINCT …) : le DISTINCT est inutile (semi-jointure) et peut ajouter un tri ou un hachage."})
  inserer(l, {id = "R15", titre = "SELECT *", categorie = "E/S", gravite = "majeure", mode = "auto", ;
    conseil = "SELECT * lit toutes les colonnes : aucun index ne peut être couvrant (recherches de clés), plus de pages et de réseau, et le code casse quand la table change. Lister les colonnes utiles (la liste complète est écrite quand le schéma est connu : à réduire)."})
  inserer(l, {id = "R16", titre = "Curseur", categorie = "Ensembliste", gravite = "majeure", mode = "auto", ;
    conseil = "Un curseur traite les lignes une à une (RBAR) : à remplacer par une instruction ensembliste (UPDATE … FROM … JOIN, INSERT … SELECT, MERGE, fonctions de fenêtrage). À défaut, LOCAL FAST_FORWARD (lecture seule, en avant) est le curseur le moins coûteux."})
  inserer(l, {id = "R17", titre = "Accès aux tables dans une boucle", categorie = "Ensembliste", gravite = "majeure", mode = "conseil", ;
    conseil = "Une requête dans une boucle WHILE est exécutée à chaque tour. Regrouper le traitement en une instruction ensembliste, ou traiter par lots (TOP (n) … OUTPUT) plutôt que ligne à ligne."})
  inserer(l, {id = "R18", titre = "Fonction scalaire utilisateur dans une requête", categorie = "Ensembliste", gravite = "majeure", mode = "conseil", ;
    conseil = "Une fonction scalaire T-SQL est appelée pour chaque ligne et empêche le parallélisme (avant SQL Server 2019 et son « inlining »). La réécrire en fonction table en ligne (RETURNS TABLE AS RETURN SELECT …) appelée par CROSS APPLY, ou intégrer son calcul à la requête."})
  inserer(l, {id = "R19", titre = "Variable table en jointure", categorie = "Plan", gravite = "mineure", mode = "conseil", ;
    conseil = "Une variable table n'a pas de statistiques : l'optimiseur estime 1 ligne (100 depuis SQL Server 2019) et choisit des boucles imbriquées. Au-delà de quelques centaines de lignes, préférer une table temporaire #t (statistiques, index) ou OPTION (RECOMPILE)."})
  inserer(l, {id = "R20", titre = "Requête « attrape-tout » (@p IS NULL OR col = @p)", categorie = "Plan", gravite = "majeure", mode = "auto", ;
    conseil = "Un seul plan sert à toutes les combinaisons de paramètres : il est rarement bon. OPTION (RECOMPILE) fait compiler la requête avec les valeurs réelles (les branches inutiles disparaissent). Pour des appels très fréquents, préférer du SQL dynamique paramétré (sp_executesql) qui n'ajoute que les filtres renseignés."})
  inserer(l, {id = "R21", titre = "OR entre colonnes différentes", categorie = "Plan", gravite = "mineure", mode = "conseil", ;
    conseil = "a = @x OR b = @y empêche souvent la recherche dans un index unique : l'optimiseur parcourt la table. Deux requêtes réunies par UNION (ou UNION ALL si elles sont disjointes), chacune servie par son index, sont généralement bien plus rapides."})
  inserer(l, {id = "R22", titre = "Conversion implicite de type", categorie = "Types", gravite = "critique", mode = "auto", ;
    conseil = "Comparer une colonne varchar à une valeur nvarchar (N'…', paramètre nvarchar) convertit la colonne, ligne par ligne : la recherche dans l'index devient un parcours. La valeur est convertie dans le type de la colonne."})
  inserer(l, {id = "R23", titre = "Jointure entre colonnes de types différents", categorie = "Types", gravite = "majeure", mode = "conseil", ;
    conseil = "Les deux colonnes d'une jointure devraient avoir exactement le même type : sinon l'une est convertie et son index n'est plus utilisable en recherche. Aligner les types dans le modèle."})
  inserer(l, {id = "R24", titre = "Table sans schéma", categorie = "Plan", gravite = "info", mode = "auto", ;
    conseil = "Un nom sans schéma est résolu à chaque exécution selon l'utilisateur ; préfixer par le schéma (dbo.Table) évite cette recherche et favorise la réutilisation des plans."})
  inserer(l, {id = "R25", titre = "Procédure appelée sans schéma ou préfixée sp_", categorie = "Plan", gravite = "mineure", mode = "conseil", ;
    conseil = "EXEC Proc sans schéma : résolution à chaque appel. Le préfixe sp_ fait d'abord chercher la procédure dans master. Écrire EXEC dbo.Proc et renommer les procédures sp_…"})
  inserer(l, {id = "R26", titre = "UNION sans ALL", categorie = "Logique", gravite = "mineure", mode = "conseil", ;
    conseil = "UNION élimine les doublons (tri ou hachage de tout le résultat). Si les branches sont disjointes ou si les doublons sont acceptables, UNION ALL est bien moins coûteux."})
  inserer(l, {id = "R27", titre = "DISTINCT sur une jointure", categorie = "Logique", gravite = "mineure", mode = "conseil", ;
    conseil = "Un DISTINCT qui corrige des doublons créés par une jointure masque souvent un EXISTS : SELECT … FROM a WHERE EXISTS (SELECT 1 FROM b WHERE b.id = a.id) évite de produire puis d'éliminer les doublons."})
  inserer(l, {id = "R28", titre = "ORDER BY NEWID()", categorie = "Plan", gravite = "majeure", mode = "conseil", ;
    conseil = "ORDER BY NEWID() trie toute la table. Pour un échantillon : TABLESAMPLE, ou un tirage sur la clé (WHERE id >= un nombre aléatoire ORDER BY id)."})
  inserer(l, {id = "R29", titre = "@@IDENTITY", categorie = "Logique", gravite = "majeure", mode = "auto", ;
    conseil = "@@IDENTITY renvoie la dernière identité de la session, y compris celle insérée par un déclencheur ; SCOPE_IDENTITY() renvoie celle de la portée courante. Pour plusieurs lignes : OUTPUT INSERTED.id."})
  inserer(l, {id = "R30", titre = "NOLOCK / READUNCOMMITTED", categorie = "Concurrence", gravite = "info", mode = "conseil", ;
    conseil = "NOLOCK lit des données non validées, peut sauter ou doubler des lignes. Pour éviter les blocages lecture/écriture sans ces risques : READ_COMMITTED_SNAPSHOT ON sur la base."})
  inserer(l, {id = "R31", titre = "Déclencheur écrit pour une seule ligne", categorie = "Déclencheur", gravite = "critique", mode = "conseil", ;
    conseil = "SELECT @x = col FROM inserted ne lit qu'une ligne : une instruction qui modifie plusieurs lignes est mal traitée. Écrire le déclencheur de façon ensembliste : INSERT/UPDATE … FROM inserted i JOIN … ."})
  inserer(l, {id = "R32", titre = "Déclencheur sans sortie rapide", categorie = "Déclencheur", gravite = "mineure", mode = "auto", ;
    conseil = "Un déclencheur s'exécute même quand aucune ligne n'est touchée. Un test en tête (IF NOT EXISTS (SELECT 1 FROM inserted) RETURN) évite tout le travail dans ce cas."})
  inserer(l, {id = "R33", titre = "SQL dynamique non paramétré", categorie = "Plan", gravite = "majeure", mode = "conseil", ;
    conseil = "EXEC (@sql) compile un nouveau plan pour chaque valeur concaténée (cache pollué, injection SQL). sp_executesql @sql, N'@p int', @p = @valeur réutilise le plan."})
  inserer(l, {id = "R34", titre = "Sous-requête scalaire corrélée dans le SELECT", categorie = "Ensembliste", gravite = "mineure", mode = "conseil", ;
    conseil = "Une sous-requête dans la liste du SELECT est évaluée pour chaque ligne. Plusieurs sous-requêtes sur la même table : une seule jointure (ou OUTER APPLY) avec agrégation."})
  inserer(l, {id = "R35", titre = "DELETE sans WHERE", categorie = "E/S", gravite = "mineure", mode = "conseil", ;
    conseil = "Vider une table par DELETE journalise chaque ligne. TRUNCATE TABLE est minimalement journalisé (si aucune clé étrangère ne la référence et sans déclencheur à déclencher)."})
  inserer(l, {id = "R36", titre = "COUNT(*) dans une variable puis test", categorie = "Logique", gravite = "mineure", mode = "conseil", ;
    conseil = "SELECT @n = COUNT(*) … puis IF @n > 0 : si le nombre ne sert qu'au test, IF EXISTS (SELECT 1 …) s'arrête à la première ligne trouvée."})
  inserer(l, {id = "R37", titre = "IF EXISTS (SELECT COUNT(*) …)", categorie = "Logique", gravite = "critique", mode = "conseil", ;
    conseil = "SELECT COUNT(*) renvoie toujours une ligne (0 compris) : le test EXISTS est toujours vrai. Écrire IF EXISTS (SELECT 1 FROM … WHERE …)."})
  inserer(l, {id = "R38", titre = "Comparaison texte / nombre", categorie = "Types", gravite = "majeure", mode = "conseil", ;
    conseil = "Une colonne texte comparée à un nombre est convertie en nombre pour chaque ligne (priorité des types) : parcours de l'index, et erreur dès qu'une valeur n'est pas numérique. Comparer à un texte ('123') si la colonne est un code."})
  inserer(l, {id = "R39", titre = "SET ROWCOUNT", categorie = "Plan", gravite = "mineure", mode = "conseil", ;
    conseil = "SET ROWCOUNT est obsolète pour INSERT, UPDATE, DELETE et empêche certaines optimisations ; utiliser TOP (n)."})
  inserer(l, {id = "R40", titre = "Transaction sans SET XACT_ABORT ON", categorie = "Concurrence", gravite = "info", mode = "conseil", ;
    conseil = "Sans XACT_ABORT, une erreur ou un dépassement de délai côté client laisse la transaction ouverte : verrous conservés et blocages en chaîne. SET XACT_ABORT ON en tête de procédure."})
  inserer(l, {id = "R41", titre = "Grand regroupement : index columnstore", categorie = "Index", gravite = "info", mode = "conseil", ;
    conseil = "Les agrégations sur des millions de lignes sans filtre sélectif sont le terrain des index columnstore (compression, traitement par lots) : CREATE NONCLUSTERED COLUMNSTORE INDEX … (colonnes agrégées et regroupées)."})
  inserer(l, {id = "R42", titre = "Index existant redondant", categorie = "Index", gravite = "info", mode = "conseil", ;
    conseil = "Un index dont les clés sont le début des clés d'un autre index est rarement utile : il coûte à chaque écriture. Le supprimer après vérification (sys.dm_db_index_usage_stats) si l'autre index le remplace."})
  inserer(l, {id = "R43", titre = "Index recommandé", categorie = "Index", gravite = "majeure", mode = "conseil", ;
    conseil = "Aucun index existant ne permet une recherche (seek) pour ce prédicat : voir l'onglet Index pour le script."})
  inserer(l, {id = "R44", titre = "Table temporaire sans index", categorie = "Index", gravite = "mineure", mode = "conseil", ;
    conseil = "Une table temporaire jointe ou filtrée après son remplissage gagne à recevoir un index (créé après le chargement), ou une clé primaire déclarée dans son CREATE TABLE."})
  locale r = {}
  pour chaque x dans l
    r[x.id] = x
  suivant
  CATALOGUE_CACHE = {liste = l, parid = r}
retourner CATALOGUE_CACHE

fonction REGLE(id)
retourner CATALOGUE().parid[id]

&&
&& Détection
&&

procedure REGLES(A)
  A.regles_vues = {}
  pour chaque ins dans A.instrs
    REGLES_INSTRUCTION(A, ins)
  suivant
  REGLES_MODULES(A)
  && ordre d'affichage : ligne
  trier(A.constats, @CMP_CONSTAT)
retourner

fonction CMP_CONSTAT(a, b)
  si a.ligne <> b.ligne
    retourner a.ligne < b.ligne
  finsi
retourner a.id < b.id

fonction EST_LITTERAL_NOMBRE(TK, c)
retourner c <> nul et c.d = c.f et TK[c.d].k = "N"

fonction EST_LITTERAL_TEXTE(TK, c)
retourner c <> nul et c.d = c.f et TK[c.d].k = "S"

fonction CONTENU_LITTERAL(o)
  && 'abc' ou N'abc' -> abc
  locale s = o
  si commencepar(majuscule(s), "N'")
    s = souschaine(s, 2)
  finsi
retourner remplacertexte(souschaine(s, 2, #s - 2), "''", "'")

fonction MIROIR(op)
  faire cas
  cas op = "<"
    retourner ">"
  cas op = ">"
    retourner "<"
  cas op = "<="
    retourner ">="
  cas op = ">="
    retourner "<="
  cas op = "!<"
    retourner "!>"
  cas op = "!>"
    retourner "!<"
  fincas
retourner op

fonction NOTE(A, regle)
  si A.options.annoter
    retourner " /* " + regle + " */"
  finsi
retourner ""

fonction PAR(texte, dans_ou)
  si dans_ou
    retourner "(" + texte + ")"
  finsi
retourner texte

fonction TYPE_COL(src, col)
  si src = nul ou src.table = nul
    retourner nul
  finsi
retourner COLONNE(src.table, col)

procedure REGLES_INSTRUCTION(A, ins)
  locale TK = ins.toks
  locale n = #TK
  si n = 0
    retourner
  finsi
  ins.differes = {}
  REGLE_ANNEE_MOIS(A, ins)
  && --- prédicats
  pour chaque t dans ins.preds
    si t.genre = "OU"
      REGLES_OU(A, ins, t)
      pour chaque x dans t.termes
        x.bloc = t.bloc
        x.origine = t.origine
        x.dans_ou = vrai
        REGLES_TERME(A, ins, x)
      suivant
    sinon
      t.dans_ou = faux
      REGLES_TERME(A, ins, t)
    finsi
  suivant
  && --- jetons
  pour i = 1 a n
    locale j = TK[i]
    si j.u = "@@IDENTITY"
      locale c = CONSTAT(A, "R29", ins, i, "@@IDENTITY peut renvoyer l'identité insérée par un déclencheur.")
      c.avant = j.o
      c.apres = "SCOPE_IDENTITY()"
      EDIT(A, c, j.p, j.p, "SCOPE_IDENTITY()" + NOTE(A, "R29"))
    finsi
    si j.u = "NOLOCK" ou j.u = "READUNCOMMITTED"
      si A.regles_vues["R30:" + ins.num] = nul
        A.regles_vues["R30:" + ins.num] = vrai
        CONSTAT(A, "R30", ins, i, "Lecture non validée (" + j.o + ").")
      finsi
    finsi
    si j.u = "UNION" et (i = n ou TK[i + 1].u <> "ALL")
      CONSTAT(A, "R26", ins, i, "UNION élimine les doublons : UNION ALL si les branches sont disjointes.")
    finsi
    si j.u = "NEWID" et i > 2 et i + 2 <= n et TK[i - 1].u = "BY" et TK[i - 2].u = "ORDER"
      CONSTAT(A, "R28", ins, i, "Tri aléatoire de toute la table.")
    finsi
  suivant
  && --- blocs
  pour chaque BL dans ins.blocs
    REGLES_BLOC(A, ins, BL)
  suivant
  && --- réécritures qui englobent les autres (construites avec le texte déjà réécrit)
  pour chaque x dans ins.differes
    REECRIRE_NOT_IN(A, ins, x.t, x.g, x.dr)
  suivant
  && --- instruction
  REGLE_COUNT_EXISTS(A, ins)
  REGLE_CURSEUR(A, ins)
  si ins.kw = "SET" et n >= 2 et TK[2].u = "ROWCOUNT" et n >= 3 et TK[3].o <> "0"
    CONSTAT(A, "R39", ins, 1, "SET ROWCOUNT " + TK[3].o + " : préférer TOP (" + TK[3].o + ").")
  finsi
  si (ins.kw = "EXEC" ou ins.kw = "EXECUTE") et n >= 2
    REGLE_EXEC(A, ins)
  finsi
  && accès aux tables dans une boucle
  si ins.boucle > 0 et contient({"SELECT", "INSERT", "UPDATE", "DELETE", "MERGE", "SET", "IF", "WITH"}, ins.kw)
    locale tables = {}
    pour chaque BL dans ins.blocs
      pour chaque s dans BL.sources
        si s.genre = "table" ou s.genre = "temp"
          inserer(tables, s.nom)
        finsi
      suivant
    suivant
    si #tables > 0 et ins.kw <> "FETCH"
      CONSTAT(A, "R17", ins, 1, ins.kw + " sur " + joindre(DEDOUBLER(tables), ", ") + " exécuté à chaque tour de boucle.")
    finsi
  finsi
  && déclencheur : variable affectée depuis inserted / deleted
  si ins.module.genre = "TRIGGER" et ins.kw = "SELECT"
    pour chaque BL dans ins.blocs
      si BL.i1 = 1
        locale pseudo = faux
        pour chaque s dans BL.sources
          si s.genre = "pseudo"
            pseudo = vrai
          finsi
        suivant
        locale affect = n >= 3 et TK[2].k = "V" et TK[3].o = "="
        si pseudo et affect
          CONSTAT(A, "R31", ins, 1, "Affectation d'une variable depuis inserted/deleted : une seule ligne est traitée.")
        finsi
      finsi
    suivant
  finsi
  && COUNT(*) dans une variable puis test
  si ins.kw = "SELECT" et n >= 7 et TK[2].k = "V" et TK[3].o = "=" et TK[4].u = "COUNT" et TK[5].o = "(" et (TK[6].o = "*" ou TK[6].o = "1")
    locale v = TK[2].u
    locale suiv = nul
    si ins.num < #A.instrs
      suiv = A.instrs[ins.num + 1]
    finsi
    si suiv <> nul et suiv.kw = "IF" et #suiv.toks >= 4
      pour k = 2 a #suiv.toks - 2
        si suiv.toks[k].u = v et contient({">", ">=", "<>", "!=", "="}, suiv.toks[k + 1].o) et suiv.toks[k + 2].k = "N"
          CONSTAT(A, "R36", ins, 4, "Le nombre " + TK[2].o + " ne sert qu'au test de la ligne " + suiv.l1 + ".")
          sortir
        finsi
      suivant
    finsi
  finsi
  && DELETE sans WHERE sur une table permanente
  si ins.kw = "DELETE"
    pour chaque BL dans ins.blocs
      si BL.genre = "DELETE" et BL.clauses.WHERE = nul et BL.cible <> nul et BL.cible.genre = "table" et #BL.sources = 1
        CONSTAT(A, "R35", ins, 1, "DELETE de toute la table " + BL.cible.nom + ".")
      finsi
    suivant
  finsi
retourner

fonction DEDOUBLER(l)
  locale vu = {}
  locale r = {}
  pour chaque x dans l
    si vu[majuscule(x)] = nul
      vu[majuscule(x)] = vrai
      inserer(r, x)
    finsi
  suivant
retourner r

&&
&& Termes (prédicats élémentaires)
&&

procedure REGLES_TERME(A, ins, t)
  locale TK = ins.toks
  si t.g = nul ou t.dr = nul
    retourner
  finsi
  locale g = t.g, dr = t.dr, op = t.op
  && constante à gauche, colonne à droite : on retourne (2024 = YEAR(col))
  si t.genre = "CMP" et g.genre = "const" et contient({"col", "fonc", "arith"}, dr.genre)
    g = t.dr
    dr = t.g
    op = MIROIR(op)
  finsi
  locale BL = t.bloc
  locale src_ok = g.src <> nul et g.src.bloc = BL
  && ---- fonction sur colonne
  si g.genre = "fonc" et src_ok
    locale traite = faux
    si (t.genre = "CMP" ou t.genre = "BETWEEN") et (dr.genre = "const")
      traite = REECRIRE_FONCTION(A, ins, t, g, dr, op)
    sinonsi contient({"IN", "LIKE"}, t.genre) et dr.genre = "const"
      traite = REECRIRE_CASSE(A, ins, t, g, dr, op)
    finsi
    si traite et t.sarg <> nul et g.ref <> nul
      && la colonne est maintenant nue : contrôle des types de la valeur comparée
      REGLES_TYPES(A, ins, t, {genre = "col", src = g.src, col = g.col, ref = g.ref, d = g.ref.i, f = g.ref.f}, dr, op)
    finsi
    si non traite et A.regles_vues["F:" + ins.num + ":" + t.d] = nul
      A.regles_vues["F:" + ins.num + ":" + t.d] = vrai
      si g.udf
        CONSTAT(A, "R18", ins, g.d, "Fonction " + g.fonc + " appliquée à " + g.col + " dans le " + t.origine + ".")
      sinon
        locale c = CONSTAT(A, "R02", ins, g.d, g.fonc + "(" + g.col + ") dans le " + t.origine + " : pas de recherche dans l'index sur " + g.col + ".")
        c.avant = TXT(A, ins, t.d, t.f)
      finsi
    finsi
    retourner
  finsi
  && ---- calcul sur colonne
  si g.genre = "arith" et src_ok et t.genre = "CMP" et dr.genre = "const" et A.options.sargable
    REECRIRE_ARITH(A, ins, t, g, dr, op)
    retourner
  finsi
  si g.genre <> "col"
    retourner
  finsi
  && ---- LIKE '%…'
  si t.genre = "LIKE" et dr.genre = "const" et dr.d <= dr.f
    locale premier = TK[dr.d]
    si premier.k = "S"
      locale contenu = CONTENU_LITTERAL(premier.o)
      si commencepar(contenu, "%") ou commencepar(contenu, "_")
        CONSTAT(A, "R11", ins, dr.d, "LIKE " + premier.o + " sur " + g.col + " : parcours complet.")
      finsi
    finsi
  finsi
  && ---- NOT IN (sous-requête)
  si t.genre = "NOTIN" et dr.genre = "sous"
    inserer(ins.differes, {t = t, g = g, dr = dr})
    retourner
  finsi
  && ---- IN (SELECT DISTINCT …)
  si t.genre = "IN" et dr.genre = "sous"
    locale SB = BLOC_NUM(ins, dr.bloc_sous)
    si SB <> nul et SB.distinct
      locale c = CONSTAT(A, "R14", ins, SB.i1 + 1, "DISTINCT dans la sous-requête de IN.")
      locale pd = TK[SB.i1 + 1].p
      locale pn = TK[SB.i1 + 2].p
      c.avant = "IN (SELECT DISTINCT …"
      c.apres = "IN (SELECT …"
      EDIT(A, c, pd, pn - 1, "")
    finsi
    retourner
  finsi
  && ---- types (schéma connu)
  si contient({"CMP", "IN", "LIKE", "BETWEEN"}, t.genre) et src_ok
    REGLES_TYPES(A, ins, t, g, dr, op)
  finsi
retourner

fonction BLOC_NUM(ins, num)
  pour chaque BL dans ins.blocs
    si BL.num = num
      retourner BL
    finsi
  suivant
retourner nul

fonction REECRIRE_FONCTION(A, ins, t, g, dr, op)
  && rend vrai si le terme a été traité (réécrit ou signalé par une règle précise)
  locale TK = ins.toks
  locale f = g.fonc
  locale args = g.args
  locale colt = TXT(A, ins, g.ref.i, g.ref.f)
  locale arg_col = faux
  si #args >= 1
    arg_col = args[1].d = g.ref.i et args[1].f = g.ref.f
  finsi
  locale v = TXTE(A, ins, dr.d, dr.f)
  locale avant = TXT(A, ins, t.d, t.f)
  locale nouveau = ""
  locale regle = ""
  locale message = ""
  && YEAR(col)
  si (f = "YEAR" ou (f = "DATEPART" et #args = 2 et contient({"YEAR", "YY", "YYYY"}, TK[args[1].d].u) ;
                    et args[2].d = g.ref.i et args[2].f = g.ref.f)) et (#args = 1 et arg_col ou f = "DATEPART")
    si A.regles_vues["ANNEE:" + ins.num + ":" + t.d] <> nul
      retourner vrai                    && déjà fusionné avec MONTH()
    finsi
    regle = "R03"
    locale bas = BORNE_ANNEE(TK, dr, v, 0)
    locale haut = BORNE_ANNEE(TK, dr, v, 1)
    faire cas
    cas t.genre = "BETWEEN"
      locale v2 = TXTE(A, ins, t.dr2.d, t.dr2.f)
      nouveau = PAR(colt + " >= " + bas + " AND " + colt + " < " + BORNE_ANNEE(TK, t.dr2, v2, 1), t.dans_ou)
    cas op = "="
      nouveau = PAR(colt + " >= " + bas + " AND " + colt + " < " + haut, t.dans_ou)
    cas op = ">="
      nouveau = colt + " >= " + bas
    cas op = ">"
      nouveau = colt + " >= " + haut
    cas op = "<"
      nouveau = colt + " < " + bas
    cas op = "<="
      nouveau = colt + " < " + haut
    fincas
    message = "YEAR(" + g.col + ") remplacé par une plage de dates."
  finsi
  && CAST(col AS date), CONVERT(date, col[, style])
  locale en_date = faux
  si f = "CAST" et #args = 1 et args[1].f - args[1].d >= 2 et TK[args[1].f].u = "DATE" et TK[args[1].f - 1].u = "AS" ;
     et g.ref.i = args[1].d et g.ref.f = args[1].f - 2
    en_date = vrai
  finsi
  si f = "CONVERT" et #args >= 2 et args[1].d = args[1].f et TK[args[1].d].u = "DATE" et args[2].d = g.ref.i et args[2].f = g.ref.f
    en_date = vrai
  finsi
  si en_date et nouveau = ""
    regle = "R04"
    locale lendemain = "DATEADD(day, 1, " + v + ")"
    faire cas
    cas t.genre = "BETWEEN"
      locale v2 = TXTE(A, ins, t.dr2.d, t.dr2.f)
      nouveau = PAR(colt + " >= " + v + " AND " + colt + " < DATEADD(day, 1, " + v2 + ")", t.dans_ou)
    cas op = "="
      nouveau = PAR(colt + " >= " + v + " AND " + colt + " < " + lendemain, t.dans_ou)
    cas op = ">="
      nouveau = colt + " >= " + v
    cas op = ">"
      nouveau = colt + " >= " + lendemain
    cas op = "<"
      nouveau = colt + " < " + v
    cas op = "<="
      nouveau = colt + " < " + lendemain
    fincas
    message = "Conversion en date de " + g.col + " remplacée par une plage."
  finsi
  && ISNULL(col, x) = v, COALESCE(col, x) = v
  si (f = "ISNULL" ou f = "COALESCE") et #args = 2 et arg_col et op = "=" et t.genre = "CMP" et nouveau = ""
    regle = "R05"
    locale x = TXTE(A, ins, args[2].d, args[2].f)
    locale xlit = args[2].d = args[2].f et (TK[args[2].d].k = "S" ou TK[args[2].d].k = "N")
    locale vlit = dr.d = dr.f et (TK[dr.d].k = "S" ou TK[dr.d].k = "N")
    si xlit et vlit
      si majuscule(TK[args[2].d].o) = majuscule(TK[dr.d].o) ou nombre(TK[args[2].d].o) <> nul et nombre(TK[args[2].d].o) = nombre(TK[dr.d].o)
        nouveau = "(" + colt + " = " + v + " OR " + colt + " IS NULL)"
      sinon
        nouveau = colt + " = " + v
      finsi
    sinon
      nouveau = "(" + colt + " = " + v + " OR (" + colt + " IS NULL AND " + x + " = " + v + "))"
    finsi
    message = f + "(" + g.col + ", …) = … réécrit sur la colonne nue."
  finsi
  && LEFT(col, n) = 'abc', SUBSTRING(col, 1, n) = 'abc'
  si nouveau = "" et op = "=" et t.genre = "CMP" et EST_LITTERAL_TEXTE(TK, dr)
    locale nb = nul
    si f = "LEFT" et #args = 2 et arg_col et args[2].d = args[2].f
      nb = nombre(TK[args[2].d].o)
    finsi
    si f = "SUBSTRING" et #args = 3 et arg_col et args[2].d = args[2].f et TK[args[2].d].o = "1" et args[3].d = args[3].f
      nb = nombre(TK[args[3].d].o)
    finsi
    locale lit = CONTENU_LITTERAL(TK[dr.d].o)
    si nb <> nul et #lit = nb et non contient(lit, "%") et non contient(lit, "_") et non contient(lit, "[") et rognerd(lit) = lit
      regle = "R06"
      locale prefixe = sisinon(commencepar(majuscule(TK[dr.d].o), "N"), "N'", "'")
      nouveau = colt + " LIKE " + prefixe + remplacertexte(lit, "'", "''") + "%'"
      message = f + "(" + g.col + sisinon(f = "SUBSTRING", ", 1, ", ", ") + nb + ") remplacé par un LIKE préfixe."
    finsi
  finsi
  && DATEDIFF(day, col, réf) op N, DATEDIFF(day, réf, col) op N
  si nouveau = "" et f = "DATEDIFF" et #args = 3 et t.genre = "CMP" et EST_LITTERAL_NOMBRE(TK, dr) ;
     et args[1].d = args[1].f et contient({"DAY", "DD", "D"}, TK[args[1].d].u) et contient({"<", "<=", ">", ">=", "="}, op)
    locale nv = nombre(TK[dr.d].o)
    locale forme = ""
    locale ref = ""
    si args[2].d = g.ref.i et args[2].f = g.ref.f et non REFERENCE_BLOC(ins, t.bloc, args[3].d, args[3].f)
      forme = "A"
      ref = TXTE(A, ins, args[3].d, args[3].f)
    sinonsi args[3].d = g.ref.i et args[3].f = g.ref.f et non REFERENCE_BLOC(ins, t.bloc, args[2].d, args[2].f)
      forme = "B"
      ref = TXTE(A, ins, args[2].d, args[2].f)
    finsi
    si forme <> "" et nv = entier(nv)
      regle = "R07"
      locale XD = "CAST(" + ref + " AS date)"
      faire cas
      cas forme = "A" et op = "<"
        nouveau = colt + " >= " + DATEADD_J(1 - nv, XD)
      cas forme = "A" et op = "<="
        nouveau = colt + " >= " + DATEADD_J(-nv, XD)
      cas forme = "A" et op = ">"
        nouveau = colt + " < " + DATEADD_J(-nv, XD)
      cas forme = "A" et op = ">="
        nouveau = colt + " < " + DATEADD_J(1 - nv, XD)
      cas forme = "A" et op = "="
        nouveau = PAR(colt + " >= " + DATEADD_J(-nv, XD) + " AND " + colt + " < " + DATEADD_J(1 - nv, XD), t.dans_ou)
      cas forme = "B" et op = "<"
        nouveau = colt + " < " + DATEADD_J(nv, XD)
      cas forme = "B" et op = "<="
        nouveau = colt + " < " + DATEADD_J(nv + 1, XD)
      cas forme = "B" et op = ">"
        nouveau = colt + " >= " + DATEADD_J(nv + 1, XD)
      cas forme = "B" et op = ">="
        nouveau = colt + " >= " + DATEADD_J(nv, XD)
      cas forme = "B" et op = "="
        nouveau = PAR(colt + " >= " + DATEADD_J(nv, XD) + " AND " + colt + " < " + DATEADD_J(nv + 1, XD), t.dans_ou)
      fincas
      message = "DATEDIFF sur " + g.col + " remplacé par une borne calculée une seule fois."
    finsi
  finsi
  && LEN(col) comparé à 0
  si nouveau = "" et f = "LEN" et #args = 1 et arg_col et t.genre = "CMP" et EST_LITTERAL_NOMBRE(TK, dr)
    locale nv = nombre(TK[dr.d].o)
    si (op = ">" et nv = 0) ou (op = ">=" et nv = 1) ou ((op = "<>" ou op = "!=") et nv = 0)
      nouveau = colt + " <> ''"
    sinonsi (op = "=" et nv = 0) ou (op = "<" et nv = 1) ou (op = "<=" et nv = 0)
      nouveau = colt + " = ''"
    finsi
    si nouveau <> ""
      regle = "R08"
      message = "LEN(" + g.col + ") " + op + " " + TK[dr.d].o + " réécrit sur la colonne nue."
    finsi
  finsi
  && UPPER / LOWER / RTRIM
  si nouveau = "" et REECRIRE_CASSE(A, ins, t, g, dr, op)
    retourner vrai
  finsi
  si nouveau = "" ou non A.options.sargable
    retourner regle <> "" et nouveau <> ""
  finsi
  locale c = CONSTAT(A, regle, ins, g.d, message)
  c.avant = avant
  c.apres = nouveau
  EDIT(A, c, TK[t.d].p, TK[t.f].p, nouveau + NOTE(A, regle))
  si regle = "R05"
    t.sarg = {src = g.src, col = g.col, classe = "eq"}
  sinonsi regle <> "R08"
    t.sarg = {src = g.src, col = g.col, classe = "range"}
  finsi
retourner vrai

fonction REFERENCE_BLOC(ins, BL, d, f)
  && vrai si la plage contient une colonne d'une source du bloc
  pour i = d a f
    locale r = ins.refs[i]
    si r <> nul et r.src <> nul et r.src.bloc = BL
      retourner vrai
    finsi
  suivant
retourner faux

fonction DATEADD_J(nb, XD)
retourner "DATEADD(day, " + chaine(nb) + ", " + XD + ")"

fonction BORNE_ANNEE(TK, c, v, decalage)
  && 1er janvier de l'année v (+ décalage)
  si EST_LITTERAL_NOMBRE(TK, c)
    retourner "'" + chaine(nombre(TK[c.d].o) + decalage) + "0101'"
  finsi
  si decalage = 0
    retourner "DATEFROMPARTS(" + v + ", 1, 1)"
  finsi
retourner "DATEFROMPARTS(" + v + " + " + decalage + ", 1, 1)"

fonction REECRIRE_CASSE(A, ins, t, g, dr, op)
  && UPPER(col) / LOWER(col) (collation insensible à la casse) ; RTRIM(col) pour = <> IN
  locale TK = ins.toks
  locale f = g.fonc
  si #g.args <> 1 ou g.args[1].d <> g.ref.i ou g.args[1].f <> g.ref.f
    retourner faux
  finsi
  locale ok = faux
  si (f = "UPPER" ou f = "LOWER") et A.options.ci et contient({"CMP", "IN", "LIKE"}, t.genre) et contient({"=", "<>", "!=", "IN", "LIKE"}, op)
    ok = vrai
  finsi
  si f = "RTRIM" et contient({"=", "<>", "!=", "IN"}, op)
    ok = vrai
  finsi
  si non ok ou non A.options.sargable
    retourner faux
  finsi
  locale colt = TXT(A, ins, g.ref.i, g.ref.f)
  locale c = CONSTAT(A, "R09", ins, g.d, f + "(" + g.col + ") : la colonne nue donne le même résultat" + ;
                     sisinon(f = "RTRIM", ".", " (collation insensible à la casse)."))
  c.avant = TXT(A, ins, g.d, g.f)
  c.apres = colt
  EDIT(A, c, TK[g.d].p, TK[g.f].p, colt + NOTE(A, "R09"))
  si op = "=" ou op = "IN"
    t.sarg = {src = g.src, col = g.col, classe = "eq"}
  sinonsi op = "LIKE"
    t.sarg = {src = g.src, col = g.col, classe = "like"}
  finsi
retourner vrai

procedure REECRIRE_ARITH(A, ins, t, g, dr, op)
  && col + k op v  ->  col op v - k
  locale TK = ins.toks
  si g.k.d <> g.k.f ou TK[g.k.d].k <> "N"
    retourner
  finsi
  locale ty = TYPE_COL(g.src, g.col)
  si ty <> nul et EST_TEXTE(ty.type)
    retourner
  finsi
  si non contient({"=", "<", ">", "<=", ">=", "<>", "!="}, op)
    retourner
  finsi
  locale colt = TXT(A, ins, g.ref.i, g.ref.f)
  locale v = TXTE(A, ins, dr.d, dr.f)
  locale k = TK[g.k.d].o
  locale inv = sisinon(g.signe = "+", "-", "+")
  locale rhs = ""
  si EST_LITTERAL_NOMBRE(TK, dr)
    locale x = nombre(TK[dr.d].o)
    locale y = nombre(k)
    rhs = chaine(sisinon(inv = "-", x - y, x + y))
  sinon
    rhs = sisinon(dr.d = dr.f, v, "(" + v + ")") + " " + inv + " " + k
  finsi
  locale nouveau = colt + " " + op + " " + rhs
  locale c = CONSTAT(A, "R10", ins, g.d, "Calcul sur " + g.col + " reporté sur la valeur comparée.")
  c.avant = TXT(A, ins, t.d, t.f)
  c.apres = nouveau
  EDIT(A, c, TK[t.d].p, TK[t.f].p, nouveau + NOTE(A, "R10"))
  t.sarg = {src = g.src, col = g.col, classe = sisinon(op = "=", "eq", sisinon(op = "<>" ou op = "!=", "aucune", "range"))}
retourner

procedure REGLE_ANNEE_MOIS(A, ins)
  && YEAR(col) = a AND MONTH(col) = m  ->  plage d'un mois
  locale TK = ins.toks
  pour chaque BL dans ins.blocs
    locale conj = BL.conj_where
    si conj = nul
      boucler
    finsi
    pour chaque ta dans conj
      si ta.ou ou ta.genre <> "CMP" ou ta.op <> "=" ou ta.g = nul ou ta.g.genre <> "fonc" ou ta.g.fonc <> "YEAR" ou ta.dr.genre <> "const"
        boucler
      finsi
      pour chaque tm dans conj
        si tm = ta ou tm.ou ou tm.genre <> "CMP" ou tm.op <> "=" ou tm.g = nul ou tm.g.genre <> "fonc" ou tm.g.fonc <> "MONTH" ;
           ou tm.dr.genre <> "const"
          boucler
        finsi
        si tm.g.src <> ta.g.src ou majuscule(tm.g.col) <> majuscule(ta.g.col) ou non A.options.sargable
          boucler
        finsi
        && fusion : le terme YEAR devient la plage, le terme MONTH disparaît (avec son AND)
        locale colt = TXT(A, ins, ta.g.ref.i, ta.g.ref.f)
        locale y = TXT(A, ins, ta.dr.d, ta.dr.f)
        locale m = TXT(A, ins, tm.dr.d, tm.dr.f)
        locale debut = ""
        si EST_LITTERAL_NOMBRE(TK, ta.dr) et EST_LITTERAL_NOMBRE(TK, tm.dr)
          locale yy = nombre(y), mm = nombre(m)
          debut = "'" + chaine(yy) + droite("0" + chaine(mm), 2) + "01'"
        sinon
          debut = "DATEFROMPARTS(" + y + ", " + m + ", 1)"
        finsi
        locale nouveau = colt + " >= " + debut + " AND " + colt + " < DATEADD(month, 1, " + debut + ")"
        locale c = CONSTAT(A, "R03", ins, ta.g.d, "YEAR(" + ta.g.col + ") et MONTH(" + tm.g.col + ") remplacés par la plage du mois.")
        c.avant = TXT(A, ins, ta.d, ta.f) + " AND " + TXT(A, ins, tm.d, tm.f)
        c.apres = nouveau
        EDIT(A, c, TK[ta.d].p, TK[ta.f].p, nouveau + NOTE(A, "R03"))
        ta.sarg = {src = ta.g.src, col = ta.g.col, classe = "range"}
        && suppression du terme MONTH et de son AND
        si tm.sep > 0
          EDIT(A, c, TK[tm.sep - 1].p + 1, TK[tm.f].p, "")
        sinon
          && premier terme : jusqu'au terme suivant
          locale suivant_t = nul
          pour chaque x dans conj
            si x.sep > 0 et x.d > tm.f et (suivant_t = nul ou x.d < suivant_t.d)
              suivant_t = x
            finsi
          suivant
          si suivant_t <> nul
            EDIT(A, c, TK[tm.d].p, TK[suivant_t.d].p - 1, "")
          finsi
        finsi
        A.regles_vues["ANNEE:" + ins.num + ":" + ta.d] = vrai
        A.regles_vues["F:" + ins.num + ":" + tm.d] = vrai
        A.regles_vues["F:" + ins.num + ":" + ta.d] = vrai
        tm.fusionne = vrai
        sortir
      suivant
    suivant
  suivant
retourner

procedure REGLES_TYPES(A, ins, t, g, dr, op)
  locale TK = ins.toks
  locale cty = TYPE_COL(g.src, g.col)
  si cty = nul ou cty.type = ""
    && jointure : types des deux colonnes
    retourner
  finsi
  && jointure col = col de types différents
  si dr.genre = "col" et dr.src <> nul
    locale dty = TYPE_COL(dr.src, dr.col)
    si dty <> nul et dty.type <> "" et FAMILLE_TYPE(dty.type) <> FAMILLE_TYPE(cty.type) ;
       ou dty <> nul et EST_TEXTE(dty.type) et EST_TEXTE(cty.type) et EST_TEXTE_ANSI(dty.type) <> EST_TEXTE_ANSI(cty.type)
      CONSTAT(A, "R23", ins, t.d, g.col + " (" + cty.typetexte + ") = " + dr.col + " (" + dty.typetexte + ").")
    finsi
    retourner
  finsi
  si dr.genre <> "const"
    retourner
  finsi
  && colonne varchar comparée à de l'Unicode : N'…' ou variable nvarchar
  si EST_TEXTE_ANSI(cty.type) et A.options.conversions
    pour i = dr.d a dr.f
      locale j = TK[i]
      si j.k = "S" et commencepar(j.u, "N'")
        locale lit = souschaine(j.o, 2)
        si ASCII(lit)
          locale c = CONSTAT(A, "R22", ins, i, g.col + " est " + cty.typetexte + " : " + j.o + " (nvarchar) convertit la colonne.")
          c.avant = j.o
          c.apres = lit
          EDIT(A, c, j.p, j.p, lit)
        sinon
          CONSTAT(A, "R22", ins, i, g.col + " est " + cty.typetexte + " : " + j.o + " (nvarchar) convertit la colonne ; texte non ASCII, à convertir à la main.")
        finsi
      finsi
      si j.k = "V"
        locale vt = A.locales.vars[j.u]
        si vt <> nul et EST_TEXTE_UNICODE(vt.nom) et (i = dr.d ou TK[i - 1].o <> ".")
          locale cible = minuscule(cty.type) + sisinon(cty.longueur = nul, "", "(" + sisinon(cty.longueur < 0, "max", chaine(cty.longueur)) + ")")
          locale nouveau = "CAST(" + j.o + " AS " + cible + ")"
          locale c = CONSTAT(A, "R22", ins, i, g.col + " est " + cty.typetexte + " et " + j.o + " est " + vt.texte + " : la colonne est convertie à chaque ligne.")
          c.avant = j.o
          c.apres = nouveau
          EDIT(A, c, j.p, j.p, nouveau + NOTE(A, "R22"))
        finsi
      finsi
    suivant
  finsi
  && colonne texte comparée à un nombre
  si EST_TEXTE(cty.type) et t.genre = "CMP"
    locale num = faux
    si EST_LITTERAL_NOMBRE(TK, dr)
      num = vrai
    finsi
    si dr.d = dr.f et TK[dr.d].k = "V"
      locale vt = A.locales.vars[TK[dr.d].u]
      si vt <> nul et EST_NUMERIQUE(vt.nom)
        num = vrai
      finsi
    finsi
    si num
      CONSTAT(A, "R38", ins, dr.d, g.col + " (" + cty.typetexte + ") comparée à " + TK[dr.d].o + " : la colonne est convertie en nombre.")
    finsi
  finsi
retourner

fonction FAMILLE_TYPE(ty)
  si EST_TEXTE(ty)
    retourner "texte"
  finsi
  si EST_DATE(ty)
    retourner "date"
  finsi
  si contient({"INT", "BIGINT", "SMALLINT", "TINYINT"}, ty)
    retourner "entier"
  finsi
  si EST_NUMERIQUE(ty)
    retourner "nombre"
  finsi
retourner ty

fonction ASCII(s)
  pour chaque ch dans caracteres(s)
    si code(ch) > 126
      retourner faux
    finsi
  suivant
retourner vrai

procedure REECRIRE_NOT_IN(A, ins, t, g, dr)
  locale TK = ins.toks
  locale SB = BLOC_NUM(ins, dr.bloc_sous)
  locale c = CONSTAT(A, "R13", ins, t.iop, "NOT IN (sous-requête) sur " + g.col + ".")
  c.avant = TXT(A, ins, t.d, t.f)
  si SB = nul ou non A.options.notin
    retourner
  finsi
  && sous-requête simple : SELECT [DISTINCT] col FROM … [WHERE …], sans regroupement ni TOP
  locale cs = SB.clauses.SELECT
  locale cf = SB.clauses.FROM
  si cs = nul ou cf = nul ou SB.clauses.GROUP <> nul ou SB.clauses.HAVING <> nul ou SB.top ou SB.i2 + 1 <> dr.f
    retourner
  finsi
  locale d = cs.d
  si TK[d].u = "DISTINCT"
    d += 1
  finsi
  locale r = ins.refs[d]
  si r = nul ou r.f <> cs.f ou r.src = nul
    retourner
  finsi
  && qualification des deux colonnes
  locale interne = TXT(A, ins, r.i, r.f)
  si r.f = r.i
    interne = QUALIFIANT(r.src) + "." + interne
  finsi
  locale externe = TXT(A, ins, g.ref.i, g.ref.f)
  si g.ref.f = g.ref.i
    externe = QUALIFIANT(g.src) + "." + externe
  finsi
  si majuscule(QUALIFIANT(r.src)) = majuscule(QUALIFIANT(g.src))
    c.message = c.message + " Même table des deux côtés sans alias : à réécrire à la main avec des alias."
    retourner
  finsi
  locale de = TXTE(A, ins, cf.d, cf.f)
  locale ou_txt = ""
  si SB.clauses.WHERE <> nul
    locale w = SB.clauses.WHERE
    ou_txt = "(" + rogner(TXTE(A, ins, w.d, w.f)) + ") AND "
  finsi
  locale nouveau = "NOT EXISTS (SELECT 1 FROM " + rogner(de) + " WHERE " + ou_txt + interne + " = " + externe + ")"
  && NULL : équivalence exacte si les deux colonnes sont NOT NULL
  locale ci = TYPE_COL(r.src, r.col)
  locale ce = TYPE_COL(g.src, g.col)
  si ci <> nul et ce <> nul et ci.nullable = faux et ce.nullable = faux
    c.message = c.message + " Colonnes NOT NULL : réécriture équivalente."
  sinon
    c.message = c.message + " À valider : NOT IN ne renvoie rien si la sous-requête contient NULL, NOT EXISTS ignore les NULL."
  finsi
  c.apres = nouveau
  EDIT(A, c, TK[t.d].p, TK[t.f].p, nouveau + NOTE(A, "R13"))
retourner

fonction QUALIFIANT(src)
  si src.alias <> ""
    retourner src.alias
  finsi
  si #src.parties > 0
    retourner src.parties[#src.parties]
  finsi
retourner src.nom

procedure REGLES_OU(A, ins, t)
  locale TK = ins.toks
  && attrape-tout : @p IS NULL OR col = @p
  locale vars_nulles = {}
  locale cols = {}
  pour chaque x dans t.termes
    si x.genre = "ISNULL" et x.g <> nul et x.g.genre = "const" et x.g.d = x.g.f et TK[x.g.d].k = "V"
      vars_nulles[TK[x.g.d].u] = vrai
    finsi
    si x.g <> nul et x.g.genre = "col" et x.g.src <> nul et x.g.src.bloc = t.bloc
      cols[majuscule(QUALIFIANT(x.g.src) + "." + x.g.col)] = QUALIFIANT(x.g.src) + "." + x.g.col
    finsi
  suivant
  locale attrape = faux
  pour chaque x dans t.termes
    si x.genre <> "ISNULL" et x.dr <> nul
      pour i = x.d a x.f
        si vars_nulles[TK[i].u] <> nul
          attrape = vrai
        finsi
      suivant
    finsi
  suivant
  si attrape
    si A.regles_vues["R20:" + ins.num] = nul
      A.regles_vues["R20:" + ins.num] = vrai
      AJOUTER_RECOMPILE(A, ins, t)
    finsi
    retourner
  finsi
  && OR entre colonnes différentes (WHERE)
  si t.origine = "WHERE" et nbelements(cols) >= 2
    CONSTAT(A, "R21", ins, t.d, "OR entre " + joindre(valeurs(cols), ", ") + ".")
  finsi
retourner

procedure AJOUTER_RECOMPILE(A, ins, t)
  locale TK = ins.toks
  locale n = #TK
  locale c = CONSTAT(A, "R20", ins, t.d, "Filtre optionnel « @p IS NULL OR … » : un seul plan pour toutes les combinaisons.")
  c.avant = TXT(A, ins, t.d, t.f)
  si non A.options.recompile ou ins.kw = "DECLARE"
    retourner
  finsi
  && OPTION (…) déjà présent au niveau de l'instruction ?
  pour i = 1 a n
    si ins.dep[i] = 0 et TK[i].u = "OPTION" et i + 1 <= n et TK[i + 1].o = "("
      locale fe = FIN_PARENTHESE(TK, i + 1)
      pour k = i + 2 a fe - 1
        si TK[k].u = "RECOMPILE"
          retourner
        finsi
      suivant
      c.apres = "OPTION (RECOMPILE, …)"
      EDIT(A, c, TK[i + 2].p, TK[i + 2].p - 1, "RECOMPILE, ")
      retourner
    finsi
  suivant
  c.apres = "… OPTION (RECOMPILE)"
  EDIT(A, c, TK[n].p + 1, TK[n].p, " OPTION (RECOMPILE)" + NOTE(A, "R20"))
retourner

&&
&& Blocs
&&

procedure REGLES_BLOC(A, ins, BL)
  locale TK = ins.toks
  && SELECT *
  si BL.genre = "SELECT"
    locale dans_exists = BL.i1 > 2 et TK[BL.i1 - 1].o = "(" et TK[BL.i1 - 2].u = "EXISTS"
    si non dans_exists
      si BL.etoile
        REECRIRE_ETOILE(A, ins, BL, nul, BL.etoile_i)
      finsi
      pour chaque s dans BL.sources
        si s.etoile et s.etoile_i <> nul et non BL.etoile
          REECRIRE_ETOILE(A, ins, BL, s, s.etoile_i)
        finsi
      suivant
    finsi
    && DISTINCT sur une jointure
    si BL.distinct et #BL.sources >= 2 et BL.parent = nul
      CONSTAT(A, "R27", ins, BL.i1 + 1, "DISTINCT sur " + #BL.sources + " sources jointes.")
    finsi
    && sous-requête scalaire corrélée dans la liste du SELECT
    si BL.parent <> nul et BL.parent.genre = "SELECT"
      locale cp = BL.parent.clauses.SELECT
      si cp <> nul et BL.i1 >= cp.d et BL.i2 <= cp.f
        locale correle = faux
        pour i = BL.i1 a BL.i2
          locale r = ins.refs[i]
          si r <> nul et r.bloc = BL et r.externe
            correle = vrai
          finsi
        suivant
        si correle
          CONSTAT(A, "R34", ins, BL.i1, "Sous-requête corrélée évaluée pour chaque ligne du résultat.")
        finsi
      finsi
    finsi
  finsi
  && sources
  pour chaque s dans BL.sources
    && variable table jointe
    si s.genre = "variable" et #BL.sources >= 2
      CONSTAT(A, "R19", ins, s.i1, s.nom + " jointe à d'autres tables (aucune statistique).")
    finsi
    && schéma manquant
    si s.genre = "table" et #s.parties = 1 et s.table <> nul et non s.table.temp et A.options.schema_prefixe
      locale j = TK[s.i1]
      locale sch = s.table.sch
      locale nouveau = sisinon(j.k = "I", "[" + sch + "].", sch + ".") + j.o
      locale c = CONSTAT(A, "R24", ins, s.i1, s.nom + " → " + sch + "." + s.nom)
      c.avant = j.o
      c.apres = nouveau
      EDIT(A, c, j.p, j.p, nouveau)
    finsi
    && fonction scalaire utilisateur dans la liste du SELECT ou le WHERE : voir UDF_SCALAIRES
  suivant
  UDF_SCALAIRES(A, ins, BL)
retourner

procedure UDF_SCALAIRES(A, ins, BL)
  && sch.fonction(…) hors FROM : fonction scalaire (les fonctions table sont dans le FROM)
  locale TK = ins.toks
  pour chaque nom dans {"SELECT", "WHERE", "SET", "ORDER", "GROUP"}
    locale c = BL.clauses[nom]
    si c <> nul
      pour i = c.d a c.f
        si ins.own[i] = BL.num et (TK[i].k = "W" ou TK[i].k = "I") et i + 3 <= c.f et TK[i + 1].o = "." ;
           et (TK[i + 2].k = "W" ou TK[i + 2].k = "I") et TK[i + 3].o = "(" et (i = 1 ou TK[i - 1].o <> ".")
          si SOURCE_ALIAS(BL, majuscule(NOM_NU(TK[i].o)), vrai) = nul
            CONSTAT(A, "R18", ins, i, "Fonction " + NOM_NU(TK[i].o) + "." + NOM_NU(TK[i + 2].o) + "() dans la clause " + nom + ".")
          finsi
        finsi
      suivant
    finsi
  suivant
retourner

procedure REECRIRE_ETOILE(A, ins, BL, src, i)
  locale TK = ins.toks
  locale sources = {}
  si src = nul
    pour chaque s dans BL.sources
      inserer(sources, s)
    suivant
  sinon
    inserer(sources, src)
  finsi
  locale connues = vrai
  pour chaque s dans sources
    si s.table = nul ou #s.table.ordre = 0
      connues = faux
    finsi
  suivant
  locale libelle = sisinon(src = nul, "SELECT *", QUALIFIANT(src) + ".*")
  si non connues ou non A.options.etoile
    CONSTAT(A, "R15", ins, i, libelle + " : colonnes de la table inconnues (schéma), à lister à la main.")
    retourner
  finsi
  locale cols = {}
  locale qualifier = #BL.sources > 1
  pour chaque s dans sources
    pour chaque nom dans s.table.ordre
      inserer(cols, sisinon(qualifier, QUALIFIANT(s) + ".", "") + nom)
    suivant
  suivant
  locale p1 = TK[i].p
  si src <> nul
    && alias.* : remplacer depuis l'alias
    p1 = TK[i - 2].p
  finsi
  locale c = CONSTAT(A, "R15", ins, i, libelle + " remplacé par les " + #cols + " colonnes : garder seulement les colonnes utiles.")
  c.avant = libelle
  c.apres = joindre(cols, ", ")
  EDIT(A, c, p1, TK[i].p, joindre(cols, ", ") + NOTE(A, "R15"))
retourner

&&
&& Instructions particulières
&&

procedure REGLE_COUNT_EXISTS(A, ins)
  && IF (SELECT COUNT(*) FROM …) > 0  ->  IF EXISTS (SELECT 1 FROM …)
  locale TK = ins.toks
  locale n = #TK
  si ins.kw <> "IF" et ins.kw <> "WHILE"
    retourner
  finsi
  pour ia = 2 a n - 6
    && IF EXISTS (SELECT COUNT(*) …) : toujours vrai
    si TK[ia].u = "EXISTS" et TK[ia + 1].o = "(" et TK[ia + 2].u = "SELECT" et TK[ia + 3].u = "COUNT" et ia + 4 <= n et TK[ia + 4].o = "("
      CONSTAT(A, "R37", ins, ia, "EXISTS (SELECT COUNT(*) …) est toujours vrai.")
    finsi
    si TK[ia].o = "(" et TK[ia + 1].u = "SELECT" et TK[ia + 2].u = "COUNT" et TK[ia + 3].o = "(" et (TK[ia + 4].o = "*" ou TK[ia + 4].o = "1") ;
       et TK[ia + 5].o = ")" et TK[ia + 6].u = "FROM" et (ia = 1 ou TK[ia - 1].u <> "EXISTS")
      locale fe = FIN_PARENTHESE(TK, ia)
      si fe + 2 <= n et TK[fe + 2].k = "N"
        locale SB = nul
        pour chaque BL dans ins.blocs
          si BL.i1 = ia + 1
            SB = BL
          finsi
        suivant
        si SB <> nul et SB.clauses.GROUP = nul et SB.clauses.HAVING = nul
          locale op = TK[fe + 1].o
          locale v = nombre(TK[fe + 2].o)
          locale motcle = ""
          si (op = ">" et v = 0) ou (op = ">=" et v = 1) ou ((op = "<>" ou op = "!=") et v = 0)
            motcle = "EXISTS "
          sinonsi (op = "=" et v = 0) ou (op = "<" et v = 1) ou (op = "<=" et v = 0)
            motcle = "NOT EXISTS "
          finsi
          si motcle <> "" et A.options.exists
            locale c = CONSTAT(A, "R12", ins, ia + 2, "COUNT(*) " + op + " " + TK[fe + 2].o + " remplacé par " + rogner(motcle) + ".")
            c.avant = "(SELECT COUNT(*) FROM …) " + op + " " + TK[fe + 2].o
            c.apres = motcle + "(SELECT 1 FROM …)"
            EDIT(A, c, TK[ia].p, TK[ia].p - 1, motcle)
            EDIT(A, c, TK[ia + 2].p, TK[ia + 5].p, "1")
            EDIT(A, c, TK[fe].p + 1, TK[fe + 2].p, NOTE(A, "R12"))
          sinonsi motcle <> ""
            CONSTAT(A, "R12", ins, ia + 2, "COUNT(*) " + op + " " + TK[fe + 2].o + " : EXISTS suffit.")
          finsi
        finsi
      finsi
    finsi
  suivant
retourner

procedure REGLE_CURSEUR(A, ins)
  locale TK = ins.toks
  locale n = #TK
  si ins.kw <> "DECLARE" ou n < 4 ou TK[3].u <> "CURSOR"
    retourner
  finsi
  locale nom = TK[2].u
  locale ifor = 0
  pour k = 4 a n
    si TK[k].u = "FOR" et k + 1 <= n et TK[k + 1].u = "SELECT"
      ifor = k
      sortir
    finsi
  suivant
  locale sources = {}
  pour chaque BL dans ins.blocs
    pour chaque s dans BL.sources
      inserer(sources, s.nom)
    suivant
  suivant
  locale c = CONSTAT(A, "R16", ins, 2, "Curseur " + TK[2].o + " sur " + joindre(DEDOUBLER(sources), ", ") + ;
                     " : traitement ligne à ligne, à remplacer par une instruction ensembliste.")
  si ins.module.genre = "TRIGGER"
    pour chaque s dans sources
      si contient({"INSERTED", "DELETED"}, majuscule(s))
        CONSTAT(A, "R31", ins, 2, "Curseur sur " + s + " dans un déclencheur.")
      finsi
    suivant
  finsi
  && options déjà données, FOR UPDATE, WHERE CURRENT OF : on ne touche pas
  si ifor <> 4 ou non A.options.curseur
    retourner
  finsi
  pour k = ifor a n - 1
    si TK[k].u = "FOR" et TK[k + 1].u = "UPDATE"
      retourner
    finsi
  suivant
  pour chaque i2 dans A.instrs
    locale T2 = i2.toks
    pour k = 1 a #T2 - 2
      si T2[k].u = "CURRENT" et T2[k + 1].u = "OF" et T2[k + 2].u = nom
        retourner
      finsi
    suivant
  suivant
  c.avant = "CURSOR FOR"
  c.apres = "CURSOR LOCAL FAST_FORWARD FOR"
  EDIT(A, c, TK[3].p + 1, TK[3].p, " LOCAL FAST_FORWARD" + NOTE(A, "R16"))
retourner

procedure REGLE_EXEC(A, ins)
  locale TK = ins.toks
  locale n = #TK
  locale k = 2
  si TK[k].k = "V" et k + 1 <= n et TK[k + 1].o = "="
    k += 2                         && EXEC @r = proc
  finsi
  si TK[k].o = "("
    && EXEC (@sql) / EXEC ('…' + @x)
    CONSTAT(A, "R33", ins, k, "EXEC (…) : SQL dynamique compilé à chaque valeur.")
    retourner
  finsi
  locale nm = LIRE_NOM(TK, k)
  si nm = nul ou TK[k].k = "V"
    retourner
  finsi
  locale dernier = majuscule(nm.parties[#nm.parties])
  si dernier = "SP_EXECUTESQL"
    retourner
  finsi
  si #nm.parties = 1 et non commencepar(dernier, "SP_") et non commencepar(dernier, "XP_")
    CONSTAT(A, "R25", ins, k, "EXEC " + nm.texte + " sans schéma : EXEC dbo." + nm.texte + ".")
  finsi
retourner

&&
&& Modules
&&

procedure REGLES_MODULES(A)
  pour chaque mod dans A.modules
    si mod.entete = nul
      boucler
    finsi
    si mod.genre = "PROC" ou mod.genre = "PROCEDURE" ou mod.genre = "TRIGGER"
      REGLE_NOCOUNT(A, mod)
    finsi
    si mod.genre = "PROC" ou mod.genre = "PROCEDURE"
      && préfixe sp_
      si commencepar(majuscule(mod.parties[#mod.parties]), "SP_")
        CONSTAT(A, "R25", mod.entete, 1, "Procédure nommée " + mod.nom + " : le préfixe sp_ fait chercher dans master.")
      finsi
      && transaction sans XACT_ABORT
      locale tran = nul, xact = faux
      pour i = mod.i1 a mod.i2
        locale ins = A.instrs[i]
        si ins.kw = "BEGIN" et #ins.toks >= 2 et (ins.toks[2].u = "TRAN" ou ins.toks[2].u = "TRANSACTION") et tran = nul
          tran = ins
        finsi
        si ins.kw = "SET" et #ins.toks >= 3 et ins.toks[2].u = "XACT_ABORT" et ins.toks[3].u = "ON"
          xact = vrai
        finsi
      suivant
      si tran <> nul et non xact
        CONSTAT(A, "R40", tran, 1, "Transaction ouverte sans SET XACT_ABORT ON.")
      finsi
    finsi
  suivant
retourner

procedure REGLE_NOCOUNT(A, mod)
  locale present = faux
  pour i = mod.i1 a mod.i2
    locale ins = A.instrs[i]
    si ins.kw = "SET" et #ins.toks >= 3 et ins.toks[2].u = "NOCOUNT" et ins.toks[3].u = "ON"
      present = vrai
    finsi
  suivant
  && première instruction du corps (après le BEGIN éventuel)
  locale k = mod.i1 + 1
  si k <= mod.i2 et A.instrs[k].kw = "BEGIN" et #A.instrs[k].toks = 1
    k += 1
  finsi
  si k > mod.i2
    retourner
  finsi
  locale cible = A.instrs[k]
  locale p = cible.toks[1].p
  locale indent = INDENTATION(A.toks, p)
  locale nl = car(10)
  si non present
    locale c = CONSTAT(A, "R01", mod.entete, 1, "Ajout de SET NOCOUNT ON dans " + mod.nom + ".")
    c.apres = "SET NOCOUNT ON;"
    si A.options.nocount
      EDIT(A, c, p, p - 1, "SET NOCOUNT ON;" + NOTE(A, "R01") + nl + indent)
    finsi
  finsi
  && déclencheur : sortie rapide
  si mod.genre = "TRIGGER"
    locale deja = faux
    pour i = k a min(k + 2, mod.i2)
      locale ins = A.instrs[i]
      pour chaque j dans ins.toks
        si j.u = "@@ROWCOUNT" ou (ins.kw = "IF" et (j.u = "INSERTED" ou j.u = "DELETED"))
          deja = vrai
        finsi
      suivant
    suivant
    si non deja
      && événements : FOR / AFTER / INSTEAD OF INSERT, UPDATE, DELETE
      locale ev = {}
      pour chaque j dans mod.entete.toks
        si contient({"INSERT", "UPDATE", "DELETE"}, j.u)
          ev[j.u] = vrai
        finsi
      suivant
      locale test = ""
      si ev.DELETE <> nul et ev.INSERT = nul et ev.UPDATE = nul
        test = "IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;"
      sinonsi ev.DELETE <> nul
        test = "IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;"
      sinon
        test = "IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;"
      finsi
      locale c = CONSTAT(A, "R32", mod.entete, 1, "Sortie immédiate du déclencheur " + mod.nom + " quand aucune ligne n'est touchée.")
      c.apres = test
      si A.options.declencheur
        EDIT(A, c, p, p - 1, test + NOTE(A, "R32") + nl + indent)
      finsi
    finsi
  finsi
retourner
