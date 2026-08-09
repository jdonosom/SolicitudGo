-- =============================================
-- SQL Server - Procedimientos Almacenados
-- =============================================

-- =============================================
-- SP: Crear un nuevo documento en el flujo
-- =============================================
CREATE OR ALTER PROCEDURE usp_CreateDocument
    @FlowId UNIQUEIDENTIFIER,
    @DocumentName NVARCHAR(255),
    @DocumentType NVARCHAR(100),
    @XMLContent NVARCHAR(MAX),
    @CreatedBy UNIQUEIDENTIFIER,
    @DocumentId UNIQUEIDENTIFIER OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRANSACTION;
    
    BEGIN TRY
        -- Obtener la primera etapa del flujo
        DECLARE @FirstStageId UNIQUEIDENTIFIER;
        SELECT TOP 1 @FirstStageId = StageId 
        FROM FlowStages 
        WHERE FlowId = @FlowId 
        ORDER BY StageOrder;
        
        IF @FirstStageId IS NULL
        BEGIN
            RAISERROR('El flujo no tiene etapas definidas', 16, 1);
            RETURN;
        END
        
        -- Calcular hash del XML
        DECLARE @XMLHash NVARCHAR(64);
        SET @XMLHash = HASHBYTES('SHA2_256', CAST(@XMLContent AS NVARCHAR));
        
        -- Crear el documento
        SET @DocumentId = NEWID();
        
        INSERT INTO Documents (DocumentId, FlowId, DocumentName, DocumentType, CurrentStageId, Status, CreatedBy)
        VALUES (@DocumentId, @FlowId, @DocumentName, @DocumentType, @FirstStageId, 'Pending', @CreatedBy);
        
        -- Crear la primera versión XML
        INSERT INTO DocumentXMLVersions (DocumentId, StageId, XMLContent, XMLHash, CreatedBy)
        VALUES (@DocumentId, @FirstStageId, @XMLContent, @XMLHash, @CreatedBy);
        
        -- Crear tareas en la bandeja de entrada para los usuarios de la primera etapa
        INSERT INTO InboxTasks (DocumentId, StageId, UserId, TaskType, Priority, DueDate)
        SELECT @DocumentId, @FirstStageId, UserId, 'Signature', 5, DATEADD(DAY, 7, GETDATE())
        FROM StageUsers
        WHERE StageId = @FirstStageId;
        
        -- Actualizar estado del documento a En Progreso
        UPDATE Documents SET Status = 'InProgress' WHERE DocumentId = @DocumentId;
        
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =============================================
-- SP: Obtener bandeja de entrada de un usuario
-- =============================================
CREATE OR ALTER PROCEDURE usp_GetUserInbox
    @UserId UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        it.TaskId,
        d.DocumentId,
        d.DocumentName,
        d.DocumentType,
        sf.FlowName,
        fs.StageName,
        fs.StageOrder,
        it.TaskType,
        it.Status,
        it.Priority,
        it.DueDate,
        it.CreatedAt,
        dv.XMLContent,
        dv.SignatureCount
    FROM InboxTasks it
    INNER JOIN Documents d ON it.DocumentId = d.DocumentId
    INNER JOIN SignatureFlows sf ON d.FlowId = sf.FlowId
    INNER JOIN FlowStages fs ON it.StageId = fs.StageId
    INNER JOIN DocumentXMLVersions dv ON d.DocumentId = dv.DocumentId AND it.StageId = dv.StageId
    WHERE it.UserId = @UserId AND it.Status = 'Pending'
    ORDER BY it.Priority ASC, it.DueDate ASC;
END
GO

-- =============================================
-- SP: Firmar documento
-- =============================================
CREATE OR ALTER PROCEDURE usp_SignDocument
    @TaskId UNIQUEIDENTIFIER,
    @UserId UNIQUEIDENTIFIER,
    @SignatureData NVARCHAR(MAX),
    @Comments NVARCHAR(MAX) = NULL,
    @IPAddress NVARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRANSACTION;
    
    BEGIN TRY
        -- Obtener información de la tarea
        DECLARE @DocumentId UNIQUEIDENTIFIER;
        DECLARE @StageId UNIQUEIDENTIFIER;
        DECLARE @CurrentStatus NVARCHAR(50);
        
        SELECT @DocumentId = DocumentId, @StageId = StageId
        FROM InboxTasks
        WHERE TaskId = @TaskId AND UserId = @UserId AND Status = 'Pending';
        
        IF @DocumentId IS NULL
        BEGIN
            RAISERROR('Tarea no encontrada o ya completada', 16, 1);
            RETURN;
        END
        
        -- Obtener estado actual del documento
        SELECT @CurrentStatus = Status FROM Documents WHERE DocumentId = @DocumentId;
        
        -- Calcular hash de la firma
        DECLARE @SignatureHash NVARCHAR(64);
        SET @SignatureHash = HASHBYTES('SHA2_256', CAST(@SignatureData AS NVARCHAR));
        
        -- Registrar la firma
        INSERT INTO Signatures (DocumentId, StageId, UserId, SignatureData, SignatureHash, IPAddress, Comments)
        VALUES (@DocumentId, @StageId, @UserId, @SignatureData, @SignatureHash, @IPAddress, @Comments);
        
        -- Actualizar conteo de firmas en la versión XML
        UPDATE dv
        SET dv.SignatureCount = dv.SignatureCount + 1,
            dv.SignedXML = CASE WHEN dv.SignedXML IS NULL THEN @SignatureData ELSE dv.SignedXML + @SignatureData END
        FROM DocumentXMLVersions dv
        WHERE dv.DocumentId = @DocumentId AND dv.StageId = @StageId;
        
        -- Verificar si se completaron las firmas requeridas en esta etapa
        DECLARE @RequiredSignatures INT;
        DECLARE @CurrentSignatureCount INT;
        
        SELECT @RequiredSignatures = fs.RequiredSignatures
        FROM FlowStages fs
        WHERE fs.StageId = @StageId;
        
        SELECT @CurrentSignatureCount = COUNT(*)
        FROM Signatures
        WHERE DocumentId = @DocumentId AND StageId = @StageId AND IsValid = 1;
        
        -- Mover tarea a bandeja de salida
        INSERT INTO OutboxTasks (DocumentId, StageId, UserId, TaskType, Status, CompletedAt, CompletionComments)
        SELECT DocumentId, StageId, UserId, TaskType, 'Completed', GETDATE(), @Comments
        FROM InboxTasks
        WHERE TaskId = @TaskId;
        
        UPDATE InboxTasks SET Status = 'Completed', CompletedAt = GETDATE() WHERE TaskId = @TaskId;
        
        -- Si se completaron las firmas, avanzar a la siguiente etapa
        IF @CurrentSignatureCount >= @RequiredSignatures
        BEGIN
            -- Buscar siguiente etapa
            DECLARE @NextStageId UNIQUEIDENTIFIER;
            DECLARE @CurrentStageOrder INT;
            
            SELECT @CurrentStageOrder = StageOrder FROM FlowStages WHERE StageId = @StageId;
            
            SELECT TOP 1 @NextStageId = StageId
            FROM FlowStages
            WHERE FlowId = (SELECT FlowId FROM Documents WHERE DocumentId = @DocumentId)
              AND StageOrder > @CurrentStageOrder
            ORDER BY StageOrder;
            
            IF @NextStageId IS NULL
            BEGIN
                -- No hay más etapas, publicar documento
                UPDATE Documents
                SET Status = 'Published',
                    CurrentStageId = NULL,
                    PublishedAt = GETDATE()
                WHERE DocumentId = @DocumentId;
                
                -- Aquí se debería generar el PDF y actualizar PdfPath
                -- UPDATE Documents SET PdfPath = @GeneratedPdfPath WHERE DocumentId = @DocumentId;
            END
            ELSE
            BEGIN
                -- Avanzar a la siguiente etapa
                UPDATE Documents SET CurrentStageId = @NextStageId WHERE DocumentId = @DocumentId;
                
                -- Crear nueva versión XML para la siguiente etapa
                DECLARE @XMLContent NVARCHAR(MAX);
                SELECT @XMLContent = XMLContent FROM DocumentXMLVersions 
                WHERE DocumentId = @DocumentId AND StageId = @StageId;
                
                DECLARE @XMLHash NVARCHAR(64);
                SET @XMLHash = HASHBYTES('SHA2_256', CAST(@XMLContent AS NVARCHAR));
                
                INSERT INTO DocumentXMLVersions (DocumentId, StageId, XMLContent, XMLHash, CreatedBy)
                SELECT @DocumentId, @NextStageId, @XMLContent, @XMLHash, @CreatedBy
                FROM Documents WHERE DocumentId = @DocumentId;
                
                -- Crear tareas para los usuarios de la siguiente etapa
                INSERT INTO InboxTasks (DocumentId, StageId, UserId, TaskType, Priority, DueDate)
                SELECT @DocumentId, @NextStageId, UserId, 'Signature', 5, DATEADD(DAY, 7, GETDATE())
                FROM StageUsers
                WHERE StageId = @NextStageId;
            END
        END
        
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =============================================
-- SP: Obtener bandeja de salida de un usuario
-- =============================================
CREATE OR ALTER PROCEDURE usp_GetUserOutbox
    @UserId UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        ot.TaskId,
        d.DocumentId,
        d.DocumentName,
        d.DocumentType,
        sf.FlowName,
        fs.StageName,
        ot.TaskType,
        ot.Status,
        ot.CompletedAt,
        ot.CompletionComments
    FROM OutboxTasks ot
    INNER JOIN Documents d ON ot.DocumentId = d.DocumentId
    INNER JOIN SignatureFlows sf ON d.FlowId = sf.FlowId
    INNER JOIN FlowStages fs ON ot.StageId = fs.StageId
    WHERE ot.UserId = @UserId
    ORDER BY ot.CompletedAt DESC;
END
GO

-- =============================================
-- SP: Obtener documento publicado
-- =============================================
CREATE OR ALTER PROCEDURE usp_GetPublishedDocument
    @DocumentId UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    
    SELECT 
        d.DocumentId,
        d.DocumentName,
        d.DocumentType,
        sf.FlowName,
        d.Status,
        d.PublishedAt,
        d.PdfPath,
        dv.SignedXML,
        dv.XMLContent
    FROM Documents d
    INNER JOIN SignatureFlows sf ON d.FlowId = sf.FlowId
    INNER JOIN DocumentXMLVersions dv ON d.DocumentId = dv.DocumentId
    WHERE d.DocumentId = @DocumentId AND d.Status = 'Published';
END
GO

-- =============================================
-- SP: Rechazar documento
-- =============================================
CREATE OR ALTER PROCEDURE usp_RejectDocument
    @TaskId UNIQUEIDENTIFIER,
    @UserId UNIQUEIDENTIFIER,
    @Comments NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRANSACTION;
    
    BEGIN TRY
        DECLARE @DocumentId UNIQUEIDENTIFIER;
        
        SELECT @DocumentId = DocumentId
        FROM InboxTasks
        WHERE TaskId = @TaskId AND UserId = @UserId AND Status = 'Pending';
        
        IF @DocumentId IS NULL
        BEGIN
            RAISERROR('Tarea no encontrada o ya completada', 16, 1);
            RETURN;
        END
        
        -- Mover tarea a bandeja de salida como rechazada
        INSERT INTO OutboxTasks (DocumentId, StageId, UserId, TaskType, Status, CompletedAt, CompletionComments)
        SELECT DocumentId, StageId, UserId, TaskType, 'Rejected', GETDATE(), @Comments
        FROM InboxTasks
        WHERE TaskId = @TaskId;
        
        UPDATE InboxTasks SET Status = 'Rejected', CompletedAt = GETDATE() WHERE TaskId = @TaskId;
        
        -- Actualizar estado del documento
        UPDATE Documents SET Status = 'Rejected' WHERE DocumentId = @DocumentId;
        
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
