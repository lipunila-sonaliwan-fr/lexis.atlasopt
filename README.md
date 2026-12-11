```
   _._   
 o|- -|o This project is licensed under CC BY-NC-SA 4.0 international license.
  ( l )  http://sonaliwan.fr - SIRET 13033319800013
    =    Author: jean-marc "jihem" quere 2026          
```
> L'usage commercial n'est pas couvert par cette licence, contactez **metalab (at) sonaliwan.fr**.

![](ressources/atlasopt.png)
# AtlasOPT - Optimiseur T-SQL Lexis+

Complément d'**Atlas SQL** : analyse un module T-SQL (procédure, fonction, déclencheur, vue, script),
le **réécrit** pour de meilleurs temps de réponse et **recommande les index** à créer sur les tables.

![](ressources/capture.png)

```
wdlexisrt principal.prg [fichier.sql]
```

## Fonctions

- 44 règles : SARGabilité (fonctions et calculs sur les colonnes filtrées), conversions implicites,
  logique (COUNT → EXISTS, NOT IN → NOT EXISTS, DISTINCT inutiles), traitement ligne à ligne (curseurs,
  boucles, fonctions scalaires, déclencheurs mono-ligne), plans (requêtes attrape-tout, variables tables,
  SQL dynamique), E/S (SELECT *), concurrence, index.
- Réécriture automatique et équivalente de 20 d'entre elles ; le reste en conseils argumentés.
- Recommandations d'index : clés (égalités, plage, tri), INCLUDE couvrant, fusion entre requêtes,
  comparaison aux index existants (couvert, à étendre, nouveau), index redondants, tables temporaires,
  variantes filtrées, priorités selon la volumétrie, les boucles et les déclencheurs.
- Schéma par DDL, par un script de collecte à exécuter dans SSMS, ou importé d'un projet Atlas SQL.
- Rapport Markdown (avant / après, conseils, index, méthode de vérification).

## Fichiers

| Fichier | Rôle |
|:--|:--|
| `principal.prg` | fenêtre : code source, schéma, constats, code optimisé, index, rapport, options |
| `lexique.prg` | découpage lexical sans perte (DuckDB), instructions, modules, boucles |
| `schema.prg` | lecture du DDL, script de collecte SSMS, import Atlas SQL |
| `requetes.prg` | blocs de requête, sources et alias, colonnes, prédicats |
| `regles.prg` | catalogue des règles, détection, réécritures |
| `index.prg` | recommandations d'index |
| `reecriture.prg` | application des réécritures, rapport |
| `analyse.prg` | enchaînement de l'analyse |
| `GUIDE.md` | guide d'utilisation (onglet Aide) |
| `exemples/` | base VENTES fictive : schéma, procédure, déclencheur, fonction et vue, lot divers |

Les réglages (options, dernier schéma) sont conservés dans `~/.optimiseur_tsql.json`.

### Encore une chose !
Un p'tit geste qui peut - grandement - nous aider... \[La caféïne c'est important pour une équipe de neuro-atypiques : TSA, TDAH, TAG, HPI et/ou THPI (membres de **mensa.fr** et de **triplenine.org**).\]

[![Buy Me a Coffee](buymeacoffe-fre.png)](https://buymeacoffee.com/sonaliwan.fr)
