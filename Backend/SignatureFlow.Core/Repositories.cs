using System.Data;
using System.Data.SqlClient;
using Npgsql;
using SignatureFlow.Core.Entities;

namespace SignatureFlow.Core.Repositories;

public interface IDatabaseRepository
{
    Task<Guid> CreateDocumentAsync(Guid flowId, string documentName, string documentType, string xmlContent, Guid createdBy);
    Task<List<InboxTaskDTO>> GetUserInboxAsync(Guid userId);
    Task SignDocumentAsync(Guid taskId, Guid userId, string signatureData, string? comments, string? ipAddress);
    Task<List<OutboxTaskDTO>> GetUserOutboxAsync(Guid userId);
    Task<DocumentPublishedDTO?> GetPublishedDocumentAsync(Guid documentId);
    Task RejectDocumentAsync(Guid taskId, Guid userId, string comments);
}

public class InboxTaskDTO
{
    public Guid TaskId { get; set; }
    public Guid DocumentId { get; set; }
    public string DocumentName { get; set; } = string.Empty;
    public string DocumentType { get; set; } = string.Empty;
    public string FlowName { get; set; } = string.Empty;
    public string StageName { get; set; } = string.Empty;
    public int StageOrder { get; set; }
    public string TaskType { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int Priority { get; set; }
    public DateTime? DueDate { get; set; }
    public DateTime CreatedAt { get; set; }
    public string XMLContent { get; set; } = string.Empty;
    public int SignatureCount { get; set; }
}

public class OutboxTaskDTO
{
    public Guid TaskId { get; set; }
    public Guid DocumentId { get; set; }
    public string DocumentName { get; set; } = string.Empty;
    public string DocumentType { get; set; } = string.Empty;
    public string FlowName { get; set; } = string.Empty;
    public string StageName { get; set; } = string.Empty;
    public string TaskType { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime CompletedAt { get; set; }
    public string? CompletionComments { get; set; }
}

public class DocumentPublishedDTO
{
    public Guid DocumentId { get; set; }
    public string DocumentName { get; set; } = string.Empty;
    public string DocumentType { get; set; } = string.Empty;
    public string FlowName { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public DateTime? PublishedAt { get; set; }
    public string? PdfPath { get; set; }
    public string? SignedXML { get; set; }
    public string XMLContent { get; set; } = string.Empty;
}

public class SqlServerRepository : IDatabaseRepository
{
    private readonly string _connectionString;

    public SqlServerRepository(string connectionString)
    {
        _connectionString = connectionString;
    }

    public async Task<Guid> CreateDocumentAsync(Guid flowId, string documentName, string documentType, string xmlContent, Guid createdBy)
    {
        using var connection = new SqlConnection(_connectionString);
        await connection.OpenAsync();

        using var command = new SqlCommand("usp_CreateDocument", connection)
        {
            CommandType = CommandType.StoredProcedure
        };

        command.Parameters.AddWithValue("@FlowId", flowId);
        command.Parameters.AddWithValue("@DocumentName", documentName);
        command.Parameters.AddWithValue("@DocumentType", documentType);
        command.Parameters.AddWithValue("@XMLContent", xmlContent);
        command.Parameters.AddWithValue("@CreatedBy", createdBy);

        var outputParam = new SqlParameter("@DocumentId", SqlDbType.UniqueIdentifier)
        {
            Direction = ParameterDirection.Output
        };
        command.Parameters.Add(outputParam);

        await command.ExecuteNonQueryAsync();

        return (Guid)outputParam.Value!;
    }

    public async Task<List<InboxTaskDTO>> GetUserInboxAsync(Guid userId)
    {
        using var connection = new SqlConnection(_connectionString);
        await connection.OpenAsync();

        using var command = new SqlCommand("usp_GetUserInbox", connection)
        {
            CommandType = CommandType.StoredProcedure
        };

        command.Parameters.AddWithValue("@UserId", userId);

        var tasks = new List<InboxTaskDTO>();

        using var reader = await command.ExecuteReaderAsync();
        while (await reader.ReadAsync())
        {
            tasks.Add(new InboxTaskDTO
            {
                TaskId = reader.GetGuid(0),
                DocumentId = reader.GetGuid(1),
                DocumentName = reader.GetString(2),
                DocumentType = reader.GetString(3),
                FlowName = reader.GetString(4),
                StageName = reader.GetString(5),
                StageOrder = reader.GetInt32(6),
                TaskType = reader.GetString(7),
                Status = reader.GetString(8),
                Priority = reader.GetInt32(9),
                DueDate = reader.IsDBNull(10) ? null : reader.GetDateTime(10),
                CreatedAt = reader.GetDateTime(11),
                XMLContent = reader.GetString(12),
                SignatureCount = reader.GetInt32(13)
            });
        }

        return tasks;
    }

    public async Task SignDocumentAsync(Guid taskId, Guid userId, string signatureData, string? comments, string? ipAddress)
    {
        using var connection = new SqlConnection(_connectionString);
        await connection.OpenAsync();

        using var command = new SqlCommand("usp_SignDocument", connection)
        {
            CommandType = CommandType.StoredProcedure
        };

        command.Parameters.AddWithValue("@TaskId", taskId);
        command.Parameters.AddWithValue("@UserId", userId);
        command.Parameters.AddWithValue("@SignatureData", signatureData);
        
        if (string.IsNullOrEmpty(comments))
            command.Parameters.AddWithValue("@Comments", DBNull.Value);
        else
            command.Parameters.AddWithValue("@Comments", comments);

        if (string.IsNullOrEmpty(ipAddress))
            command.Parameters.AddWithValue("@IPAddress", DBNull.Value);
        else
            command.Parameters.AddWithValue("@IPAddress", ipAddress);

        await command.ExecuteNonQueryAsync();
    }

    public async Task<List<OutboxTaskDTO>> GetUserOutboxAsync(Guid userId)
    {
        using var connection = new SqlConnection(_connectionString);
        await connection.OpenAsync();

        using var command = new SqlCommand("usp_GetUserOutbox", connection)
        {
            CommandType = CommandType.StoredProcedure
        };

        command.Parameters.AddWithValue("@UserId", userId);

        var tasks = new List<OutboxTaskDTO>();

        using var reader = await command.ExecuteReaderAsync();
        while (await reader.ReadAsync())
        {
            tasks.Add(new OutboxTaskDTO
            {
                TaskId = reader.GetGuid(0),
                DocumentId = reader.GetGuid(1),
                DocumentName = reader.GetString(2),
                DocumentType = reader.GetString(3),
                FlowName = reader.GetString(4),
                StageName = reader.GetString(5),
                TaskType = reader.GetString(6),
                Status = reader.GetString(7),
                CompletedAt = reader.GetDateTime(8),
                CompletionComments = reader.IsDBNull(9) ? null : reader.GetString(9)
            });
        }

        return tasks;
    }

    public async Task<DocumentPublishedDTO?> GetPublishedDocumentAsync(Guid documentId)
    {
        using var connection = new SqlConnection(_connectionString);
        await connection.OpenAsync();

        using var command = new SqlCommand("usp_GetPublishedDocument", connection)
        {
            CommandType = CommandType.StoredProcedure
        };

        command.Parameters.AddWithValue("@DocumentId", documentId);

        using var reader = await command.ExecuteReaderAsync();
        if (await reader.ReadAsync())
        {
            return new DocumentPublishedDTO
            {
                DocumentId = reader.GetGuid(0),
                DocumentName = reader.GetString(1),
                DocumentType = reader.GetString(2),
                FlowName = reader.GetString(3),
                Status = reader.GetString(4),
                PublishedAt = reader.IsDBNull(5) ? null : reader.GetDateTime(5),
                PdfPath = reader.IsDBNull(6) ? null : reader.GetString(6),
                SignedXML = reader.IsDBNull(7) ? null : reader.GetString(7),
                XMLContent = reader.GetString(8)
            };
        }

        return null;
    }

    public async Task RejectDocumentAsync(Guid taskId, Guid userId, string comments)
    {
        using var connection = new SqlConnection(_connectionString);
        await connection.OpenAsync();

        using var command = new SqlCommand("usp_RejectDocument", connection)
        {
            CommandType = CommandType.StoredProcedure
        };

        command.Parameters.AddWithValue("@TaskId", taskId);
        command.Parameters.AddWithValue("@UserId", userId);
        command.Parameters.AddWithValue("@Comments", comments);

        await command.ExecuteNonQueryAsync();
    }
}

public class PostgreSQLRepository : IDatabaseRepository
{
    private readonly string _connectionString;

    public PostgreSQLRepository(string connectionString)
    {
        _connectionString = connectionString;
    }

    public async Task<Guid> CreateDocumentAsync(Guid flowId, string documentName, string documentType, string xmlContent, Guid createdBy)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();

        await using var command = new NpgsqlCommand("SELECT * FROM usp_CreateDocument(@p_FlowId, @p_DocumentName, @p_DocumentType, @p_XMLContent, @p_CreatedBy)", connection);
        
        command.Parameters.AddWithValue("p_FlowId", flowId);
        command.Parameters.AddWithValue("p_DocumentName", documentName);
        command.Parameters.AddWithValue("p_DocumentType", documentType);
        command.Parameters.AddWithValue("p_XMLContent", xmlContent);
        command.Parameters.AddWithValue("p_CreatedBy", createdBy);

        var result = await command.ExecuteScalarAsync();
        return (Guid)result!;
    }

    public async Task<List<InboxTaskDTO>> GetUserInboxAsync(Guid userId)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();

        await using var command = new NpgsqlCommand("SELECT * FROM usp_GetUserInbox(@p_UserId)", connection);
        command.Parameters.AddWithValue("p_UserId", userId);

        var tasks = new List<InboxTaskDTO>();

        await using var reader = await command.ExecuteReaderAsync();
        while (await reader.ReadAsync())
        {
            tasks.Add(new InboxTaskDTO
            {
                TaskId = reader.GetGuid(0),
                DocumentId = reader.GetGuid(1),
                DocumentName = reader.GetString(2),
                DocumentType = reader.GetString(3),
                FlowName = reader.GetString(4),
                StageName = reader.GetString(5),
                StageOrder = reader.GetInt32(6),
                TaskType = reader.GetString(7),
                Status = reader.GetString(8),
                Priority = reader.GetInt32(9),
                DueDate = reader.IsDBNull(10) ? null : reader.GetDateTime(10),
                CreatedAt = reader.GetDateTime(11),
                XMLContent = reader.GetString(12),
                SignatureCount = reader.GetInt32(13)
            });
        }

        return tasks;
    }

    public async Task SignDocumentAsync(Guid taskId, Guid userId, string signatureData, string? comments, string? ipAddress)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();

        await using var command = new NpgsqlCommand("SELECT * FROM usp_SignDocument(@p_TaskId, @p_UserId, @p_SignatureData, @p_Comments, @p_IPAddress)", connection);
        
        command.Parameters.AddWithValue("p_TaskId", taskId);
        command.Parameters.AddWithValue("p_UserId", userId);
        command.Parameters.AddWithValue("p_SignatureData", signatureData);
        command.Parameters.AddWithValue("p_Comments", (object?)comments ?? DBNull.Value);
        command.Parameters.AddWithValue("p_IPAddress", (object?)ipAddress ?? DBNull.Value);

        await command.ExecuteNonQueryAsync();
    }

    public async Task<List<OutboxTaskDTO>> GetUserOutboxAsync(Guid userId)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();

        await using var command = new NpgsqlCommand("SELECT * FROM usp_GetUserOutbox(@p_UserId)", connection);
        command.Parameters.AddWithValue("p_UserId", userId);

        var tasks = new List<OutboxTaskDTO>();

        await using var reader = await command.ExecuteReaderAsync();
        while (await reader.ReadAsync())
        {
            tasks.Add(new OutboxTaskDTO
            {
                TaskId = reader.GetGuid(0),
                DocumentId = reader.GetGuid(1),
                DocumentName = reader.GetString(2),
                DocumentType = reader.GetString(3),
                FlowName = reader.GetString(4),
                StageName = reader.GetString(5),
                TaskType = reader.GetString(6),
                Status = reader.GetString(7),
                CompletedAt = reader.GetDateTime(8),
                CompletionComments = reader.IsDBNull(9) ? null : reader.GetString(9)
            });
        }

        return tasks;
    }

    public async Task<DocumentPublishedDTO?> GetPublishedDocumentAsync(Guid documentId)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();

        await using var command = new NpgsqlCommand("SELECT * FROM usp_GetPublishedDocument(@p_DocumentId)", connection);
        command.Parameters.AddWithValue("p_DocumentId", documentId);

        await using var reader = await command.ExecuteReaderAsync();
        if (await reader.ReadAsync())
        {
            return new DocumentPublishedDTO
            {
                DocumentId = reader.GetGuid(0),
                DocumentName = reader.GetString(1),
                DocumentType = reader.GetString(2),
                FlowName = reader.GetString(3),
                Status = reader.GetString(4),
                PublishedAt = reader.IsDBNull(5) ? null : reader.GetDateTime(5),
                PdfPath = reader.IsDBNull(6) ? null : reader.GetString(6),
                SignedXML = reader.IsDBNull(7) ? null : reader.GetString(7),
                XMLContent = reader.GetString(8)
            };
        }

        return null;
    }

    public async Task RejectDocumentAsync(Guid taskId, Guid userId, string comments)
    {
        await using var connection = new NpgsqlConnection(_connectionString);
        await connection.OpenAsync();

        await using var command = new NpgsqlCommand("SELECT * FROM usp_RejectDocument(@p_TaskId, @p_UserId, @p_Comments)", connection);
        
        command.Parameters.AddWithValue("p_TaskId", taskId);
        command.Parameters.AddWithValue("p_UserId", userId);
        command.Parameters.AddWithValue("p_Comments", comments);

        await command.ExecuteNonQueryAsync();
    }
}
