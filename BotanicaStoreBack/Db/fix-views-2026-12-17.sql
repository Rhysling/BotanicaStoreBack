-- Fix views broken or missing after the SQL Server -> SQLite move (2026-06).
--
--   * vwPlantsAvailable, vwWishListFlat: "Genus + ' ' + Species" is arithmetic in SQLite
--     (PlantName came out as 0). Use || for concatenation.
--   * vwListedPlants, vwPlantPriceSummary: availability text was a placeholder because
--     dbo.fnPricesAvailable_ByPlant was not ported. Reimplemented inline below, matching the
--     T-SQL output: "<PotShorthand>-$<Price 0.00>" joined by " / " in PotSizes.SortOrder, '' if none.
--   * vwShoppingListItems, vwWishListEmail, vwWishListEmailItems: missing entirely
--     (admin shopping-list detail and "email my list" failed). Ported from BotanicaStoreBack.Db.
--
-- Safe to run more than once. Changes views only; no table data is touched.
-- Usage: sqlite3 <database>.db < fix-views-2026-12-17.sql

BEGIN;

DROP VIEW IF EXISTS vwPlantsAvailable;
CREATE VIEW vwPlantsAvailable
AS
SELECT
	p.PlantId,
	p.Genus || ' ' || p.Species AS PlantName,
	ps.Id AS PotSizeId,
	ps.PotDescription,
	ps.PotShorthand,
	ps.SortOrder,
	pp.Price
FROM
	Plants p
	INNER JOIN PlantPrices pp
	ON (p.PlantId = pp.PlantId)
	INNER JOIN PotSizes ps
	ON (pp.PotSizeId = ps.Id)
WHERE
	(pp.IsAvailable = 1) AND
	(p.IsListed = 1) AND
	(p.IsDeleted = 0);

DROP VIEW IF EXISTS vwWishListFlat;
CREATE VIEW vwWishListFlat
AS
SELECT
	w.UserId,
	w.CreatedDate,
	w.LastUpdateDate,
	w.EmailedDate,
	w.IsClosed,
	wi.WlId,
	wi.PlantId,
	p.Genus || ' ' || p.Species AS PlantName,
	wi.PotSizeId,
	ps.PotDescription,
	ps.SortOrder,
	wi.Price,
	wi.Qty,
	pp.Price AS CurrentPrice,
	pp.IsAvailable AS IsCurrentlyAvailable
FROM
	(
	WishLists w
	INNER JOIN WishListItems wi
	ON (w.WlId = wi.WlId)
	INNER JOIN PotSizes ps
	ON (wi.PotSizeId = ps.Id)
	)
	LEFT OUTER JOIN PlantPrices pp
	ON ((wi.PlantId = pp.PlantId) AND (wi.PotSizeId = pp.PotSizeId))
	INNER JOIN Plants p
	ON (pp.PlantId = p.PlantId)
WHERE
	(p.IsDeleted = 0);

DROP VIEW IF EXISTS vwListedPlants;
CREATE VIEW vwListedPlants
AS
SELECT
	p.PlantId,
	p.Genus,
	p.Species,
	p.Family,
	trim(coalesce(p.Description, '')) AS Description,
	p.PlantSize,
	p.PlantType,
	p.PlantZone,
	p.PictureLocation,
	p.IsNwNative,
	p.Pics,
	p.IsFeatured,
	p.Slug,
	coalesce((
		SELECT group_concat(x, ' / ')
		FROM (
			SELECT ps.PotShorthand || '-$' || printf('%.2f', pp.Price) AS x
			FROM PlantPrices pp
			INNER JOIN PotSizes ps ON (pp.PotSizeId = ps.Id)
			WHERE (pp.PlantId = p.PlantId) AND (pp.IsAvailable = 1)
			ORDER BY ps.SortOrder
		)
	), '') AS Availability
FROM
	Plants p
WHERE
	(p.IsListed = 1) AND (p.IsDeleted = 0);

DROP VIEW IF EXISTS vwPlantPriceSummary;
CREATE VIEW vwPlantPriceSummary
AS
SELECT
	p.PlantId,
	p.Genus,
	p.Species,
	coalesce((
		SELECT group_concat(x, ' / ')
		FROM (
			SELECT ps.PotShorthand || '-$' || printf('%.2f', pp.Price) AS x
			FROM PlantPrices pp
			INNER JOIN PotSizes ps ON (pp.PotSizeId = ps.Id)
			WHERE (pp.PlantId = p.PlantId) AND (pp.IsAvailable = 1)
			ORDER BY ps.SortOrder
		)
	), '') AS Available,
	coalesce((
		SELECT group_concat(x, ' / ')
		FROM (
			SELECT ps.PotShorthand || '-$' || printf('%.2f', pp.Price) AS x
			FROM PlantPrices pp
			INNER JOIN PotSizes ps ON (pp.PotSizeId = ps.Id)
			WHERE (pp.PlantId = p.PlantId) AND (pp.IsAvailable = 0)
			ORDER BY ps.SortOrder
		)
	), '') AS NotAvailable
FROM
	Plants p
WHERE
	p.IsDeleted = 0;

DROP VIEW IF EXISTS vwShoppingListItems;
CREATE VIEW vwShoppingListItems
AS
SELECT
	wi.WlId,
	wi.PlantId,
	p.Genus || ' ' || p.Species AS PlantName,
	wi.PotSizeId,
	ps.PotDescription,
	ps.SortOrder,
	wi.Qty,
	wi.Price,
	pp.Price AS CurrentPrice,
	pp.IsAvailable AS IsCurrentlyAvailable
FROM
	WishListItems wi
	INNER JOIN PotSizes ps
	ON (wi.PotSizeId = ps.Id)
	INNER JOIN Plants p
	ON (wi.PlantId = p.PlantId)
	LEFT OUTER JOIN PlantPrices pp
	ON ((wi.PlantId = pp.PlantId) AND (wi.PotSizeId = pp.PotSizeId))
WHERE
	(p.IsDeleted = 0);

DROP VIEW IF EXISTS vwWishListEmail;
CREATE VIEW vwWishListEmail
AS
SELECT
	w.WlId,
	w.UserId,
	w.CreatedDate,
	w.LastUpdateDate,
	w.EmailedDate,
	w.IsClosed,
	u.Email,
	u.FullName
FROM
	WishLists w
	INNER JOIN Users u
	ON (w.UserId = u.UserId);

DROP VIEW IF EXISTS vwWishListEmailItems;
CREATE VIEW vwWishListEmailItems
AS
SELECT
	wi.WlId,
	wi.PlantId,
	p.Genus || ' ' || p.Species AS PlantName,
	wi.PotSizeId,
	ps.PotDescription,
	wi.Price,
	wi.Qty
FROM
	WishListItems wi
	INNER JOIN PotSizes ps
	ON (wi.PotSizeId = ps.Id)
	INNER JOIN Plants p
	ON (wi.PlantId = p.PlantId);

COMMIT;
