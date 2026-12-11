&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Optimiseur T-SQL : application des réécritures et rapport.

procedure REECRIRE(A)
  locale l = copier(A.edits)
  trier(l, @CMP_EDIT)
  locale m = {}
  locale p = 1
  locale fin_ext = 0
  locale nb = 0
  pour chaque e dans l
    si e.p1 <= fin_ext ou e.p1 < p
      && à l'intérieur d'une réécriture déjà appliquée
      si e.integre
        e.applique = vrai
      finsi
      boucler
    finsi
    inserer(m, TEXTE_PLAGE(A.toks, p, e.p1 - 1))
    inserer(m, e.texte)
    p = max(p, e.p2 + 1)
    si e.p2 >= e.p1
      fin_ext = e.p2
    finsi
    e.applique = vrai
    nb += 1
  suivant
  inserer(m, TEXTE_PLAGE(A.toks, p, #A.toks))
  && état des constats
  locale par_regle = {}
  pour chaque c dans A.constats
    si #c.edits > 0
      locale tous = vrai
      pour chaque e dans c.edits
        si non e.applique
          tous = faux
        finsi
      suivant
      si tous
        c.statut = "réécrit"
        par_regle[c.regle] = (par_regle[c.regle] ou 0) + 1
      sinon
        c.statut = "proposé"
        c.message = c.message + " (non appliqué : chevauche une autre réécriture)"
      finsi
    finsi
  suivant
  A.par_regle = par_regle
  A.nb_reecritures = 0
  pour chaque k, v dans par_regle
    A.nb_reecritures += v
  suivant
  locale texte = joindre(m, "")
  si A.options.entete et A.nb_reecritures > 0
    locale detail = {}
    locale ks = clefs(par_regle)
    trier(ks)
    pour chaque k dans ks
      inserer(detail, k + sisinon(par_regle[k] > 1, " ×" + par_regle[k], ""))
    suivant
    locale nl = car(10)
    texte = "/* Optimiseur T-SQL Lexis+ (" + date() + ") : " + A.nb_reecritures + " réécriture(s) — " + joindre(detail, ", ") + "." + nl + ;
            "   Les règles sont décrites dans le rapport ; index recommandés : voir le script d'index. */" + nl + texte
  finsi
  A.optimise = texte
retourner

&&
&& Rapport Markdown
&&

fonction COMPTES(A)
  locale r = {critique = 0, majeure = 0, mineure = 0, info = 0, reecrits = 0, conseils = 0, index = 0}
  pour chaque c dans A.constats
    faire cas
    cas c.gravite = "critique"
      r.critique += 1
    cas c.gravite = "majeure"
      r.majeure += 1
    cas c.gravite = "mineure"
      r.mineure += 1
    autrement
      r.info += 1
    fincas
    si c.statut = "réécrit"
      r.reecrits += 1
    sinonsi c.statut = "index"
      r.index += 1
    sinon
      r.conseils += 1
    finsi
  suivant
retourner r

fonction ICONE_GRAVITE(g)
  faire cas
  cas g = "critique"
    retourner "⛔"
  cas g = "majeure"
    retourner "▲"
  cas g = "mineure"
    retourner "●"
  fincas
retourner "ℹ"

fonction MD_CELLULE(s)
retourner remplacertexte(remplacertexte(s ou "", "|", car(92) + "|"), car(10), " ")

fonction RAPPORT_MD(A, titre)
  locale nl = car(10)
  locale l = {}
  locale k = COMPTES(A)
  inserer(l, "# Optimisation T-SQL : " + titre)
  inserer(l, "")
  inserer(l, "*" + date() + " — " + #A.instrs + " instructions, " + MODULES_TEXTE(A) + ", analyse en " + ;
             chaine(arrondi(A.duree * 1000, 0)) + " ms.*")
  inserer(l, "")
  inserer(l, "| Gravité | Constats |")
  inserer(l, "|:--|--:|")
  inserer(l, "| ⛔ Critique | " + k.critique + " |")
  inserer(l, "| ▲ Majeure | " + k.majeure + " |")
  inserer(l, "| ● Mineure | " + k.mineure + " |")
  inserer(l, "| ℹ Information | " + k.info + " |")
  inserer(l, "")
  locale nnew = 0, next = 0, ntmp = 0
  pour chaque c dans A.index
    si c.statut = "nouveau"
      nnew += 1
    sinonsi c.statut = "étendre"
      next += 1
    sinonsi c.statut = "temporaire"
      ntmp += 1
    finsi
  suivant
  inserer(l, "**" + k.reecrits + "** réécriture(s) appliquée(s) au code, **" + k.conseils + "** conseil(s), **" + ;
             nnew + "** index à créer, **" + next + "** index à étendre" + sisinon(ntmp > 0, ", **" + ntmp + "** sur des tables temporaires", "") + ".")
  inserer(l, "")
  si A.schema.nb = 0
    inserer(l, "> [!ATTENTION] Schéma inconnu")
    inserer(l, "> Sans le schéma (onglet *Schéma*), les types, les index existants et la volumétrie ne sont pas pris en compte : " + ;
               "conversions implicites non détectées, SELECT * non développé, index proposés sans comparaison à l'existant.")
    inserer(l, "")
  finsi
  && réécritures, regroupées par règle
  inserer(l, "## Réécritures appliquées")
  inserer(l, "")
  locale ordre = {}
  locale par = {}
  pour chaque c dans A.constats
    si c.statut = "réécrit"
      si par[c.regle] = nul
        par[c.regle] = {}
        inserer(ordre, c.regle)
      finsi
      inserer(par[c.regle], c)
    finsi
  suivant
  trier(ordre)
  pour chaque rg dans ordre
    locale lc = par[rg]
    locale r0 = lc[1]
    inserer(l, "### " + ICONE_GRAVITE(r0.gravite) + " " + rg + " " + r0.titre + sisinon(#lc > 1, " (" + #lc + ")", ""))
    inserer(l, "")
    inserer(l, "*" + r0.conseil + "*")
    inserer(l, "")
    si rg = "R24" ou rg = "R01"
      locale m = {}
      pour chaque c dans lc
        locale msg = sisinon(c.avant <> "", c.avant + " → " + c.apres, c.message)
        si finitpar(msg, ".")
          msg = gauche(msg, #msg - 1)
        finsi
        inserer(m, "ligne " + c.ligne + " : " + msg)
      suivant
      inserer(l, joindre(DEDOUBLER(m), " ; ") + ".")
      inserer(l, "")
    sinon
      pour chaque c dans lc
        inserer(l, "**Ligne " + c.ligne + "** — " + c.message)
        inserer(l, "")
        si c.avant <> "" ou c.apres <> ""
          inserer(l, "```sql")
          si c.avant <> ""
            inserer(l, "-- avant")
            inserer(l, c.avant)
          finsi
          inserer(l, "-- après")
          inserer(l, c.apres)
          inserer(l, "```")
          inserer(l, "")
        finsi
      suivant
    finsi
  suivant
  si #ordre = 0
    inserer(l, "Aucune.")
    inserer(l, "")
  finsi
  && conseils
  inserer(l, "## Conseils (à traiter à la main)")
  inserer(l, "")
  locale vus = {}
  locale nc = 0
  pour chaque c dans A.constats
    si c.statut <> "réécrit" et c.statut <> "index"
      nc += 1
      inserer(l, "- " + ICONE_GRAVITE(c.gravite) + " **Ligne " + c.ligne + " — " + c.regle + " " + c.titre + "** : " + c.message)
      si vus[c.regle] = nul
        vus[c.regle] = vrai
        inserer(l, "  " + c.conseil)
      finsi
    finsi
  suivant
  si nc = 0
    inserer(l, "Aucun.")
  finsi
  inserer(l, "")
  && index
  inserer(l, "## Index")
  inserer(l, "")
  si #A.index = 0
    inserer(l, "Aucun accès filtré ou joint qui justifie un index.")
  sinon
    inserer(l, "| Priorité | Table | Clés (INCLUDE) | État | Lignes du code |")
    inserer(l, "|:--|:--|:--|:--|:--|")
    pour chaque c dans A.index
      locale lignes = {}
      pour chaque u dans c.usages
        inserer(lignes, chaine(u.ligne))
      suivant
      locale etat = c.statut
      si c.statut = "couvert"
        etat = "couvert par " + c.existant
      sinonsi c.statut = "étendre"
        etat = "étendre " + c.existant
      finsi
      inserer(l, "| " + sisinon(c.statut = "nouveau" ou c.statut = "étendre", c.priorite, "—") + " | " + MD_CELLULE(c.nom_table) + " | " + ;
                 MD_CELLULE(LIBELLE_CLES(c)) + " | " + MD_CELLULE(etat) + " | " + joindre(DEDOUBLER(lignes), ", ") + " |")
    suivant
  finsi
  inserer(l, "")
  si #A.redondants > 0
    inserer(l, "### Index existants redondants")
    inserer(l, "")
    pour chaque r dans A.redondants
      inserer(l, "- " + r.table + " : **" + r.index + "** " + r.cles1 + " est couvert par **" + r.par + "** " + r.cles2)
    suivant
    inserer(l, "")
  finsi
  inserer(l, "## Vérifier le gain")
  inserer(l, "")
  inserer(l, "1. Dans SSMS, exécuter l'ancienne et la nouvelle version avec `SET STATISTICS IO, TIME ON;` et le plan d'exécution réel (Ctrl+M).")
  inserer(l, "2. Comparer les lectures logiques par table et le temps CPU, avec les mêmes paramètres (et plusieurs jeux de paramètres).")
  inserer(l, "3. Créer les index un par un, en commençant par la priorité haute, et vérifier leur utilisation (`sys.dm_db_index_usage_stats`).")
  inserer(l, "4. Les réécritures marquées « à valider » changent le comportement en présence de NULL : vérifier les résultats.")
retourner joindre(l, nl)

fonction MODULES_TEXTE(A)
  locale m = {}
  pour chaque mod dans A.modules
    si mod.entete <> nul
      inserer(m, minuscule(GENRE_MODULE(mod.genre)) + " " + mod.nom)
    finsi
  suivant
  si #m = 0
    retourner "script"
  finsi
retourner joindre(m, ", ")

fonction GENRE_MODULE(g)
  faire cas
  cas g = "PROC" ou g = "PROCEDURE"
    retourner "Procédure"
  cas g = "FUNCTION"
    retourner "Fonction"
  cas g = "TRIGGER"
    retourner "Déclencheur"
  cas g = "VIEW"
    retourner "Vue"
  fincas
retourner "Script"
