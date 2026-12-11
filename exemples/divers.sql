-- Lot de démonstration (fictif) : CTE, MERGE, table temporaire, SQL dynamique
ALTER PROCEDURE sp_MajTarifs @Famille nvarchar(20), @Taux decimal(5,2)
AS
SET NOCOUNT ON
BEGIN TRAN
;WITH cte AS (
  SELECT p.ProduitId, p.PrixCatalogue, ROW_NUMBER() OVER (PARTITION BY p.Famille ORDER BY p.PrixCatalogue DESC) AS rn
  FROM dbo.Produit p WHERE p.Famille = @Famille AND p.Actif = 1
)
UPDATE p SET PrixCatalogue = p.PrixCatalogue * (1 + @Taux / 100)
FROM dbo.Produit p JOIN cte ON cte.ProduitId = p.ProduitId
WHERE cte.rn <= 10;

CREATE TABLE #tmp (Id int, Code varchar(10));
INSERT INTO #tmp SELECT ProduitId, Reference FROM dbo.Produit WHERE Famille = 'X';
SELECT t.* FROM #tmp t JOIN dbo.Stock s ON s.ProduitId = t.Id WHERE t.Code = 'ABC';

MERGE dbo.Stock AS cible
USING (SELECT ProduitId, 'PAR' AS Entrepot, 0 AS Q FROM dbo.Produit WHERE Actif = 1) AS src
ON cible.ProduitId = src.ProduitId AND cible.Entrepot = src.Entrepot
WHEN NOT MATCHED THEN INSERT (ProduitId, Entrepot, Quantite, DateMaj) VALUES (src.ProduitId, src.Entrepot, src.Q, SYSDATETIME());

DECLARE @sql nvarchar(max) = N'SELECT * FROM dbo.Client WHERE Ville = ''' + 'Lyon' + '''';
EXEC (@sql);
EXEC MajStock @x = 1;
SELECT c.ClientId, (SELECT MAX(DateCommande) FROM dbo.Commande o WHERE o.ClientId = c.ClientId) AS Derniere
FROM dbo.Client c OUTER APPLY dbo.fn_Lignes(c.ClientId) f
WHERE c.Email LIKE '%@exemple.fr' AND (c.Ville = 'Lyon' OR c.CodePostal = '69001')
ORDER BY NEWID();
DELETE FROM dbo.Journal;
SET ROWCOUNT 100;
COMMIT
