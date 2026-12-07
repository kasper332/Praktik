CREATE DATABASE PawsAndTail;
GO
USE PawsAndTail;
GO

CREATE TABLE Roles (
    id INT IDENTITY(1,1) PRIMARY KEY,
    [Name] NVARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE Users (
    id INT IDENTITY(1,1) PRIMARY KEY,
    FullName NVARCHAR(150) NOT NULL,
    [Login] NVARCHAR(100) NOT NULL UNIQUE,
    PasswordSalt NVARCHAR(36) NOT NULL,
    PasswordHash VARBINARY(32) NOT NULL,
    Phone NVARCHAR(20) NULL,
    Email NVARCHAR(100) NOT NULL,
    Gender NVARCHAR(10) NOT NULL,
    BirthDate DATE NOT NULL,
    RoleId INT NOT NULL REFERENCES Roles
);

CREATE TABLE Category (
    id INT IDENTITY(1,1) PRIMARY KEY,
    [Name] NVARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE Manufacturer (
    id INT IDENTITY(1,1) PRIMARY KEY,
    [Name] NVARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE Supplier (
    id INT IDENTITY(1,1) PRIMARY KEY,
    [Name] NVARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE Unit (
    id INT IDENTITY(1,1) PRIMARY KEY,
    [Name] NVARCHAR(20) NOT NULL UNIQUE
);

CREATE TABLE OrderStatus (
    id INT IDENTITY(1,1) PRIMARY KEY,
    [Name] NVARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE PickupPoint (
    id INT PRIMARY KEY,
    [Address] NVARCHAR(200) NOT NULL UNIQUE,
    WorkTime NVARCHAR(100) NULL,
    Phone NVARCHAR(20) NULL
);

CREATE TABLE Product (
    id INT IDENTITY(1,1) PRIMARY KEY,
    SKU NVARCHAR(20) NOT NULL UNIQUE,          
    [Name] NVARCHAR(100) NOT NULL,
    CategoryId INT NOT NULL REFERENCES Category,
    ManufacturerId INT NOT NULL REFERENCES Manufacturer,
    SupplierId INT NOT NULL REFERENCES Supplier,
    UnitId INT NOT NULL REFERENCES Unit,
    Price DECIMAL(10,2) NOT NULL CHECK (Price >= 0),
    Discount INT NOT NULL DEFAULT 0 CHECK (Discount BETWEEN 0 AND 100),
    Stock INT NOT NULL CHECK (Stock >= 0),
    [Description] NVARCHAR(1000) NULL,
    Photo NVARCHAR(260) NULL
);

CREATE TABLE Orders (
    id INT IDENTITY(1,1) PRIMARY KEY,
    OrderDate DATE NOT NULL,
    DeliveryDate DATE NULL,
    PickupPointId INT NULL REFERENCES PickupPoint,
    UserId INT NULL REFERENCES Users,
    Code INT NOT NULL,                          -
    StatusId INT NOT NULL REFERENCES OrderStatus
  
);

CREATE TABLE OrderItem (
    OrderId INT NOT NULL REFERENCES Orders ON DELETE CASCADE,
    ProductId INT NOT NULL REFERENCES Product,
    Quantity INT NOT NULL CHECK (Quantity > 0),
    PRIMARY KEY (OrderId, ProductId)
);

CREATE TABLE DeviceLog (
    id INT IDENTITY(1,1) PRIMARY KEY,
    LogTime DATETIME2(0) NOT NULL,
    Device NVARCHAR(100) NOT NULL,
    Event NVARCHAR(100) NOT NULL,
    [Value] DECIMAL(10,3) NULL,
    Unit NVARCHAR(20) NOT NULL,
    Comment NVARCHAR(200) NULL
);
GO