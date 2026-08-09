-- =============================================
-- PostgreSQL - Estructura de Datos para Flujo de Firmas
-- =============================================

-- Tabla de Usuarios
CREATE TABLE Users (
    UserId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    Username VARCHAR(100) NOT NULL UNIQUE,
    Email VARCHAR(255) NOT NULL,
    FullName VARCHAR(255) NOT NULL,
    IsActive BOOLEAN NOT NULL DEFAULT TRUE,
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UpdatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Tabla de Flujos de Firma
CREATE TABLE SignatureFlows (
    FlowId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    FlowName VARCHAR(255) NOT NULL,
    Description TEXT,
    IsActive BOOLEAN NOT NULL DEFAULT TRUE,
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UpdatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Tabla de Etapas del Flujo
CREATE TABLE FlowStages (
    StageId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    FlowId UUID NOT NULL REFERENCES SignatureFlows(FlowId),
    StageOrder INTEGER NOT NULL,
    StageName VARCHAR(255) NOT NULL,
    Description TEXT,
    RequiredSignatures INTEGER NOT NULL DEFAULT 1,
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT UQ_FlowStage_Order UNIQUE (FlowId, StageOrder)
);

-- Tabla de Usuarios Asignados a Etapas
CREATE TABLE StageUsers (
    StageUserId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    StageId UUID NOT NULL REFERENCES FlowStages(StageId),
    UserId UUID NOT NULL REFERENCES Users(UserId),
    CanDelegate BOOLEAN NOT NULL DEFAULT FALSE,
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT UQ_StageUser UNIQUE (StageId, UserId)
);

-- Tabla de Documentos
CREATE TABLE Documents (
    DocumentId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    FlowId UUID NOT NULL REFERENCES SignatureFlows(FlowId),
    DocumentName VARCHAR(255) NOT NULL,
    DocumentType VARCHAR(100) NOT NULL,
    CurrentStageId UUID REFERENCES FlowStages(StageId),
    Status VARCHAR(50) NOT NULL DEFAULT 'Pending',
    CreatedBy UUID NOT NULL REFERENCES Users(UserId),
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PublishedAt TIMESTAMP NULL,
    PdfPath TEXT NULL,
    CONSTRAINT CHK_DocumentStatus CHECK (Status IN ('Pending', 'InProgress', 'Signed', 'Published', 'Rejected'))
);

-- Tabla de Versiones XML del Documento (historial por etapa)
CREATE TABLE DocumentXMLVersions (
    VersionId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    DocumentId UUID NOT NULL REFERENCES Documents(DocumentId),
    StageId UUID NOT NULL REFERENCES FlowStages(StageId),
    XMLContent TEXT NOT NULL,
    XMLHash VARCHAR(64) NOT NULL,
    SignedXML TEXT NULL,
    SignatureCount INTEGER NOT NULL DEFAULT 0,
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CreatedBy UUID NOT NULL REFERENCES Users(UserId)
);

-- Tabla de Firmas
CREATE TABLE Signatures (
    SignatureId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    DocumentId UUID NOT NULL REFERENCES Documents(DocumentId),
    StageId UUID NOT NULL REFERENCES FlowStages(StageId),
    UserId UUID NOT NULL REFERENCES Users(UserId),
    SignatureData TEXT NOT NULL,
    SignatureHash VARCHAR(64) NOT NULL,
    SignedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    IPAddress VARCHAR(45) NULL,
    Comments TEXT NULL,
    IsValid BOOLEAN NOT NULL DEFAULT TRUE
);

-- Tabla de Bandeja de Entrada (Tareas pendientes por usuario)
CREATE TABLE InboxTasks (
    TaskId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    DocumentId UUID NOT NULL REFERENCES Documents(DocumentId),
    StageId UUID NOT NULL REFERENCES FlowStages(StageId),
    UserId UUID NOT NULL REFERENCES Users(UserId),
    TaskType VARCHAR(50) NOT NULL DEFAULT 'Signature',
    Status VARCHAR(50) NOT NULL DEFAULT 'Pending',
    Priority INTEGER NOT NULL DEFAULT 5,
    DueDate TIMESTAMP NULL,
    CreatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CompletedAt TIMESTAMP NULL,
    CONSTRAINT CHK_TaskStatus CHECK (Status IN ('Pending', 'Completed', 'Rejected', 'Delegated'))
);

-- Tabla de Bandeja de Salida (Tareas completadas por usuario)
CREATE TABLE OutboxTasks (
    TaskId UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    DocumentId UUID NOT NULL REFERENCES Documents(DocumentId),
    StageId UUID NOT NULL REFERENCES FlowStages(StageId),
    UserId UUID NOT NULL REFERENCES Users(UserId),
    TaskType VARCHAR(50) NOT NULL,
    Status VARCHAR(50) NOT NULL DEFAULT 'Completed',
    CompletedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CompletionComments TEXT NULL
);

-- Índices para optimizar consultas
CREATE INDEX IX_Documents_Status ON Documents(Status);
CREATE INDEX IX_Documents_CurrentStage ON Documents(CurrentStageId);
CREATE INDEX IX_InboxTasks_UserId_Status ON InboxTasks(UserId, Status);
CREATE INDEX IX_InboxTasks_DocumentId ON InboxTasks(DocumentId);
CREATE INDEX IX_Signatures_DocumentId ON Signatures(DocumentId);
CREATE INDEX IX_DocumentXMLVersions_DocumentId ON DocumentXMLVersions(DocumentId);
