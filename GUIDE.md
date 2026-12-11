# Optimiseur T-SQL Lexis+

L'optimiseur lit un code T-SQL (procédure stockée, fonction, déclencheur, vue ou simple script), repère ce qui ralentit son exécution, **réécrit le code** quand une forme plus rapide et équivalente existe, et **recommande les index** à créer sur les tables pour obtenir les meilleurs temps de réponse.

Tout se passe sur le poste : aucune connexion au serveur n'est nécessaire.

## Démarrage rapide

1. **Code source** : ouvrez un fichier `.sql` (bouton *Ouvrir…* ou glisser-déposer), collez du code, ou choisissez un *Exemple*.
2. **Schéma** (facultatif mais recommandé) : collez le résultat du *script de collecte* (bouton *Collecte SSMS…*), ouvrez un script de création des tables, ou importez une base d'un projet **Atlas SQL**.
3. **Analyser** (F5). L'analyse se relance seule pendant la saisie (option).
4. Lisez les **Constats**, récupérez le **Code optimisé** et le **Script d'index**, enregistrez le **Rapport**.

## Les onglets

- **Code source** : le code analysé. Les constats y sont soulignés ; un clic sur un constat place le curseur sur sa ligne.
- **Schéma** : description des tables en DDL. Sans schéma, l'analyse fonctionne, mais sans les types (conversions implicites), sans les index existants (tout est proposé) et sans la volumétrie (priorités moins justes).
- **Constats** : un constat par problème, avec sa gravité et son traitement :
  - *réécrit* : le code optimisé contient déjà la correction ;
  - *conseil* : la correction demande un choix de conception (explication et piste dans le détail) ;
  - *index* : un index est recommandé (script dans l'onglet Index) ;
  - *proposé* : la réécriture n'a pas pu être appliquée (elle chevauche une autre).
- **Code optimisé** : le code réécrit. Chaque modification est repérée par un commentaire `/* Rxx */` (option). *Reprendre comme source* le replace dans le code source pour une nouvelle passe ou des retouches.
- **Index** : les accès aux tables et l'index qui les sert, avec leur état :
  - *nouveau* : index à créer (priorité haute, moyenne ou basse) ;
  - *étendre* : un index existant a les bonnes clés, il lui manque des colonnes en INCLUDE ;
  - *couvert* : un index existant (ou la clé primaire) sert déjà cet accès ;
  - *table temporaire* / *variable table* : index à déclarer dans le code du module ;
  - *inutile* : table trop petite pour qu'un index change quelque chose.
- **Rapport** : synthèse en Markdown (réécritures avec le code avant / après, conseils, index, vérifications).
- **Options** : réécritures à appliquer, options des scripts d'index, et liste des règles.

## Le schéma

Le schéma est un texte DDL ordinaire, complété par deux directives en commentaire :

```sql
CREATE TABLE dbo.Commande (
  CommandeId int NOT NULL,
  Statut varchar(10) NOT NULL,
  DateCommande datetime NOT NULL,
  CONSTRAINT PK_Commande PRIMARY KEY CLUSTERED (CommandeId)
);
CREATE NONCLUSTERED INDEX IX_Commande_Statut ON dbo.Commande (Statut) INCLUDE (DateCommande);
-- @lignes dbo.Commande 4200000
-- @distincts dbo.Commande.Statut 6
```

- `-- @lignes schéma.table n` : nombre de lignes de la table ;
- `-- @distincts schéma.table.colonne n` : nombre de valeurs distinctes d'une colonne.

**Script de collecte** : le bouton *Collecte SSMS…* donne une requête à exécuter dans SSMS, dans la base concernée. Elle lit seulement le catalogue système et produit exactement ce texte : tables, colonnes, clés, index existants, volumétrie et valeurs distinctes (SQL Server 2017 ou plus récent). Copiez toute la colonne du résultat et collez-la dans l'onglet Schéma. L'option *Seulement les tables utilisées par le code analysé* réduit le script à ces tables.

**Atlas SQL** : le bouton *Atlas SQL…* ouvre l'entrepôt d'un projet (`atlas.duckdb`, en lecture seule ; fermez Atlas SQL sur ce projet avant). Choisissez un module : son code est chargé et le schéma de sa base est importé (tables, colonnes, clés, index, volumétrie, distincts issus du profilage).

## Ce que l'optimiseur réécrit

Les réécritures sont **équivalentes** : le résultat de la requête ne change pas. Une seule exception, signalée : `NOT IN` → `NOT EXISTS` diffère quand la sous-requête contient des NULL (l'équivalence est garantie si les deux colonnes sont NOT NULL dans le schéma).

| Avant | Après |
|:--|:--|
| `YEAR(d) = @a AND MONTH(d) = @m` | `d >= DATEFROMPARTS(@a, @m, 1) AND d < DATEADD(month, 1, …)` |
| `CAST(d AS date) = @j` | `d >= @j AND d < DATEADD(day, 1, @j)` |
| `DATEDIFF(day, d, GETDATE()) < 30` | `d >= DATEADD(day, -29, CAST(GETDATE() AS date))` |
| `ISNULL(c, '') = @v` | `(c = @v OR (c IS NULL AND '' = @v))` |
| `LEFT(c, 2) = '75'` | `c LIKE '75%'` |
| `UPPER(c) = @v`, `RTRIM(c) = @v` | `c = @v` |
| `LEN(c) > 0` | `c <> ''` |
| `q + 10 < 50` | `q < 40` |
| `varchar_col = N'x'`, `= @nvarchar` | `= 'x'`, `= CAST(@p AS varchar(n))` |
| `IF (SELECT COUNT(*) …) > 0` | `IF EXISTS (SELECT 1 …)` |
| `x NOT IN (SELECT c FROM t …)` | `NOT EXISTS (SELECT 1 FROM t … AND t.c = x)` |
| `IN (SELECT DISTINCT …)` | `IN (SELECT …)` |
| `SELECT *` | liste des colonnes (schéma connu) |
| `(@p IS NULL OR c = @p)` | ajout de `OPTION (RECOMPILE)` |
| `DECLARE c CURSOR FOR` | `CURSOR LOCAL FAST_FORWARD FOR` |
| `@@IDENTITY` | `SCOPE_IDENTITY()` |
| procédure, déclencheur | `SET NOCOUNT ON`, sortie immédiate des déclencheurs |
| `FROM Client` | `FROM dbo.Client` (schéma connu) |

Les autres constats (curseurs et boucles à rendre ensemblistes, fonctions scalaires, déclencheurs écrits pour une seule ligne, `LIKE '%…'`, `OR` entre colonnes, `UNION` sans `ALL`, SQL dynamique non paramétré, variables tables, `NOLOCK`…) sont des **conseils** : la correction dépend de la logique métier.

## Comment les index sont choisis

Pour chaque requête et chaque table lue :

1. les colonnes comparées par **égalité** (`=`, `IN`, `IS NULL`, jointures) forment le début de la clé ;
2. la première colonne comparée par **plage** (`<`, `>`, `BETWEEN`, `LIKE 'abc%'`) la termine ;
3. sans plage, les colonnes de l'**ORDER BY** (ou du GROUP BY) suivent, ce qui évite un tri ;
4. les autres colonnes lues vont en **INCLUDE** : l'index est couvrant, sans recherche de clé (pas avec `SELECT *`, ni au-delà de 10 colonnes).

Les colonnes d'égalité sont rangées dans le même ordre pour toute la table (les plus utilisées d'abord), ce qui permet de **fusionner** les besoins de plusieurs requêtes en un seul index. Chaque proposition est ensuite comparée aux index existants. La priorité tient compte du nombre d'utilisations, des boucles (×4), des déclencheurs (×2), du nombre d'égalités et de la volumétrie.

Les prédicats réécrits comptent sous leur nouvelle forme : `YEAR(d) = 2024` devenu une plage sur `d` peut utiliser un index sur `d`.

## Vérifier le gain

1. Exécutez l'ancienne et la nouvelle version dans SSMS avec `SET STATISTICS IO, TIME ON;` et le plan d'exécution réel (Ctrl+M).
2. Comparez les lectures logiques et le temps CPU, avec plusieurs jeux de paramètres.
3. Créez les index un par un (priorité haute d'abord) ; chaque index accélère les lectures mais ralentit les écritures.
4. Contrôlez leur utilisation dans le temps : `sys.dm_db_index_usage_stats`.

## Raccourcis

- **F5** : analyser (l'analyse automatique pendant la saisie est réservée aux textes de moins de 60 000 caractères).
- Glisser-déposer un `.sql` sur la fenêtre : l'ouvrir ; un `atlas.duckdb` : ouvrir le projet Atlas SQL.

## Limites

L'analyse est statique : elle ne connaît ni les valeurs des paramètres, ni les statistiques réelles au-delà de ce que dit le schéma. Le SQL dynamique (texte construit puis exécuté) n'est pas analysé. Les réécritures supposent une collation insensible à la casse pour `UPPER` / `LOWER` (option à décocher sinon). Testez toujours le code optimisé avant de le mettre en production.
