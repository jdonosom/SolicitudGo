using SignatureFlow.Core.Repositories;

namespace SignatureFlow.Console;

class Program
{
    static async Task Main(string[] args)
    {
        Console.WriteLine("=== Sistema de Flujo de Firmas - Consola de Pruebas ===\n");

        // Configurar conexión
        Console.Write("Tipo de base de datos (SqlServer/PostgreSQL): ");
        var dbType = Console.ReadLine() ?? "SqlServer";

        Console.Write("Cadena de conexión: ");
        var connectionString = Console.ReadLine() ?? "";

        if (string.IsNullOrEmpty(connectionString))
        {
            Console.WriteLine("Error: Se requiere una cadena de conexión válida.");
            return;
        }

        IDatabaseRepository repository = dbType.ToLower() switch
        {
            "sqlserver" => new SqlServerRepository(connectionString),
            "postgresql" => new PostgreSQLRepository(connectionString),
            _ => throw new ArgumentException($"Tipo de base de datos '{dbType}' no soportado.")
        };

        bool exit = false;

        while (!exit)
        {
            Console.WriteLine("\n--- Menú Principal ---");
            Console.WriteLine("1. Ver Bandeja de Entrada");
            Console.WriteLine("2. Ver Bandeja de Salida");
            Console.WriteLine("3. Crear Nuevo Documento");
            Console.WriteLine("4. Firmar Documento");
            Console.WriteLine("5. Rechazar Documento");
            Console.WriteLine("6. Ver Documento Publicado");
            Console.WriteLine("7. Salir");
            Console.Write("\nSeleccione una opción: ");

            var option = Console.ReadLine();

            try
            {
                switch (option)
                {
                    case "1":
                        await ShowInbox(repository);
                        break;
                    case "2":
                        await ShowOutbox(repository);
                        break;
                    case "3":
                        await CreateDocument(repository);
                        break;
                    case "4":
                        await SignDocument(repository);
                        break;
                    case "5":
                        await RejectDocument(repository);
                        break;
                    case "6":
                        await GetPublishedDocument(repository);
                        break;
                    case "7":
                        exit = true;
                        Console.WriteLine("Saliendo...");
                        break;
                    default:
                        Console.WriteLine("Opción no válida.");
                        break;
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine($"\nError: {ex.Message}");
            }
        }
    }

    static async Task ShowInbox(IDatabaseRepository repository)
    {
        Console.Write("\nIngrese User ID: ");
        var userId = Guid.Parse(Console.ReadLine() ?? "");

        var tasks = await repository.GetUserInboxAsync(userId);

        if (tasks.Count == 0)
        {
            Console.WriteLine("No hay tareas pendientes.");
            return;
        }

        Console.WriteLine($"\n{'TaskId',-38} {'Documento',-30} {'Etapa',-20} {'Prioridad',-10}");
        Console.WriteLine(new string('-', 108));

        foreach (var task in tasks)
        {
            Console.WriteLine($"{task.TaskId,-38} {task.DocumentName,-30} {task.StageName,-20} {task.Priority,-10}");
        }
    }

    static async Task ShowOutbox(IDatabaseRepository repository)
    {
        Console.Write("\nIngrese User ID: ");
        var userId = Guid.Parse(Console.ReadLine() ?? "");

        var tasks = await repository.GetUserOutboxAsync(userId);

        if (tasks.Count == 0)
        {
            Console.WriteLine("No hay tareas completadas.");
            return;
        }

        Console.WriteLine($"\n{'TaskId',-38} {'Documento',-30} {'Estado',-15} {'Fecha',-25}");
        Console.WriteLine(new string('-', 118));

        foreach (var task in tasks)
        {
            Console.WriteLine($"{task.TaskId,-38} {task.DocumentName,-30} {task.Status,-15} {task.CompletedAt,-25}");
        }
    }

    static async Task CreateDocument(IDatabaseRepository repository)
    {
        Console.Write("\nFlow ID: ");
        var flowId = Guid.Parse(Console.ReadLine() ?? "");

        Console.Write("Nombre del Documento: ");
        var documentName = Console.ReadLine() ?? "";

        Console.Write("Tipo de Documento: ");
        var documentType = Console.ReadLine() ?? "";

        Console.Write("Contenido XML: ");
        var xmlContent = Console.ReadLine() ?? "";

        Console.Write("Created By (User ID): ");
        var createdBy = Guid.Parse(Console.ReadLine() ?? "");

        var documentId = await repository.CreateDocumentAsync(flowId, documentName, documentType, xmlContent, createdBy);

        Console.WriteLine($"\nDocumento creado exitosamente. ID: {documentId}");
    }

    static async Task SignDocument(IDatabaseRepository repository)
    {
        Console.Write("\nTask ID: ");
        var taskId = Guid.Parse(Console.ReadLine() ?? "");

        Console.Write("User ID: ");
        var userId = Guid.Parse(Console.ReadLine() ?? "");

        Console.Write("Datos de Firma: ");
        var signatureData = Console.ReadLine() ?? "";

        Console.Write("Comentarios (opcional): ");
        var comments = Console.ReadLine();

        Console.Write("IP Address (opcional): ");
        var ipAddress = Console.ReadLine();

        await repository.SignDocumentAsync(taskId, userId, signatureData, comments, ipAddress);

        Console.WriteLine("\nDocumento firmado exitosamente.");
    }

    static async Task RejectDocument(IDatabaseRepository repository)
    {
        Console.Write("\nTask ID: ");
        var taskId = Guid.Parse(Console.ReadLine() ?? "");

        Console.Write("User ID: ");
        var userId = Guid.Parse(Console.ReadLine() ?? "");

        Console.Write("Comentarios: ");
        var comments = Console.ReadLine() ?? "";

        await repository.RejectDocumentAsync(taskId, userId, comments);

        Console.WriteLine("\nDocumento rechazado exitosamente.");
    }

    static async Task GetPublishedDocument(IDatabaseRepository repository)
    {
        Console.Write("\nDocument ID: ");
        var documentId = Guid.Parse(Console.ReadLine() ?? "");

        var document = await repository.GetPublishedDocumentAsync(documentId);

        if (document == null)
        {
            Console.WriteLine("Documento no encontrado o no está publicado.");
            return;
        }

        Console.WriteLine($"\n--- Documento Publicado ---");
        Console.WriteLine($"ID: {document.DocumentId}");
        Console.WriteLine($"Nombre: {document.DocumentName}");
        Console.WriteLine($"Tipo: {document.DocumentType}");
        Console.WriteLine($"Flujo: {document.FlowName}");
        Console.WriteLine($"Estado: {document.Status}");
        Console.WriteLine($"Publicado: {document.PublishedAt}");
        Console.WriteLine($"PDF Path: {document.PdfPath}");
        Console.WriteLine($"XML Firmado: {document.SignedXML?.Substring(0, Math.Min(100, document.SignedXML.Length))}...");
    }
}
