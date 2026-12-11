-- Déclencheur de démonstration (fictif) : mise à jour du stock à la saisie des lignes
CREATE TRIGGER dbo.trg_LigneCommande_Stock
ON dbo.LigneCommande
AFTER INSERT, UPDATE
AS
BEGIN
    DECLARE @ProduitId int, @Quantite int, @CommandeId int;

    SELECT @ProduitId = ProduitId, @Quantite = Quantite, @CommandeId = CommandeId
    FROM inserted;

    UPDATE Stock
    SET Quantite = Quantite - @Quantite, DateMaj = SYSDATETIME()
    WHERE ProduitId = @ProduitId AND Entrepot = 'PAR';

    IF EXISTS (SELECT COUNT(*) FROM Stock WHERE ProduitId = @ProduitId AND Quantite < 0)
        INSERT INTO Relance (RelanceId, ClientId, CommandeId, DateRelance, Motif)
        SELECT NEXT VALUE FOR dbo.seq_Relance, c.ClientId, c.CommandeId, GETDATE(), 'RUPTURE'
        FROM Commande c WHERE c.CommandeId = @CommandeId;

    UPDATE Commande
    SET MontantHT = (SELECT SUM(l.Quantite * l.PrixUnitaire) FROM LigneCommande l WHERE l.CommandeId = Commande.CommandeId)
    WHERE CommandeId = @CommandeId;
END
