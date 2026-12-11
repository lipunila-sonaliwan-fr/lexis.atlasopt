-- Fonction et vue de démonstration (fictives)
CREATE FUNCTION dbo.fn_ChiffreAffaires (@ClientId int)
RETURNS decimal(15, 2)
AS
BEGIN
    DECLARE @CA decimal(15, 2);
    SELECT @CA = SUM(MontantHT)
    FROM dbo.Commande
    WHERE ClientId = @ClientId
      AND Statut <> 'ANNULEE'
      AND DATEDIFF(day, DateCommande, GETDATE()) <= 365;
    RETURN ISNULL(@CA, 0);
END
GO

CREATE VIEW dbo.v_VentesParFamille
AS
SELECT p.Famille, CONVERT(date, c.DateCommande) AS Jour, SUM(l.Quantite * l.PrixUnitaire) AS Montant
FROM dbo.LigneCommande l WITH (NOLOCK)
JOIN dbo.Commande c WITH (NOLOCK) ON c.CommandeId = l.CommandeId
JOIN dbo.Produit p ON p.ProduitId = l.ProduitId
WHERE c.Statut IN ('LIVREE', 'FACTUREE')
  AND SUBSTRING(p.Reference, 1, 3) = 'ELE'
GROUP BY p.Famille, CONVERT(date, c.DateCommande)
UNION
SELECT 'Services', CONVERT(date, c.DateCommande), SUM(c.MontantHT)
FROM dbo.Commande c
WHERE c.Canal = N'WEB' OR c.Statut = 'SERVICE'
GROUP BY CONVERT(date, c.DateCommande);
GO
