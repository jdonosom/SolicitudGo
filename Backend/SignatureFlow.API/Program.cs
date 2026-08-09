using SignatureFlow.Core.Repositories;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// Configurar repositorio segun base de datos
var dbType = builder.Configuration["DatabaseType"] ?? "SqlServer";
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection") 
    ?? throw new InvalidOperationException("Connection string 'DefaultConnection' not found.");

if (dbType.Equals("SqlServer", StringComparison.OrdinalIgnoreCase))
{
    builder.Services.AddSingleton<IDatabaseRepository>(new SqlServerRepository(connectionString));
}
else if (dbType.Equals("PostgreSQL", StringComparison.OrdinalIgnoreCase))
{
    builder.Services.AddSingleton<IDatabaseRepository>(new PostgreSQLRepository(connectionString));
}
else
{
    throw new InvalidOperationException($"Database type '{dbType}' is not supported.");
}

builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowAll", policy =>
    {
        policy.AllowAnyOrigin()
              .AllowAnyMethod()
              .AllowAnyHeader();
    });
});

var app = builder.Build();

// Configure the HTTP request pipeline.
if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseHttpsRedirection();
app.UseCors("AllowAll");

// API Endpoints

// GET: /api/inbox/{userId}
app.MapGet("/api/inbox/{userId:guid}", async (Guid userId, IDatabaseRepository repository) =>
{
    var tasks = await repository.GetUserInboxAsync(userId);
    return Results.Ok(tasks);
})
.WithName("GetUserInbox")
.WithOpenApi();

// GET: /api/outbox/{userId}
app.MapGet("/api/outbox/{userId:guid}", async (Guid userId, IDatabaseRepository repository) =>
{
    var tasks = await repository.GetUserOutboxAsync(userId);
    return Results.Ok(tasks);
})
.WithName("GetUserOutbox")
.WithOpenApi();

// POST: /api/documents
app.MapPost("/api/documents", async (CreateDocumentRequest request, IDatabaseRepository repository) =>
{
    var documentId = await repository.CreateDocumentAsync(
        request.FlowId,
        request.DocumentName,
        request.DocumentType,
        request.XMLContent,
        request.CreatedBy
    );
    
    return Results.Created($"/api/documents/{documentId}", new { DocumentId = documentId });
})
.WithName("CreateDocument")
.WithOpenApi();

// POST: /api/signatures/sign
app.MapPost("/api/signatures/sign", async (SignDocumentRequest request, IDatabaseRepository repository) =>
{
    await repository.SignDocumentAsync(
        request.TaskId,
        request.UserId,
        request.SignatureData,
        request.Comments,
        request.IPAddress
    );
    
    return Results.NoContent();
})
.WithName("SignDocument")
.WithOpenApi();

// POST: /api/signatures/reject
app.MapPost("/api/signatures/reject", async (RejectDocumentRequest request, IDatabaseRepository repository) =>
{
    await repository.RejectDocumentAsync(
        request.TaskId,
        request.UserId,
        request.Comments
    );
    
    return Results.NoContent();
})
.WithName("RejectDocument")
.WithOpenApi();

// GET: /api/documents/{documentId}/published
app.MapGet("/api/documents/{documentId:guid}/published", async (Guid documentId, IDatabaseRepository repository) =>
{
    var document = await repository.GetPublishedDocumentAsync(documentId);
    
    if (document == null)
        return Results.NotFound();
    
    return Results.Ok(document);
})
.WithName("GetPublishedDocument")
.WithOpenApi();

app.Run();

public record CreateDocumentRequest(
    Guid FlowId,
    string DocumentName,
    string DocumentType,
    string XMLContent,
    Guid CreatedBy
);

public record SignDocumentRequest(
    Guid TaskId,
    Guid UserId,
    string SignatureData,
    string? Comments,
    string? IPAddress
);

public record RejectDocumentRequest(
    Guid TaskId,
    Guid UserId,
    string Comments
);
