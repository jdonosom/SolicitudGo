namespace SignatureFlow.Core.Entities;

public class User
{
    public Guid UserId { get; set; }
    public string Username { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public bool IsActive { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime UpdatedAt { get; set; }
}

public class SignatureFlow
{
    public Guid FlowId { get; set; }
    public string FlowName { get; set; } = string.Empty;
    public string? Description { get; set; }
    public bool IsActive { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime UpdatedAt { get; set; }
}

public class FlowStage
{
    public Guid StageId { get; set; }
    public Guid FlowId { get; set; }
    public int StageOrder { get; set; }
    public string StageName { get; set; } = string.Empty;
    public string? Description { get; set; }
    public int RequiredSignatures { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class StageUser
{
    public Guid StageUserId { get; set; }
    public Guid StageId { get; set; }
    public Guid UserId { get; set; }
    public bool CanDelegate { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class Document
{
    public Guid DocumentId { get; set; }
    public Guid FlowId { get; set; }
    public string DocumentName { get; set; } = string.Empty;
    public string DocumentType { get; set; } = string.Empty;
    public Guid? CurrentStageId { get; set; }
    public string Status { get; set; } = "Pending";
    public Guid CreatedBy { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? PublishedAt { get; set; }
    public string? PdfPath { get; set; }
}

public class DocumentXMLVersion
{
    public Guid VersionId { get; set; }
    public Guid DocumentId { get; set; }
    public Guid StageId { get; set; }
    public string XMLContent { get; set; } = string.Empty;
    public string XMLHash { get; set; } = string.Empty;
    public string? SignedXML { get; set; }
    public int SignatureCount { get; set; }
    public DateTime CreatedAt { get; set; }
    public Guid CreatedBy { get; set; }
}

public class Signature
{
    public Guid SignatureId { get; set; }
    public Guid DocumentId { get; set; }
    public Guid StageId { get; set; }
    public Guid UserId { get; set; }
    public string SignatureData { get; set; } = string.Empty;
    public string SignatureHash { get; set; } = string.Empty;
    public DateTime SignedAt { get; set; }
    public string? IPAddress { get; set; }
    public string? Comments { get; set; }
    public bool IsValid { get; set; }
}

public class InboxTask
{
    public Guid TaskId { get; set; }
    public Guid DocumentId { get; set; }
    public Guid StageId { get; set; }
    public Guid UserId { get; set; }
    public string TaskType { get; set; } = "Signature";
    public string Status { get; set; } = "Pending";
    public int Priority { get; set; } = 5;
    public DateTime? DueDate { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? CompletedAt { get; set; }
}

public class OutboxTask
{
    public Guid TaskId { get; set; }
    public Guid DocumentId { get; set; }
    public Guid StageId { get; set; }
    public Guid UserId { get; set; }
    public string TaskType { get; set; } = string.Empty;
    public string Status { get; set; } = "Completed";
    public DateTime CompletedAt { get; set; }
    public string? CompletionComments { get; set; }
}
