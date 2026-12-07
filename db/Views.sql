USE PawsAndTail;
GO

CREATE VIEW vw_Catalog AS
SELECT p.id, p.SKU, p.[Name], c.[Name] AS Category, m.[Name] AS Manufacturer,
       s.[Name] AS Supplier, un.[Name] AS Unit, p.Price, p.Discount, p.Stock,
       p.[Description], p.Photo
FROM Product p
JOIN Category c     ON c.id = p.CategoryId
JOIN Manufacturer m ON m.id = p.ManufacturerId
JOIN Supplier s     ON s.id = p.SupplierId
JOIN Unit un        ON un.id = p.UnitId;
GO

CREATE VIEW vw_Orders AS
SELECT o.id, o.Code, st.[Name] AS [Status], a.[Address] AS PickupAddress,
       o.OrderDate, o.DeliveryDate, u.FullName AS ClientName
FROM Orders o
JOIN OrderStatus st   ON st.id = o.StatusId
LEFT JOIN PickupPoint a ON a.id = o.PickupPointId
LEFT JOIN Users u       ON u.id = o.UserId;
GO

CREATE VIEW vw_OrderItems AS
SELECT oi.OrderId, p.SKU, p.[Name], oi.Quantity, p.Price, p.Discount,
       CAST(ROUND(p.Price * oi.Quantity * (100 - p.Discount) / 100.0, 2) AS DECIMAL(12,2)) AS Total
FROM OrderItem oi
JOIN Product p ON p.id = oi.ProductId;
GO