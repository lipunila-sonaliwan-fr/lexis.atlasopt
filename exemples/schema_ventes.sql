-- Schéma de démonstration (fictif) : base VENTES
-- Obtenu normalement par le script de collecte (bouton « Script de collecte SSMS »)
CREATE TABLE [dbo].[Client] (
  [ClientId] int NOT NULL,
  [CodeClient] varchar(12) NOT NULL,
  [RaisonSociale] nvarchar(120) NOT NULL,
  [Ville] varchar(60) NULL,
  [CodePostal] char(5) NULL,
  [Categorie] char(1) NOT NULL,
  [Email] varchar(200) NULL,
  [DateCreation] datetime2(0) NOT NULL,
  [Actif] bit NOT NULL,
  CONSTRAINT [PK_Client] PRIMARY KEY CLUSTERED ([ClientId])
);
-- @lignes dbo.Client 185000
-- @distincts dbo.Client.Categorie 4
-- @distincts dbo.Client.Ville 3200
CREATE UNIQUE NONCLUSTERED INDEX [UX_Client_CodeClient] ON [dbo].[Client] ([CodeClient]);

CREATE TABLE [dbo].[Commande] (
  [CommandeId] int NOT NULL,
  [NumeroCommande] varchar(20) NOT NULL,
  [ClientId] int NOT NULL,
  [DateCommande] datetime NOT NULL,
  [Statut] varchar(10) NOT NULL,
  [MontantHT] decimal(15, 2) NOT NULL,
  [Canal] varchar(10) NULL,
  [Commentaire] nvarchar(max) NULL,
  CONSTRAINT [PK_Commande] PRIMARY KEY CLUSTERED ([CommandeId])
);
-- @lignes dbo.Commande 4200000
-- @distincts dbo.Commande.Statut 6
-- @distincts dbo.Commande.ClientId 160000
CREATE NONCLUSTERED INDEX [IX_Commande_Statut] ON [dbo].[Commande] ([Statut]);
CREATE NONCLUSTERED INDEX [IX_Commande_Statut_Date] ON [dbo].[Commande] ([Statut], [DateCommande]);

CREATE TABLE [dbo].[LigneCommande] (
  [LigneId] bigint NOT NULL,
  [CommandeId] int NOT NULL,
  [ProduitId] int NOT NULL,
  [Quantite] int NOT NULL,
  [PrixUnitaire] decimal(15, 2) NOT NULL,
  [Remise] decimal(5, 2) NULL,
  CONSTRAINT [PK_LigneCommande] PRIMARY KEY CLUSTERED ([LigneId])
);
-- @lignes dbo.LigneCommande 16800000

CREATE TABLE [dbo].[Produit] (
  [ProduitId] int NOT NULL,
  [Reference] varchar(30) NOT NULL,
  [Libelle] nvarchar(200) NOT NULL,
  [Famille] varchar(20) NOT NULL,
  [PrixCatalogue] decimal(15, 2) NOT NULL,
  [Actif] bit NOT NULL,
  CONSTRAINT [PK_Produit] PRIMARY KEY CLUSTERED ([ProduitId])
);
-- @lignes dbo.Produit 24000

CREATE TABLE [dbo].[Stock] (
  [ProduitId] int NOT NULL,
  [Entrepot] char(3) NOT NULL,
  [Quantite] int NOT NULL,
  [DateMaj] datetime2(0) NOT NULL,
  CONSTRAINT [PK_Stock] PRIMARY KEY CLUSTERED ([ProduitId], [Entrepot])
);
-- @lignes dbo.Stock 96000

CREATE TABLE [dbo].[Relance] (
  [RelanceId] int NOT NULL,
  [ClientId] int NOT NULL,
  [CommandeId] int NULL,
  [DateRelance] datetime NOT NULL,
  [Motif] varchar(40) NOT NULL,
  CONSTRAINT [PK_Relance] PRIMARY KEY CLUSTERED ([RelanceId])
);
-- @lignes dbo.Relance 650000

CREATE TABLE [dbo].[Parametre] (
  [Cle] varchar(40) NOT NULL PRIMARY KEY,
  [Valeur] nvarchar(200) NULL
);
-- @lignes dbo.Parametre 40
