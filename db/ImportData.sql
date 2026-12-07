USE PawsAndTail;
GO

CREATE TABLE #u (
    [Role] NVARCHAR(50), FullName NVARCHAR(150), [Login] NVARCHAR(100),
    [Password] NVARCHAR(50), Phone NVARCHAR(20), Email NVARCHAR(100),
    Gender NVARCHAR(10), BirthDate NVARCHAR(20)
);
CREATE TABLE #p (
    SKU NVARCHAR(20), [Name] NVARCHAR(100), Category NVARCHAR(100),
    [Description] NVARCHAR(1000), Manufacturer NVARCHAR(100), Supplier NVARCHAR(100),
    Price NVARCHAR(20), Unit NVARCHAR(20), Stock NVARCHAR(20),
    Discount NVARCHAR(20), Photo NVARCHAR(260)
);
CREATE TABLE #a ([Address] NVARCHAR(200), WorkTime NVARCHAR(100), Phone NVARCHAR(20));
CREATE TABLE #o (
    id INT, Composition NVARCHAR(1000), OrderDate NVARCHAR(30), DeliveryDate NVARCHAR(30),
    PickupPointRaw NVARCHAR(200), ClientName NVARCHAR(150), Code INT, [Status] NVARCHAR(50)
);
CREATE TABLE #d (
    LogTime NVARCHAR(30), Device NVARCHAR(100), Event NVARCHAR(100),
    [Value] NVARCHAR(20), Unit NVARCHAR(20), Comment NVARCHAR(200)
);

DECLARE @d NVARCHAR(200) = N'C:\Users\korpa\Desktop\me\programming\college_projects\practice_01\Variant_05\Data\',
        @w NVARCHAR(200) = N'WITH (FIELDTERMINATOR = '';'', FIRSTROW = 2, CODEPAGE = ''65001'')';

EXEC (N'BULK INSERT #a FROM ''' + @d + N'Pickup_points_import.csv'' ' + @w);
EXEC (N'BULK INSERT #u FROM ''' + @d + N'Users_import.csv'' ' + @w);
EXEC (N'BULK INSERT #p FROM ''' + @d + N'Items_import.csv'' ' + @w);
EXEC (N'BULK INSERT #o FROM ''' + @d + N'Orders_import.csv'' ' + @w);
EXEC (N'BULK INSERT #d FROM ''' + @d + N'Device_log_import.csv'' ' + @w);
GO


INSERT INTO Roles ([Name])
SELECT DISTINCT
  CASE
    WHEN LOWER(LTRIM(RTRIM([Role]))) IN  N'Администратор'
    WHEN LOWER(LTRIM(RTRIM([Role]))) IN  N'Авторизованный клиент'
    WHEN LOWER(LTRIM(RTRIM([Role]))) = IN  N'Клиент'
    ELSE LTRIM(RTRIM([Role]))
  END
FROM #u WHERE FullName IS NOT NULL;


INSERT INTO Users (FullName, [Login], PasswordSalt, PasswordHash, Phone, Email, Gender, BirthDate, RoleId)
SELECT x.FullName, x.Login, x.salt, HASHBYTES('SHA2_256', x.salt + x.Password),
       NULLIF(x.Phone, N''), x.Email, x.Gender, x.BirthDate, r.id
FROM (
  SELECT DISTINCT
    u.FullName, u.Login, u.Password, u.Phone, u.Email,
    CASE
      WHEN LOWER(u.Gender) IN N'Женский'
      WHEN LOWER(u.Gender) IN N'Мужской'
      ELSE N'Не указан'
    END AS Gender,
    COALESCE(
      TRY_CONVERT(DATE, u.BirthDate, 120),
      TRY_CONVERT(DATE, u.BirthDate, 104),
      TRY_CONVERT(DATE, u.BirthDate, 103)
    ) AS BirthDate,
    CASE
      WHEN LOWER(u.Role) IN N'Администратор'
      WHEN LOWER(u.Role) IN N'Авторизованный клиент'
      WHEN LOWER(u.Role) = IN N'Клиент'
      ELSE u.Role
    END AS Role,
    CONVERT(NVARCHAR(36), NEWID()) AS salt
  FROM (
    SELECT
      LTRIM(RTRIM([Role])) AS Role,
      REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(FullName)), N'  ', N' '), N'  ', N' '), N'  ', N' ') AS FullName,
      LOWER(LTRIM(RTRIM([Login]))) AS Login,
      ISNULL([Password], N'') AS Password,
      LTRIM(RTRIM(Phone)) AS Phone,
      LOWER(LTRIM(RTRIM(Email))) AS Email,
      LTRIM(RTRIM(Gender)) AS Gender,
      LTRIM(RTRIM(BirthDate)) AS BirthDate,
      ROW_NUMBER() OVER (PARTITION BY LOWER(LTRIM(RTRIM([Login]))) ORDER BY (SELECT NULL)) AS rn
    FROM #u WHERE FullName IS NOT NULL
  ) u
  WHERE u.rn = 1                            
) x
JOIN Roles r ON r.[Name] = x.Role
WHERE x.BirthDate IS NOT NULL;             

-- ============================================================
-- LOOKUPS
-- ============================================================
INSERT INTO Category ([Name])
SELECT DISTINCT UPPER(LEFT(x,1)) + LOWER(SUBSTRING(x,2,200))
FROM (SELECT LTRIM(RTRIM(Category)) x FROM #p WHERE NULLIF(LTRIM(RTRIM(Category)), N'') IS NOT NULL) t;

INSERT INTO Manufacturer ([Name])
SELECT DISTINCT UPPER(LEFT(x,1)) + LOWER(SUBSTRING(x,2,200))
FROM (SELECT LTRIM(RTRIM(Manufacturer)) x FROM #p WHERE NULLIF(LTRIM(RTRIM(Manufacturer)), N'') IS NOT NULL) t;

INSERT INTO Supplier ([Name])
SELECT DISTINCT
  CASE WHEN x LIKE N'%Оранжерея%'    THEN N'ООО «Оранжерея»'
       WHEN x LIKE N'%ФлорОпт%'      THEN N'ООО «ФлорОпт»'
       WHEN x LIKE N'%Цветочный рынок%' THEN N'ООО «Цветочный рынок»'
       WHEN x LIKE N'%Агрофлора%'    THEN N'АО «Агрофлора»'
       WHEN x LIKE N'%Белова%'       THEN N'ИП Белова О. С.'
       ELSE x END
FROM (SELECT LTRIM(RTRIM(Supplier)) x FROM #p WHERE NULLIF(LTRIM(RTRIM(Supplier)), N'') IS NOT NULL) t;

INSERT INTO Unit ([Name])
SELECT DISTINCT CASE WHEN LOWER(LTRIM(RTRIM([Unit]))) = N'штука' THEN N'шт.'
                     ELSE LTRIM(RTRIM([Unit])) END
FROM #p WHERE NULLIF(LTRIM(RTRIM([Unit])), N'') IS NOT NULL;

INSERT INTO OrderStatus ([Name])
SELECT DISTINCT
  CASE WHEN LOWER(x) = N'отменён' THEN N'Отменён'
       ELSE UPPER(LEFT(x,1)) + LOWER(SUBSTRING(x,2,50)) END
FROM (SELECT LTRIM(RTRIM([Status])) x FROM #o WHERE NULLIF(LTRIM(RTRIM([Status])), N'') IS NOT NULL) t;


INSERT INTO PickupPoint (id, [Address], WorkTime, Phone)
SELECT ROW_NUMBER() OVER (ORDER BY g.FirstRow), g.Address, g.WorkTime, g.Phone
FROM (
  SELECT
    LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
      REPLACE([Address], N',', N', '), N'  ', N' '), N'  ', N' '), N'ул ', N'ул. '), N' ,', N','), N'ул..', N'ул.'))) AS Address,
    LTRIM(RTRIM(WorkTime)) AS WorkTime,
    NULLIF(LTRIM(RTRIM(Phone)), N'') AS Phone,
    MIN(rn) AS FirstRow
  FROM (SELECT ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) rn, [Address], WorkTime, Phone FROM #a) t
  GROUP BY LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
             REPLACE([Address], N',', N', '), N'  ', N' '), N'  ', N' '), N'ул ', N'ул. '), N' ,', N','), N'ул..', N'ул.'))),
           LTRIM(RTRIM(WorkTime)), NULLIF(LTRIM(RTRIM(Phone)), N'')
) g;


INSERT INTO Product (SKU, [Name], CategoryId, ManufacturerId, SupplierId, UnitId,
                     Price, Discount, Stock, [Description], Photo)
SELECT
  p.SKU, p.[Name], c.id, m.id, s.id, un.id,
  CASE WHEN p.Price < 0 THEN 0 ELSE p.Price END,
  CASE
    WHEN p.DiscountRaw IS NULL THEN 0
    WHEN p.DiscountRaw < 0 THEN 0
    WHEN p.DiscountRaw > 100 THEN 100
    WHEN p.DiscountRaw BETWEEN 0 AND 1 AND p.DiscountRaw LIKE N'%.%' THEN CAST(p.DiscountRaw * 100 AS INT)
    ELSE CAST(p.DiscountRaw AS INT)
  END,
  CASE WHEN p.StockRaw < 0 THEN 0 ELSE p.StockRaw END,
  NULLIF(LTRIM(RTRIM(p.[Description])), N''),
  NULLIF(LTRIM(RTRIM(p.Photo)), N'')
FROM (
  SELECT
    LTRIM(RTRIM(SKU)) AS SKU,
    LTRIM(RTRIM([Name])) AS [Name],
    UPPER(LEFT(LTRIM(RTRIM(Category)),1)) + LOWER(SUBSTRING(LTRIM(RTRIM(Category)),2,200)) AS Category,
    LTRIM(RTRIM(Manufacturer)) AS Manufacturer,
    LTRIM(RTRIM(Supplier)) AS Supplier,
    [Description],
    TRY_CONVERT(DECIMAL(10,2),
      REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
        LTRIM(RTRIM(Price)),
        N' ', N''), N'руб.', N''), N'р.', N''), N',', N'.'), N'%', N''), N'%', N'')) AS Price,
    TRY_CONVERT(DECIMAL(5,2), REPLACE(REPLACE(LTRIM(RTRIM(Discount)), N'%', N''), N',', N'.')) AS DiscountRaw,
    CASE WHEN LTRIM(RTRIM(Stock)) = N'нет в наличии' THEN 0
         ELSE ISNULL(TRY_CONVERT(INT, LTRIM(RTRIM(Stock))), 0) END AS StockRaw,
    LTRIM(RTRIM(Unit)) AS Unit,
    Photo,
    ROW_NUMBER() OVER (PARTITION BY LTRIM(RTRIM(SKU)) ORDER BY (SELECT NULL)) AS rn
  FROM #p
) p
JOIN Category c     ON c.[Name]     = p.Category
JOIN Manufacturer m ON m.[Name]     = UPPER(LEFT(p.Manufacturer,1)) + LOWER(SUBSTRING(p.Manufacturer,2,200))
JOIN Supplier s     ON s.[Name]     = CASE WHEN p.Supplier LIKE N'%Оранжерея%' THEN N'ООО «Оранжерея»'
                                           WHEN p.Supplier LIKE N'%ФлорОпт%' THEN N'ООО «ФлорОпт»'
                                           WHEN p.Supplier LIKE N'%Цветочный рынок%' THEN N'ООО «Цветочный рынок»'
                                           WHEN p.Supplier LIKE N'%Агрофлора%' THEN N'АО «Агрофлора»'
                                           WHEN p.Supplier LIKE N'%Белова%' THEN N'ИП Белова О. С.'
                                           ELSE p.Supplier END
JOIN Unit un        ON un.[Name]    = CASE WHEN LOWER(p.Unit) = N'штука' THEN N'шт.' ELSE p.Unit END
WHERE p.rn = 1;
GO


SET IDENTITY_INSERT Orders ON;

INSERT INTO Orders (id, OrderDate, DeliveryDate, PickupPointId, UserId, Code, StatusId)
SELECT o.id, o.OrderDate, o.DeliveryDate, a.id, u.id, o.Code, s.id
FROM (
  SELECT
    o.id,
    COALESCE(TRY_CONVERT(DATE, o.OrderDate, 120),
             TRY_CONVERT(DATE, o.OrderDate, 104),
             TRY_CONVERT(DATE, o.OrderDate, 103)) AS OrderDate,
    COALESCE(TRY_CONVERT(DATE, o.DeliveryDate, 120),
             TRY_CONVERT(DATE, o.DeliveryDate, 104),
             TRY_CONVERT(DATE, o.DeliveryDate, 103)) AS DeliveryDate,
    o.PickupPointRaw, o.ClientName, o.Code, o.[Status],
    ROW_NUMBER() OVER (PARTITION BY o.id ORDER BY (SELECT NULL)) AS rn   
  FROM #o o
) o
JOIN OrderStatus s ON s.[Name] = LTRIM(RTRIM(o.[Status]))
LEFT JOIN PickupPoint a
       ON a.id = TRY_CAST(o.PickupPointRaw AS INT)
       OR LOWER(a.[Address]) = LOWER(LTRIM(RTRIM(o.PickupPointRaw)))
LEFT JOIN Users u
       ON LOWER(u.FullName) = LOWER(LTRIM(RTRIM(o.ClientName)))
WHERE o.OrderDate IS NOT NULL
  AND o.rn = 1;

SET IDENTITY_INSERT Orders OFF;
GO


WITH SplitCTE AS (
  SELECT o.id AS OrderId,
         REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
           REPLACE(o.Composition, N' шт.', N''),
           N'<br>', N'~'), N'|', N'~'), N';', N'~'),
           N' x ', N'~'), N' - ', N'~'), N':', N'~'), N',', N'~'), N'  ', N' ') + N'~' AS Rest,
         CAST(N'' AS NVARCHAR(100)) AS Token,
         1 AS Pos
  FROM #o o
  UNION ALL
  SELECT OrderId,
         SUBSTRING(Rest, CHARINDEX(N'~', Rest) + 1, 4000),
         LEFT(Rest, CHARINDEX(N'~', Rest) - 1),
         Pos + 1
  FROM SplitCTE
  WHERE CHARINDEX(N'~', Rest) > 0
),
Tokens AS (
  SELECT OrderId, LTRIM(RTRIM(Token)) AS Token, Pos
  FROM SplitCTE
  WHERE LTRIM(RTRIM(Token)) <> ''
),
Numbered AS (
  SELECT OrderId, Token, ROW_NUMBER() OVER (PARTITION BY OrderId ORDER BY Pos) AS rn
  FROM Tokens
)
INSERT INTO OrderItem (OrderId, ProductId, Quantity)
SELECT n1.OrderId, p.id, TRY_CAST(n2.Token AS INT)
FROM Numbered n1
JOIN Numbered n2 ON n2.OrderId = n1.OrderId AND n2.rn = n1.rn + 1
JOIN Product p ON p.SKU = n1.Token
WHERE n1.rn % 2 = 1
  AND TRY_CAST(n2.Token AS INT) > 0
OPTION (MAXRECURSION 0);
GO


INSERT INTO DeviceLog (LogTime, Device, Event, [Value], Unit, Comment)
SELECT
  COALESCE(
    TRY_CONVERT(DATETIME2(0), d.LogTime, 126),                       
    TRY_CONVERT(DATETIME2(0), d.LogTime, 120),                       
    TRY_CONVERT(DATETIME2(0), REPLACE(d.LogTime, '/', '.'), 4),     
    TRY_CONVERT(DATETIME2(0), d.LogTime, 104)                        
  ),
  N'Датчик T-01',                                                  
  CASE WHEN LOWER(LTRIM(RTRIM(d.Event))) = N'превышение порога' THEN N'Превышение порога'
       ELSE N'Показание' END,
  TRY_CONVERT(DECIMAL(10,3), REPLACE(NULLIF(LTRIM(RTRIM(d.[Value])), N'N/A'), N',', N'.')),
  N'°C',
  NULLIF(LTRIM(RTRIM(d.Comment)), N'')
FROM #d d
WHERE TRY_CONVERT(DECIMAL(10,3), REPLACE(NULLIF(LTRIM(RTRIM(d.[Value])), N'N/A'), N',', N'.')) IS NOT NULL
  AND TRY_CONVERT(DECIMAL(10,3), REPLACE(NULLIF(LTRIM(RTRIM(d.[Value])), N'N/A'), N',', N'.')) <> 999;  -- выброс

DROP TABLE #u, #p, #a, #o, #d;
GO