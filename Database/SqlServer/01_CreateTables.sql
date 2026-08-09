-- =============================================
-- SQL Server - Estructura de Datos para Flujo de Firmas
-- =============================================

-- Tabla de Usuarios
CREATE TABLE Users (
    UserId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    Username NVARCHAR(100) NOT NULL UNIQUE,
    Email NVARCHAR(255) NOT NULL,
    FullName NVARCHAR(255) NOT NULL,
    IsActive BIT NOT NULL DEFAULT 1,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    UpdatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- Tabla de Flujos de Firma
CREATE TABLE SignatureFlows (
    FlowId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    FlowName NVARCHAR(255) NOT NULL,
    Description NVARCHAR(MAX),
    IsActive BIT NOT NULL DEFAULT 1,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    UpdatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

-- Tabla de Etapas del Flujo
CREATE TABLE FlowStages (
    StageId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    FlowId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES SignatureFlows(FlowId),
    StageOrder INT NOT NULL,
    StageName NVARCHAR(255) NOT NULL,
    Description NVARCHAR(MAX),
    RequiredSignatures INT NOT NULL DEFAULT 1,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_FlowStage_Order UNIQUE (FlowId, StageOrder)
);

-- Tabla de Usuarios Asignados a Etapas
CREATE TABLE StageUsers (
    StageUserId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    StageId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES FlowStages(StageId),
    UserId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Users(UserId),
    CanDelegate BIT NOT NULL DEFAULT 0,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_StageUser UNIQUE (StageId, UserId)
);

-- Tabla de Documentos
CREATE TABLE Documents (
    DocumentId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    FlowId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES SignatureFlows(FlowId),
    DocumentName NVARCHAR(255) NOT NULL,
    DocumentType NVARCHAR(100) NOT NULL,
    CurrentStageId UNIQUEIDENTIFIER FOREIGN KEY REFERENCES FlowStages(StageId),
    Status NVARCHAR(50) NOT NULL DEFAULT 'Pending', -- Pending, InProgress, Signed, Published, Rejected
    CreatedBy UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Users(UserId),
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    PublishedAt DATETIME2 NULL,
    PdfPath NVARCHAR(MAX) NULL,
    CONSTRAINT CHK_DocumentStatus CHECK (Status IN ('Pending', 'InProgress', 'Signed', 'Published', 'Rejected'))
);

-- Tabla de Versiones XML del Documento (historial por etapa)
CREATE TABLE DocumentXMLVersions (
    VersionId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    DocumentId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Documents(DocumentId),
    StageId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES FlowStages(StageId),
    XMLContent NVARCHAR(MAX) NOT NULL,
    XMLHash NVARCHAR(64) NOT NULL,
    SignedXML NVARCHAR(MAX) NULL,
    SignatureCount INT NOT NULL DEFAULT 0,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CreatedBy UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Users(UserId)
);

-- Tabla de Firmas
CREATE TABLE Signatures (
    SignatureId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    DocumentId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Documents(DocumentId),
    StageId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES FlowStages(StageId),
    UserId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Users(UserId),
    SignatureData NVARCHAR(MAX) NOT NULL, -- Datos de la firma digital
    SignatureHash NVARCHAR(64) NOT NULL,
    SignedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    IPAddress NVARCHAR(45) NULL,
    Comments NVARCHAR(MAX) NULL,
    IsValid BIT NOT NULL DEFAULT 1
);

-- Tabla de Bandeja de Entrada (Tareas pendientes por usuario)
CREATE TABLE InboxTasks (
    TaskId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    DocumentId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Documents(DocumentId),
    StageId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES FlowStages(StageId),
    UserId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Users(UserId),
    TaskType NVARCHAR(50) NOT NULL DEFAULT 'Signature', -- Signature, Review, etc.
    Status NVARCHAR(50) NOT NULL DEFAULT 'Pending', -- Pending, Completed, Rejected, Delegated
    Priority INT NOT NULL DEFAULT 5, -- 1-10, siendo 1 la más alta
    DueDate DATETIME2 NULL,
    CreatedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CompletedAt DATETIME2 NULL,
    CONSTRAINT CHK_TaskStatus CHECK (Status IN ('Pending', 'Completed', 'Rejected', 'Delegated'))
);

-- Tabla de Bandeja de Salida (Tareas completadas por usuario)
CREATE TABLE OutboxTasks (
    TaskId UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
    DocumentId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Documents(DocumentId),
    StageId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES FlowStages(StageId),
    UserId UNIQUEIDENTIFIER NOT NULL FOREIGN KEY REFERENCES Users(UserId),
    TaskType NVARCHAR(50) NOT NULL,
    Status NVARCHAR(50) NOT NULL DEFAULT 'Completed',
    CompletedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CompletionComments NVARCHAR(MAX) NULL
);

-- Índices para optimizar consultas
CREATE INDEX IX_Documents_Status ON Documents(Status);
CREATE INDEX IX_Documents_CurrentStage ON Documents(CurrentStageId);
CREATE INDEX IX_InboxTasks_UserId_Status ON InboxTasks(UserId, Status);
CREATE INDEX IX_InboxTasks_DocumentId ON InboxTasks(DocumentId);
CREATE INDEX IX_Signatures_DocumentId ON Signatures(DocumentId);
CREATE INDEX IX_DocumentXMLVersions_DocumentId ON DocumentXMLVersions(DocumentId);

GO
