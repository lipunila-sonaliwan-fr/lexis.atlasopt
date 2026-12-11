-- Procédure de démonstration (fictive) : recherche et relance des commandes
CREATE PROCEDURE dbo.ps_RechercherCommandes
    @CodeClient  nvarchar(12) = NULL,
    @Statut      varchar(10)  = NULL,
    @Annee       int,
    @Mois        int,
    @Ville       varchar(60)  = NULL
AS
BEGIN
    DECLARE @NbCommandes int;
    DECLARE @Resultat TABLE (CommandeId int, ClientId int, Montant decimal(15, 2));

    -- recherche multicritère
    INSERT INTO @Resultat (CommandeId, ClientId, Montant)
    SELECT c.CommandeId, c.ClientId, c.MontantHT
    FROM Commande c
    JOIN Client cl ON cl.ClientId = c.ClientId
    WHERE YEAR(c.DateCommande) = @Annee
      AND MONTH(c.DateCommande) = @Mois
      AND (@Statut IS NULL OR c.Statut = @Statut)
      AND (@CodeClient IS NULL OR cl.CodeClient = @CodeClient)
      AND ISNULL(cl.Ville, '') = ISNULL(@Ville, '');

    IF (SELECT COUNT(*) FROM @Resultat) = 0
    BEGIN
        RETURN 0;
    END

    -- détail des commandes
    SELECT *
    FROM Commande c
    WHERE c.CommandeId IN (SELECT DISTINCT r.CommandeId FROM @Resultat r)
    ORDER BY c.DateCommande DESC;

    -- clients sans relance depuis 30 jours
    SELECT cl.CodeClient, cl.RaisonSociale, dbo.fn_ChiffreAffaires(cl.ClientId) AS CA
    FROM Client cl
    WHERE UPPER(cl.CodeClient) LIKE N'C0%'
      AND cl.ClientId NOT IN (SELECT ClientId FROM Relance WHERE DATEDIFF(day, DateRelance, GETDATE()) < 30)
      AND LEFT(cl.CodePostal, 2) = '75'
      AND cl.Categorie = 'A';

    -- produits à réapprovisionner, ligne à ligne
    DECLARE @ProduitId int, @Qte int;
    DECLARE c_stock CURSOR FOR
        SELECT s.ProduitId, s.Quantite FROM Stock s WHERE s.Quantite + 10 < 50 AND s.Entrepot = 'PAR';
    OPEN c_stock;
    FETCH NEXT FROM c_stock INTO @ProduitId, @Qte;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        INSERT INTO Relance (RelanceId, ClientId, CommandeId, DateRelance, Motif)
        SELECT MAX(RelanceId) + 1, 0, NULL, GETDATE(), 'STOCK' FROM Relance;
        UPDATE Produit SET Actif = 0 WHERE ProduitId = @ProduitId AND LEN(Reference) > 0;
        FETCH NEXT FROM c_stock INTO @ProduitId, @Qte;
    END
    CLOSE c_stock;
    DEALLOCATE c_stock;

    SELECT @NbCommandes = COUNT(*) FROM Commande WHERE CAST(DateCommande AS date) = CAST(GETDATE() AS date) AND Statut = 'NOUVELLE';
    IF @NbCommandes > 0
        PRINT 'Commandes du jour à traiter';

    SELECT @@IDENTITY AS DernierId;
END
