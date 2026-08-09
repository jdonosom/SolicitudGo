-- =============================================
-- PostgreSQL - Funciones y Procedimientos Almacenados
-- =============================================

-- =============================================
-- FN: Crear un nuevo documento en el flujo
-- =============================================
CREATE OR REPLACE FUNCTION usp_CreateDocument(
    p_FlowId UUID,
    p_DocumentName VARCHAR(255),
    p_DocumentType VARCHAR(100),
    p_XMLContent TEXT,
    p_CreatedBy UUID,
    OUT p_DocumentId UUID
) RETURNS UUID AS $$
DECLARE
    v_FirstStageId UUID;
    v_XMLHash VARCHAR(64);
BEGIN
    -- Obtener la primera etapa del flujo
    SELECT StageId INTO v_FirstStageId
    FROM FlowStages
    WHERE FlowId = p_FlowId
    ORDER BY StageOrder
    LIMIT 1;
    
    IF v_FirstStageId IS NULL THEN
        RAISE EXCEPTION 'El flujo no tiene etapas definidas';
    END IF;
    
    -- Calcular hash del XML
    v_XMLHash := encode(sha256(p_XMLContent::bytea), 'hex');
    
    -- Crear el documento
    p_DocumentId := gen_random_uuid();
    
    INSERT INTO Documents (DocumentId, FlowId, DocumentName, DocumentType, CurrentStageId, Status, CreatedBy)
    VALUES (p_DocumentId, p_FlowId, p_DocumentName, p_DocumentType, v_FirstStageId, 'Pending', p_CreatedBy);
    
    -- Crear la primera versión XML
    INSERT INTO DocumentXMLVersions (DocumentId, StageId, XMLContent, XMLHash, CreatedBy)
    VALUES (p_DocumentId, v_FirstStageId, p_XMLContent, v_XMLHash, p_CreatedBy);
    
    -- Crear tareas en la bandeja de entrada para los usuarios de la primera etapa
    INSERT INTO InboxTasks (DocumentId, StageId, UserId, TaskType, Priority, DueDate)
    SELECT p_DocumentId, v_FirstStageId, UserId, 'Signature', 5, CURRENT_TIMESTAMP + INTERVAL '7 days'
    FROM StageUsers
    WHERE StageId = v_FirstStageId;
    
    -- Actualizar estado del documento a En Progreso
    UPDATE Documents SET Status = 'InProgress' WHERE DocumentId = p_DocumentId;
    
    RETURN;
END;
$$ LANGUAGE plpgsql;

-- =============================================
-- FN: Obtener bandeja de entrada de un usuario
-- =============================================
CREATE OR REPLACE FUNCTION usp_GetUserInbox(p_UserId UUID)
RETURNS TABLE (
    TaskId UUID,
    DocumentId UUID,
    DocumentName VARCHAR(255),
    DocumentType VARCHAR(100),
    FlowName VARCHAR(255),
    StageName VARCHAR(255),
    StageOrder INTEGER,
    TaskType VARCHAR(50),
    Status VARCHAR(50),
    Priority INTEGER,
    DueDate TIMESTAMP,
    CreatedAt TIMESTAMP,
    XMLContent TEXT,
    SignatureCount INTEGER
) AS $$
BEGIN
    RETURN QUERY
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
    WHERE it.UserId = p_UserId AND it.Status = 'Pending'
    ORDER BY it.Priority ASC, it.DueDate ASC;
END;
$$ LANGUAGE plpgsql;

-- =============================================
-- FN: Firmar documento
-- =============================================
CREATE OR REPLACE FUNCTION usp_SignDocument(
    p_TaskId UUID,
    p_UserId UUID,
    p_SignatureData TEXT,
    p_Comments TEXT DEFAULT NULL,
    p_IPAddress VARCHAR(45) DEFAULT NULL
) RETURNS VOID AS $$
DECLARE
    v_DocumentId UUID;
    v_StageId UUID;
    v_RequiredSignatures INTEGER;
    v_CurrentSignatureCount INTEGER;
    v_NextStageId UUID;
    v_CurrentStageOrder INTEGER;
    v_XMLContent TEXT;
    v_XMLHash VARCHAR(64);
    v_SignatureHash VARCHAR(64);
    v_CreatedBy UUID;
BEGIN
    -- Obtener información de la tarea
    SELECT DocumentId, StageId INTO v_DocumentId, v_StageId
    FROM InboxTasks
    WHERE TaskId = p_TaskId AND UserId = p_UserId AND Status = 'Pending';
    
    IF v_DocumentId IS NULL THEN
        RAISE EXCEPTION 'Tarea no encontrada o ya completada';
    END IF;
    
    -- Calcular hash de la firma
    v_SignatureHash := encode(sha256(p_SignatureData::bytea), 'hex');
    
    -- Registrar la firma
    INSERT INTO Signatures (DocumentId, StageId, UserId, SignatureData, SignatureHash, IPAddress, Comments)
    VALUES (v_DocumentId, v_StageId, p_UserId, p_SignatureData, v_SignatureHash, p_IPAddress, p_Comments);
    
    -- Actualizar conteo de firmas en la versión XML
    UPDATE DocumentXMLVersions
    SET SignatureCount = SignatureCount + 1,
        SignedXML = COALESCE(SignedXML, '') || p_SignatureData
    WHERE DocumentId = v_DocumentId AND StageId = v_StageId;
    
    -- Verificar si se completaron las firmas requeridas en esta etapa
    SELECT fs.RequiredSignatures INTO v_RequiredSignatures
    FROM FlowStages fs
    WHERE fs.StageId = v_StageId;
    
    SELECT COUNT(*) INTO v_CurrentSignatureCount
    FROM Signatures
    WHERE DocumentId = v_DocumentId AND StageId = v_StageId AND IsValid = TRUE;
    
    -- Mover tarea a bandeja de salida
    INSERT INTO OutboxTasks (DocumentId, StageId, UserId, TaskType, Status, CompletedAt, CompletionComments)
    SELECT DocumentId, StageId, UserId, TaskType, 'Completed', CURRENT_TIMESTAMP, p_Comments
    FROM InboxTasks
    WHERE TaskId = p_TaskId;
    
    UPDATE InboxTasks SET Status = 'Completed', CompletedAt = CURRENT_TIMESTAMP WHERE TaskId = p_TaskId;
    
    -- Si se completaron las firmas, avanzar a la siguiente etapa
    IF v_CurrentSignatureCount >= v_RequiredSignatures THEN
        -- Buscar siguiente etapa
        SELECT StageOrder INTO v_CurrentStageOrder FROM FlowStages WHERE StageId = v_StageId;
        
        SELECT StageId INTO v_NextStageId
        FROM FlowStages
        WHERE FlowId = (SELECT FlowId FROM Documents WHERE DocumentId = v_DocumentId)
          AND StageOrder > v_CurrentStageOrder
        ORDER BY StageOrder
        LIMIT 1;
        
        IF v_NextStageId IS NULL THEN
            -- No hay más etapas, publicar documento
            UPDATE Documents
            SET Status = 'Published',
                CurrentStageId = NULL,
                PublishedAt = CURRENT_TIMESTAMP
            WHERE DocumentId = v_DocumentId;
            
            -- Aquí se debería generar el PDF y actualizar PdfPath
            -- UPDATE Documents SET PdfPath = v_GeneratedPdfPath WHERE DocumentId = v_DocumentId;
        ELSE
            -- Avanzar a la siguiente etapa
            UPDATE Documents SET CurrentStageId = v_NextStageId WHERE DocumentId = v_DocumentId;
            
            -- Obtener contenido XML y usuario creador
            SELECT dv.XMLContent, d.CreatedBy INTO v_XMLContent, v_CreatedBy
            FROM DocumentXMLVersions dv
            INNER JOIN Documents d ON d.DocumentId = dv.DocumentId
            WHERE dv.DocumentId = v_DocumentId AND dv.StageId = v_StageId;
            
            -- Calcular hash del XML
            v_XMLHash := encode(sha256(v_XMLContent::bytea), 'hex');
            
            -- Crear nueva versión XML para la siguiente etapa
            INSERT INTO DocumentXMLVersions (DocumentId, StageId, XMLContent, XMLHash, CreatedBy)
            VALUES (v_DocumentId, v_NextStageId, v_XMLContent, v_XMLHash, v_CreatedBy);
            
            -- Crear tareas para los usuarios de la siguiente etapa
            INSERT INTO InboxTasks (DocumentId, StageId, UserId, TaskType, Priority, DueDate)
            SELECT v_DocumentId, v_NextStageId, UserId, 'Signature', 5, CURRENT_TIMESTAMP + INTERVAL '7 days'
            FROM StageUsers
            WHERE StageId = v_NextStageId;
        END IF;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- =============================================
-- FN: Obtener bandeja de salida de un usuario
-- =============================================
CREATE OR REPLACE FUNCTION usp_GetUserOutbox(p_UserId UUID)
RETURNS TABLE (
    TaskId UUID,
    DocumentId UUID,
    DocumentName VARCHAR(255),
    DocumentType VARCHAR(100),
    FlowName VARCHAR(255),
    StageName VARCHAR(255),
    TaskType VARCHAR(50),
    Status VARCHAR(50),
    CompletedAt TIMESTAMP,
    CompletionComments TEXT
) AS $$
BEGIN
    RETURN QUERY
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
    WHERE ot.UserId = p_UserId
    ORDER BY ot.CompletedAt DESC;
END;
$$ LANGUAGE plpgsql;

-- =============================================
-- FN: Obtener documento publicado
-- =============================================
CREATE OR REPLACE FUNCTION usp_GetPublishedDocument(p_DocumentId UUID)
RETURNS TABLE (
    DocumentId UUID,
    DocumentName VARCHAR(255),
    DocumentType VARCHAR(100),
    FlowName VARCHAR(255),
    Status VARCHAR(50),
    PublishedAt TIMESTAMP,
    PdfPath TEXT,
    SignedXML TEXT,
    XMLContent TEXT
) AS $$
BEGIN
    RETURN QUERY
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
    WHERE d.DocumentId = p_DocumentId AND d.Status = 'Published';
END;
$$ LANGUAGE plpgsql;

-- =============================================
-- FN: Rechazar documento
-- =============================================
CREATE OR REPLACE FUNCTION usp_RejectDocument(
    p_TaskId UUID,
    p_UserId UUID,
    p_Comments TEXT
) RETURNS VOID AS $$
DECLARE
    v_DocumentId UUID;
BEGIN
    SELECT DocumentId INTO v_DocumentId
    FROM InboxTasks
    WHERE TaskId = p_TaskId AND UserId = p_UserId AND Status = 'Pending';
    
    IF v_DocumentId IS NULL THEN
        RAISE EXCEPTION 'Tarea no encontrada o ya completada';
    END IF;
    
    -- Mover tarea a bandeja de salida como rechazada
    INSERT INTO OutboxTasks (DocumentId, StageId, UserId, TaskType, Status, CompletedAt, CompletionComments)
    SELECT DocumentId, StageId, UserId, TaskType, 'Rejected', CURRENT_TIMESTAMP, p_Comments
    FROM InboxTasks
    WHERE TaskId = p_TaskId;
    
    UPDATE InboxTasks SET Status = 'Rejected', CompletedAt = CURRENT_TIMESTAMP WHERE TaskId = p_TaskId;
    
    -- Actualizar estado del documento
    UPDATE Documents SET Status = 'Rejected' WHERE DocumentId = v_DocumentId;
END;
$$ LANGUAGE plpgsql;
