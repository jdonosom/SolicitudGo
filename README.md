# Sistema de Flujo de Firmas de Documentos

## Descripción
Sistema completo para gestionar el flujo de firmas de documentos con soporte para múltiples etapas, derivaciones, y publicación final con invariabilidad.

## Estructura del Proyecto

```
/workspace
├── Database/
│   ├── SqlServer/
│   │   ├── 01_CreateTables.sql       # Tablas para SQL Server
│   │   └── 02_StoredProcedures.sql   # Procedimientos almacenados
│   └── PostgreSQL/
│       ├── 01_CreateTables.sql       # Tablas para PostgreSQL
│       └── 02_Functions.sql          # Funciones almacenadas
├── Backend/
│   ├── SignatureFlow.Core/           # Biblioteca de clases compartidas
│   │   ├── SignatureFlow.Core.csproj
│   │   ├── Entities.cs               # Entidades del dominio
│   │   └── Repositories.cs           # Repositorios para SQL Server y PostgreSQL
│   ├── SignatureFlow.API/            # API REST
│   │   ├── SignatureFlow.API.csproj
│   │   └── Program.cs                # Endpoints de la API
│   └── SignatureFlow.Console/        # Aplicación de consola para pruebas
│       ├── SignatureFlow.Console.csproj
│       └── Program.cs
└── Frontend/
    └── web_app/                      # Aplicación web en Python/Flask
        ├── app.py                    # Aplicación principal
        └── templates/                # Plantillas HTML
            ├── index.html
            ├── inbox.html
            ├── outbox.html
            ├── sign.html
            ├── create_document.html
            ├── document.html
            └── published.html
```

## Características Principales

### 1. Estructura de Datos
- **Usuarios**: Gestión de usuarios del sistema
- **Flujos de Firma**: Definición de flujos preestablecidos
- **Etapas**: Múltiples etapas con orden y requisitos de firmas
- **Documentos**: Seguimiento del estado actual
- **Versiones XML**: Historial completo del XML en cada etapa
- **Firmas**: Registro auditado de cada firma digital
- **Bandejas**: Entrada (pendientes) y Salida (completadas)

### 2. Flujo de Trabajo
1. Creación del documento con XML inicial
2. Asignación automática a la primera etapa
3. Notificación a usuarios asignados (bandeja de entrada)
4. Firma del documento por usuarios autorizados
5. Avance automático a siguiente etapa cuando se completan firmas requeridas
6. Publicación final con estado de invariabilidad
7. Generación de PDF y almacenamiento de ruta

### 3. Estados del Documento
- **Pending**: Esperando inicio del flujo
- **InProgress**: En proceso de firmas
- **Signed**: Todas las firmas completadas
- **Published**: Publicado e inmutable
- **Rejected**: Rechazado durante el flujo

### 4. Bases de Datos Soportadas
- **SQL Server**: Procedimientos almacenados T-SQL
- **PostgreSQL**: Funciones PL/pgSQL

## Instalación y Configuración

### Base de Datos (SQL Server)
```sql
-- Ejecutar en orden:
sqlcmd -S servidor -d base_datos -i Database/SqlServer/01_CreateTables.sql
sqlcmd -S servidor -d base_datos -i Database/SqlServer/02_StoredProcedures.sql
```

### Base de Datos (PostgreSQL)
```bash
psql -h host -U usuario -d base_datos -f Database/PostgreSQL/01_CreateTables.sql
psql -h host -U usuario -d base_datos -f Database/PostgreSQL/02_Functions.sql
```

### Backend (.NET 8)
```bash
# Compilar
dotnet build Backend/SignatureFlow.sln

# Ejecutar API
cd Backend/SignatureFlow.API
dotnet run

# Ejecutar Consola de Pruebas
cd Backend/SignatureFlow.Console
dotnet run
```

### Frontend (Python/Flask)
```bash
# Instalar dependencias
pip install flask requests

# Ejecutar aplicación web
python Frontend/web_app/app.py
```

## API Endpoints

| Método | Endpoint | Descripción |
|--------|----------|-------------|
| GET | `/api/inbox/{userId}` | Obtener bandeja de entrada |
| GET | `/api/outbox/{userId}` | Obtener bandeja de salida |
| POST | `/api/documents` | Crear nuevo documento |
| POST | `/api/signatures/sign` | Firmar documento |
| POST | `/api/signatures/reject` | Rechazar documento |
| GET | `/api/documents/{id}/published` | Obtener documento publicado |

## Consideraciones de Seguridad

1. **Hash de XML**: Se calcula SHA-256 del contenido XML en cada versión
2. **Hash de Firmas**: Cada firma incluye su propio hash para verificación
3. **IP Address**: Registro de dirección IP en cada firma
4. **Invariabilidad**: Documentos publicados no pueden ser modificados
5. **Audit Trail**: Historial completo de todas las operaciones

## Notas Importantes

- Los documentos publicados contienen el XML firmado y la ruta al PDF generado
- El sistema soporta múltiples firmantes por etapa (RequiredSignatures)
- Las bandejas se actualizan automáticamente al completar acciones
- La interfaz web requiere que la API esté ejecutándose