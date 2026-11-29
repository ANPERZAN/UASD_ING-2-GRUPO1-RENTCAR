/* ============================================================================
   AutoGo - Script COMPLETO para Azure (esquema + migraciones + datos)
   Generado: 2026-11-29 00:22:33
   Incluye, en orden: esquema base, seguridad/auditoria, pago Wallet GO,
   editar/desactivar categorias, inspeccion de devolucion, y TODOS los datos
   (sin el vehiculo de prueba QA00001). El bloque de datos BORRA Y REEMPLAZA
   el contenido actual de las 12 tablas antes de insertar.
   ============================================================================ */

/* ============================================================================
   >>> Sistema-ADV_Version_Azure.sql
   ============================================================================ */
/* ============================================================================

  Este script es solo para azure, no ejecutarlo otra vez puesto que ya la tengo creada.
   ============================================================================ */
SET NOEXEC OFF;
GO
IF COL_LENGTH(N'dbo.usuarios', N'id_usuario') IS NOT NULL
BEGIN
    RAISERROR(N'ABORTADO: esta base contiene el esquema viejo (usuarios.id_usuario). No se ejecuto nada.', 16, 1);
    SET NOEXEC ON;
END
GO
IF OBJECT_ID(N'dbo.Usuarios', N'U') IS NOT NULL OR OBJECT_ID(N'dbo.Vehiculos', N'U') IS NOT NULL
BEGIN
    DECLARE @n INT = 0;
    IF OBJECT_ID(N'dbo.Usuarios', N'U') IS NOT NULL EXEC sp_executesql N'SELECT @n = @n + COUNT(*) FROM dbo.Usuarios', N'@n INT OUTPUT', @n OUTPUT;
    IF OBJECT_ID(N'dbo.Vehiculos', N'U') IS NOT NULL EXEC sp_executesql N'SELECT @n = @n + COUNT(*) FROM dbo.Vehiculos', N'@n INT OUTPUT', @n OUTPUT;
    IF @n > 0
    BEGIN
        RAISERROR(N'ABORTADO: la base AutoGo ya tiene datos. Para reconstruirla ejecute DROP DATABASE AutoGo; y vuelva a correr este script.', 16, 1);
        SET NOEXEC ON;
    END
END
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
/* ============================================================================
   AutoGo - Sistema de Renta de VehÃ­culos
   Script 01: Tablas (SQL Server 2019+ / Azure SQL Database)
   Se ejecuta DENTRO de la base destino (sqlcmd -d <base>); no crea ni cambia de base.

   Responsabilidad de la BD:
     - Persistir datos e integridad (PK, FK, UNIQUE, CHECK).
     - Operaciones atÃ³micas vÃ­a stored procedures (script 02).
   La BD NO calcula montos, NO decide estados de negocio y NO usa triggers:
   todas las reglas viven en la API (AutoGo.Domain / AutoGo.Application).
   ============================================================================ */


/* ---------------------------------------------------------------------------
   Limpieza (orden inverso a las dependencias)
   --------------------------------------------------------------------------- */
DROP TABLE IF EXISTS dbo.Facturas;
DROP TABLE IF EXISTS dbo.Alquileres;
DROP TABLE IF EXISTS dbo.TokensRecuperacion;
DROP TABLE IF EXISTS dbo.Vehiculos;
DROP TABLE IF EXISTS dbo.Categorias;
DROP TABLE IF EXISTS dbo.Clientes;
DROP TABLE IF EXISTS dbo.Usuarios;
GO

/* ---------------------------------------------------------------------------
   Usuarios: SOLO cuentas de acceso (administradores y clientes del portal).
   ContraseÃ±as almacenadas como hash BCrypt, nunca en texto plano.
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.Usuarios
(
    Id                  INT            IDENTITY(1,1) NOT NULL,
    Nombre              NVARCHAR(100)  NOT NULL,
    Correo              NVARCHAR(150)  NOT NULL,
    PasswordHash        NVARCHAR(255)  NULL,          -- NULL = cuenta sin contraseÃ±a (debe recuperarla)
    Rol                 NVARCHAR(20)   NOT NULL CONSTRAINT DF_Usuarios_Rol DEFAULT (N'Cliente'),
    DebeCambiarPassword BIT            NOT NULL CONSTRAINT DF_Usuarios_DebeCambiar DEFAULT (0),
    Activo              BIT            NOT NULL CONSTRAINT DF_Usuarios_Activo DEFAULT (1),
    FechaCreacion       DATETIME2(0)   NOT NULL CONSTRAINT DF_Usuarios_FechaCreacion DEFAULT (SYSUTCDATETIME()),
    UltimoAccesoUtc     DATETIME2(0)   NULL,
    CONSTRAINT PK_Usuarios PRIMARY KEY (Id),
    CONSTRAINT UQ_Usuarios_Correo UNIQUE (Correo),
    CONSTRAINT CK_Usuarios_Rol CHECK (Rol IN (N'Administrador', N'Operador', N'Cliente'))
);
GO

/* ---------------------------------------------------------------------------
   Clientes: personas que alquilan. Pueden existir sin cuenta de portal
   (registrados en mostrador) -> UsuarioId NULL.
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.Clientes
(
    Id               INT           IDENTITY(1,1) NOT NULL,
    UsuarioId        INT           NULL,
    Nombre           NVARCHAR(100) NOT NULL,
    Cedula           NVARCHAR(20)  NOT NULL,
    Correo           NVARCHAR(150) NULL,
    Telefono         NVARCHAR(20)  NULL,
    LicenciaConducir NVARCHAR(30)  NULL,
    Activo           BIT           NOT NULL CONSTRAINT DF_Clientes_Activo DEFAULT (1),
    FechaCreacion    DATETIME2(0)  NOT NULL CONSTRAINT DF_Clientes_FechaCreacion DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT PK_Clientes PRIMARY KEY (Id),
    CONSTRAINT UQ_Clientes_Cedula UNIQUE (Cedula),
    CONSTRAINT FK_Clientes_Usuarios FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuarios (Id)
);
GO
-- Un usuario sÃ³lo puede estar vinculado a un cliente
CREATE UNIQUE INDEX UX_Clientes_UsuarioId ON dbo.Clientes (UsuarioId) WHERE UsuarioId IS NOT NULL;
GO

/* ---------------------------------------------------------------------------
   CategorÃ­as de vehÃ­culo (antes texto libre: 'Economico', 'SedÃ¡n', 'SUV'...)
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.Categorias
(
    Id     INT          IDENTITY(1,1) NOT NULL,
    Nombre NVARCHAR(50) NOT NULL,
    Activo BIT          NOT NULL CONSTRAINT DF_Categorias_Activo DEFAULT (1),
    CONSTRAINT PK_Categorias PRIMARY KEY (Id),
    CONSTRAINT UQ_Categorias_Nombre UNIQUE (Nombre)
);
GO

/* ---------------------------------------------------------------------------
   ParÃ¡metros generales editables desde ConfiguraciÃ³n. Fila Ãºnica (Id = 1).
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.ParametrosGenerales
(
    Id                              INT           NOT NULL,
    ComisionWalletGo                DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Parametros_ComisionWalletGo DEFAULT (70.00),
    NombreComercial                 NVARCHAR(200) NOT NULL CONSTRAINT DF_Parametros_NombreComercial DEFAULT (N'AutoGo Rent a Car'),
    Rnc                              NVARCHAR(20)  NULL,
    Telefono                        NVARCHAR(30)  NULL,
    Correo                           NVARCHAR(150) NULL,
    Direccion                       NVARCHAR(300) NULL,
    DiasMantenimientoPostDevolucion INT           NOT NULL CONSTRAINT DF_Parametros_DiasMtto DEFAULT (1),
    PermitirRetirosWallet           BIT           NOT NULL CONSTRAINT DF_Parametros_PermitirRetiros DEFAULT (1),
    DiasAvisoVencimiento            INT           NOT NULL CONSTRAINT DF_Parametros_DiasAviso DEFAULT (2),
    ImpuestoPct                     DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Parametros_Impuesto DEFAULT (0.00),
    RetencionPct                    DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Parametros_Retencion DEFAULT (0.00),
    RecargoMoraPct                  DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Parametros_RecargoMora DEFAULT (30.00),
    RetiroWalletClientePct          DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Parametros_RetiroCliente DEFAULT (30.00),
    CONSTRAINT PK_ParametrosGenerales PRIMARY KEY (Id),
    CONSTRAINT CK_ParametrosGenerales_FilaUnica CHECK (Id = 1),
    CONSTRAINT CK_ParametrosGenerales_Comision CHECK (ComisionWalletGo BETWEEN 0 AND 100),
    CONSTRAINT CK_ParametrosGenerales_Impuesto CHECK (ImpuestoPct BETWEEN 0 AND 100),
    CONSTRAINT CK_ParametrosGenerales_Retencion CHECK (RetencionPct BETWEEN 0 AND 100),
    CONSTRAINT CK_ParametrosGenerales_RecargoMora CHECK (RecargoMoraPct BETWEEN 0 AND 100),
    CONSTRAINT CK_ParametrosGenerales_RetiroCliente CHECK (RetiroWalletClientePct BETWEEN 0 AND 100)
);
GO
INSERT INTO dbo.ParametrosGenerales (Id, ComisionWalletGo) VALUES (1, 70.00);
GO

/* ---------------------------------------------------------------------------
   Historial de cambios de Configuración institucional (auditoría).
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.ConfiguracionHistorial
(
    Id            INT            IDENTITY(1,1) NOT NULL,
    Fecha         DATETIME2(0)   NOT NULL CONSTRAINT DF_ConfigHist_Fecha DEFAULT (SYSUTCDATETIME()),
    UsuarioId     INT            NOT NULL,
    Usuario       NVARCHAR(200)  NOT NULL,
    Cambios       NVARCHAR(500)  NOT NULL,
    AnteriorJson  NVARCHAR(MAX)  NOT NULL,
    NuevoJson     NVARCHAR(MAX)  NOT NULL,
    CONSTRAINT PK_ConfiguracionHistorial PRIMARY KEY (Id)
);
GO

/* ---------------------------------------------------------------------------
   VehÃ­culos.
   EstadoOperativo guarda sÃ³lo lo que NO se puede derivar:
     Disponible | Mantenimiento | FueraDeServicio
   "Alquilado" NO se guarda: se deriva de los alquileres activos (evita que el
   estado quede desincronizado como pasaba en el sistema anterior).
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.Vehiculos
(
    Id                 INT           IDENTITY(1,1) NOT NULL,
    Placa              NVARCHAR(10)  NOT NULL,
    CategoriaId        INT           NOT NULL,
    Marca              NVARCHAR(50)  NOT NULL,
    Modelo             NVARCHAR(50)  NOT NULL,
    Anio               SMALLINT      NOT NULL,
    PrecioDia          DECIMAL(10,2) NOT NULL,
    EstadoOperativo    NVARCHAR(20)  NOT NULL CONSTRAINT DF_Vehiculos_Estado DEFAULT (N'Disponible'),
    MantenimientoHasta DATE          NULL,
    FotoUrl            NVARCHAR(300) NULL,
    Activo             BIT           NOT NULL CONSTRAINT DF_Vehiculos_Activo DEFAULT (1),
    FechaCreacion      DATETIME2(0)  NOT NULL CONSTRAINT DF_Vehiculos_FechaCreacion DEFAULT (SYSUTCDATETIME()),
    Color              NVARCHAR(30)  NULL,
    Transmision        NVARCHAR(20)  NULL,
    Capacidad          INT           NULL,
    Observaciones      NVARCHAR(500) NULL,
    CONSTRAINT PK_Vehiculos PRIMARY KEY (Id),
    CONSTRAINT UQ_Vehiculos_Placa UNIQUE (Placa),
    CONSTRAINT FK_Vehiculos_Categorias FOREIGN KEY (CategoriaId) REFERENCES dbo.Categorias (Id),
    CONSTRAINT CK_Vehiculos_Estado CHECK (EstadoOperativo IN (N'Disponible', N'Mantenimiento', N'FueraDeServicio')),
    CONSTRAINT CK_Vehiculos_Precio CHECK (PrecioDia > 0),
    CONSTRAINT CK_Vehiculos_Anio CHECK (Anio BETWEEN 1950 AND 2100)
);
GO

/* ---------------------------------------------------------------------------
   Alquileres. Guarda una "foto" del precio al momento de alquilar (PrecioDia)
   para que un cambio de tarifa futuro no altere alquileres histÃ³ricos.
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.Alquileres
(
    Id                     INT           IDENTITY(1,1) NOT NULL,
    ClienteId              INT           NOT NULL,
    VehiculoId             INT           NOT NULL,
    RegistradoPorUsuarioId INT           NULL,         -- NULL cuando lo crea el cliente desde el portal
    Canal                  NVARCHAR(20)  NOT NULL,
    FechaInicio            DATE          NOT NULL,
    FechaFinPactada        DATE          NOT NULL,
    FechaDevolucion        DATE          NULL,
    PrecioDia              DECIMAL(10,2) NOT NULL,
    Dias                   INT           NOT NULL,
    MontoBase              DECIMAL(12,2) NOT NULL,
    DiasMora               INT           NOT NULL CONSTRAINT DF_Alquileres_DiasMora  DEFAULT (0),
    MontoMora              DECIMAL(12,2) NOT NULL CONSTRAINT DF_Alquileres_MontoMora DEFAULT (0),
    MontoTotal             AS (MontoBase + MontoMora) PERSISTED,
    Estado                 NVARCHAR(20)  NOT NULL CONSTRAINT DF_Alquileres_Estado DEFAULT (N'Activo'),
    DanosEncontrados       BIT           NOT NULL CONSTRAINT DF_Alquileres_DanosEncontrados DEFAULT (0),
    Observaciones          NVARCHAR(500) NULL,
    FechaCreacion          DATETIME2(0)  NOT NULL CONSTRAINT DF_Alquileres_FechaCreacion DEFAULT (SYSUTCDATETIME()),
    FechaActualizacion     DATETIME2(0)  NULL,
    CONSTRAINT PK_Alquileres PRIMARY KEY (Id),
    CONSTRAINT FK_Alquileres_Clientes  FOREIGN KEY (ClienteId)              REFERENCES dbo.Clientes  (Id),
    CONSTRAINT FK_Alquileres_Vehiculos FOREIGN KEY (VehiculoId)             REFERENCES dbo.Vehiculos (Id),
    CONSTRAINT FK_Alquileres_Usuarios  FOREIGN KEY (RegistradoPorUsuarioId) REFERENCES dbo.Usuarios  (Id),
    CONSTRAINT CK_Alquileres_Canal  CHECK (Canal IN (N'Mostrador', N'Portal')),
    CONSTRAINT CK_Alquileres_Estado CHECK (Estado IN (N'Activo', N'Completado', N'Cancelado')),
    CONSTRAINT CK_Alquileres_Fechas CHECK (FechaFinPactada >= FechaInicio),
    CONSTRAINT CK_Alquileres_Montos CHECK (MontoBase >= 0 AND MontoMora >= 0 AND Dias > 0 AND DiasMora >= 0),
    CONSTRAINT CK_Alquileres_Devolucion CHECK
        ((Estado = N'Completado' AND FechaDevolucion IS NOT NULL) OR (Estado <> N'Completado' AND FechaDevolucion IS NULL))
);
GO
CREATE INDEX IX_Alquileres_Vehiculo_Fechas ON dbo.Alquileres (VehiculoId, Estado, FechaInicio, FechaFinPactada);
CREATE INDEX IX_Alquileres_Cliente         ON dbo.Alquileres (ClienteId, Estado);
GO

/* ---------------------------------------------------------------------------
   Facturas: documentos INMUTABLES. Nunca se actualizan.
     Alquiler -> cobro inicial
     Mora     -> cargo por devoluciÃ³n tardÃ­a
     Ajuste   -> diferencia por modificaciÃ³n / nota de crÃ©dito (monto negativo)
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.Facturas
(
    Id            INT           IDENTITY(1,1) NOT NULL,   -- No. de factura
    AlquilerId    INT           NOT NULL,
    Tipo          NVARCHAR(20)  NOT NULL,
    Concepto      NVARCHAR(200) NOT NULL,
    Monto         DECIMAL(12,2) NOT NULL,
    MetodoPago    NVARCHAR(20)  NULL,
    FechaEmision  DATETIME2(0)  NOT NULL CONSTRAINT DF_Facturas_FechaEmision DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT PK_Facturas PRIMARY KEY (Id),
    CONSTRAINT FK_Facturas_Alquileres FOREIGN KEY (AlquilerId) REFERENCES dbo.Alquileres (Id),
    CONSTRAINT CK_Facturas_Tipo CHECK (Tipo IN (N'Alquiler', N'Mora', N'Ajuste')),
    CONSTRAINT CK_Facturas_Metodo CHECK (MetodoPago IS NULL OR MetodoPago IN (N'Efectivo', N'Tarjeta', N'Transferencia', N'Wallet')),
    CONSTRAINT CK_Facturas_Monto CHECK (Monto <> 0 AND (Tipo = N'Ajuste' OR Monto > 0))
);
GO
CREATE INDEX IX_Facturas_Alquiler ON dbo.Facturas (AlquilerId);
GO

/* ---------------------------------------------------------------------------
   Tokens de recuperaciÃ³n de contraseÃ±a (se guarda el SHA-256, no el token).
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.TokensRecuperacion
(
    Id            INT          IDENTITY(1,1) NOT NULL,
    UsuarioId     INT          NOT NULL,
    TokenHash     CHAR(64)     NOT NULL,
    ExpiraEn      DATETIME2(0) NOT NULL,
    UsadoEn       DATETIME2(0) NULL,
    FechaCreacion DATETIME2(0) NOT NULL CONSTRAINT DF_Tokens_FechaCreacion DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT PK_TokensRecuperacion PRIMARY KEY (Id),
    CONSTRAINT UQ_TokensRecuperacion_Hash UNIQUE (TokenHash),
    CONSTRAINT FK_TokensRecuperacion_Usuarios FOREIGN KEY (UsuarioId) REFERENCES dbo.Usuarios (Id)
);
GO

/* ---------------------------------------------------------------------------
   Wallet GO: ledger de créditos (reembolsos/cancelaciones) y retiros del
   cliente. El saldo es la suma de los montos con signo (no se persiste).
   --------------------------------------------------------------------------- */
CREATE TABLE dbo.WalletMovimientos
(
    Id            INT            IDENTITY(1,1) NOT NULL,
    ClienteId     INT            NOT NULL,
    Tipo          NVARCHAR(20)   NOT NULL,
    Monto         DECIMAL(12,2)  NOT NULL,
    Concepto      NVARCHAR(200)  NOT NULL,
    Fecha         DATETIME2(0)   NOT NULL CONSTRAINT DF_WalletMovimientos_Fecha DEFAULT (SYSUTCDATETIME()),
    AlquilerId    INT            NULL,
    CONSTRAINT PK_WalletMovimientos PRIMARY KEY (Id),
    CONSTRAINT FK_WalletMovimientos_Clientes FOREIGN KEY (ClienteId) REFERENCES dbo.Clientes (Id),
    CONSTRAINT FK_WalletMovimientos_Alquileres FOREIGN KEY (AlquilerId) REFERENCES dbo.Alquileres (Id),
    CONSTRAINT CK_WalletMovimientos_Tipo CHECK (Tipo IN (N'CREDITO', N'RETIRO', N'DEBITO')),
    CONSTRAINT CK_WalletMovimientos_Monto CHECK (Monto > 0)
);
GO
CREATE INDEX IX_WalletMovimientos_Cliente ON dbo.WalletMovimientos (ClienteId);
GO

PRINT N'Esquema AutoGo creado.';
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
/* ============================================================================
   AutoGo - Script 02: Funciones y Stored Procedures

   Convenciones:
     - Prefijo usp_<Entidad>_<Accion>.
     - Las fechas "de negocio" (@Hoy) las envÃ­a la API: la BD no decide quÃ© dÃ­a es.
     - Los montos llegan YA calculados desde la API. La BD sÃ³lo persiste.
     - Errores controlados con THROW (la API los traduce a errores GraphQL):
         51000  NO_ENCONTRADO
         51001  CONFLICTO_FECHAS   (vehÃ­culo ya comprometido en esas fechas)
         51002  ESTADO_INVALIDO    (el registro cambiÃ³ de estado; concurrencia)
         51003  TOKEN_INVALIDO
   ============================================================================ */

/* ============================================================================
   FunciÃ³n: alquileres activos que chocan con un rango de fechas.
   Invariante de datos: un vehÃ­culo no puede estar comprometido dos veces.
   Un alquiler activo vencido (no devuelto) sigue ocupando el vehÃ­culo hasta @Hoy.
   ============================================================================ */
CREATE OR ALTER FUNCTION dbo.ufn_AlquileresEnConflicto
(
    @VehiculoId       INT,
    @FechaInicio      DATE,
    @FechaFin         DATE,
    @Hoy              DATE,
    @ExcluirAlquilerId INT
)
RETURNS TABLE
AS
RETURN
    SELECT a.Id
    FROM dbo.Alquileres a
    WHERE a.VehiculoId = @VehiculoId
      AND a.Estado = N'Activo'
      AND (@ExcluirAlquilerId IS NULL OR a.Id <> @ExcluirAlquilerId)
      AND a.FechaInicio <= @FechaFin
      AND (CASE WHEN a.FechaFinPactada < @Hoy THEN @Hoy ELSE a.FechaFinPactada END) >= @FechaInicio;
GO

/* ============================================================================
   USUARIOS / AUTENTICACIÃ“N
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Usuario_ObtenerPorCorreo
    @Correo NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.Id, u.Nombre, u.Correo, u.PasswordHash, u.Rol, u.DebeCambiarPassword, u.Activo,
           u.UltimoAccesoUtc, u.FechaCreacion, c.Id AS ClienteId
    FROM dbo.Usuarios u
    LEFT JOIN dbo.Clientes c ON c.UsuarioId = u.Id
    WHERE u.Correo = @Correo;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_ObtenerPorId
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.Id, u.Nombre, u.Correo, u.PasswordHash, u.Rol, u.DebeCambiarPassword, u.Activo,
           u.UltimoAccesoUtc, u.FechaCreacion, c.Id AS ClienteId
    FROM dbo.Usuarios u
    LEFT JOIN dbo.Clientes c ON c.UsuarioId = u.Id
    WHERE u.Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_RegistrarAcceso
    @Id       INT,
    @AhoraUtc DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Usuarios SET UltimoAccesoUtc = @AhoraUtc WHERE Id = @Id;
END
GO

/* Personal interno (Administrador/Operador) para la pantalla Administradores. */
CREATE OR ALTER PROCEDURE dbo.usp_Usuario_ListarAdministradores
AS
BEGIN
    SET NOCOUNT ON;
    SELECT u.Id, u.Nombre, u.Correo, u.PasswordHash, u.Rol, u.DebeCambiarPassword, u.Activo,
           u.UltimoAccesoUtc, u.FechaCreacion, CAST(NULL AS INT) AS ClienteId
    FROM dbo.Usuarios u
    WHERE u.Rol IN (N'Administrador', N'Operador')
    ORDER BY u.Nombre;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_ActualizarAdministrador
    @Id INT, @Nombre NVARCHAR(100), @Rol NVARCHAR(20), @Activo BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Usuarios
       SET Nombre = @Nombre, Rol = @Rol, Activo = @Activo
     WHERE Id = @Id AND Rol IN (N'Administrador', N'Operador');
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_EliminarAdministrador
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Usuarios SET Activo = 0
     WHERE Id = @Id AND Rol IN (N'Administrador', N'Operador');
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_CrearAdministrador
    @Nombre       NVARCHAR(100),
    @Correo       NVARCHAR(150),
    @PasswordHash NVARCHAR(255),
    @Rol          NVARCHAR(20) = N'Operador'
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Usuarios (Nombre, Correo, PasswordHash, Rol, DebeCambiarPassword)
    VALUES (@Nombre, @Correo, @PasswordHash, @Rol, 1);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS Id;
END
GO

/* Crea la cuenta de portal de un cliente. Si @ClienteIdExistente viene informado
   (el cliente ya fue registrado en mostrador) se vincula en lugar de duplicarlo.
   La decisiÃ³n de vincular o crear la toma la API. */
CREATE OR ALTER PROCEDURE dbo.usp_Usuario_RegistrarCliente
    @ClienteIdExistente INT = NULL,
    @Nombre             NVARCHAR(100),
    @Correo             NVARCHAR(150),
    @PasswordHash       NVARCHAR(255),
    @Cedula             NVARCHAR(20),
    @Telefono           NVARCHAR(20) = NULL,
    @LicenciaConducir   NVARCHAR(30) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @UsuarioId INT, @ClienteId INT;

    BEGIN TRANSACTION;

        INSERT INTO dbo.Usuarios (Nombre, Correo, PasswordHash, Rol)
        VALUES (@Nombre, @Correo, @PasswordHash, N'Cliente');
        SET @UsuarioId = CAST(SCOPE_IDENTITY() AS INT);

        IF @ClienteIdExistente IS NULL
        BEGIN
            INSERT INTO dbo.Clientes (UsuarioId, Nombre, Cedula, Correo, Telefono, LicenciaConducir)
            VALUES (@UsuarioId, @Nombre, @Cedula, @Correo, @Telefono, @LicenciaConducir);
            SET @ClienteId = CAST(SCOPE_IDENTITY() AS INT);
        END
        ELSE
        BEGIN
            UPDATE dbo.Clientes
               SET UsuarioId        = @UsuarioId,
                   Correo           = @Correo,
                   Telefono         = COALESCE(@Telefono, Telefono),
                   LicenciaConducir = COALESCE(@LicenciaConducir, LicenciaConducir)
             WHERE Id = @ClienteIdExistente
               AND UsuarioId IS NULL;

            IF @@ROWCOUNT = 0
                THROW 51002, N'El cliente ya tiene una cuenta de acceso vinculada.', 1;

            SET @ClienteId = @ClienteIdExistente;
        END

    COMMIT TRANSACTION;

    SELECT @UsuarioId AS UsuarioId, @ClienteId AS ClienteId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_ActualizarPassword
    @Id                  INT,
    @PasswordHash        NVARCHAR(255),
    @DebeCambiarPassword BIT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Usuarios
       SET PasswordHash = @PasswordHash,
           DebeCambiarPassword = @DebeCambiarPassword
     WHERE Id = @Id;

    IF @@ROWCOUNT = 0
        THROW 51000, N'Usuario no encontrado.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_TokenRecuperacion_Crear
    @UsuarioId INT,
    @TokenHash CHAR(64),
    @ExpiraEn  DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
        -- Invalida tokens anteriores sin usar del mismo usuario
        UPDATE dbo.TokensRecuperacion
           SET UsadoEn = SYSUTCDATETIME()
         WHERE UsuarioId = @UsuarioId AND UsadoEn IS NULL;

        INSERT INTO dbo.TokensRecuperacion (UsuarioId, TokenHash, ExpiraEn)
        VALUES (@UsuarioId, @TokenHash, @ExpiraEn);
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_TokenRecuperacion_ObtenerVigente
    @TokenHash CHAR(64),
    @AhoraUtc  DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT t.Id, t.UsuarioId, t.ExpiraEn
    FROM dbo.TokensRecuperacion t
    WHERE t.TokenHash = @TokenHash
      AND t.UsadoEn IS NULL
      AND t.ExpiraEn > @AhoraUtc;
END
GO

/* Consume el token y cambia la contraseÃ±a de forma atÃ³mica. */
CREATE OR ALTER PROCEDURE dbo.usp_TokenRecuperacion_Consumir
    @TokenId      INT,
    @PasswordHash NVARCHAR(255),
    @AhoraUtc     DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @UsuarioId INT;

    BEGIN TRANSACTION;
        UPDATE dbo.TokensRecuperacion
           SET UsadoEn = @AhoraUtc,
               @UsuarioId = UsuarioId
         WHERE Id = @TokenId
           AND UsadoEn IS NULL
           AND ExpiraEn > @AhoraUtc;

        IF @@ROWCOUNT = 0
            THROW 51003, N'El token de recuperaciÃ³n no es vÃ¡lido o ya expirÃ³.', 1;

        UPDATE dbo.Usuarios
           SET PasswordHash = @PasswordHash,
               DebeCambiarPassword = 0
         WHERE Id = @UsuarioId;
    COMMIT TRANSACTION;
END
GO

/* ============================================================================
   CLIENTES
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Cliente_Listar
    @Texto            NVARCHAR(100) = NULL,
    @IncluirInactivos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.Id, c.UsuarioId, c.Nombre, c.Cedula, c.Correo, c.Telefono, c.LicenciaConducir, c.Activo, c.FechaCreacion
    FROM dbo.Clientes c
    WHERE (@IncluirInactivos = 1 OR c.Activo = 1)
      AND (@Texto IS NULL
           OR c.Nombre LIKE N'%' + @Texto + N'%'
           OR c.Cedula LIKE N'%' + @Texto + N'%'
           OR c.Correo LIKE N'%' + @Texto + N'%')
    ORDER BY c.Nombre;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Cliente_ObtenerPorId
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.Id, c.UsuarioId, c.Nombre, c.Cedula, c.Correo, c.Telefono, c.LicenciaConducir, c.Activo, c.FechaCreacion
    FROM dbo.Clientes c
    WHERE c.Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Cliente_ObtenerPorCedula
    @Cedula NVARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.Id, c.UsuarioId, c.Nombre, c.Cedula, c.Correo, c.Telefono, c.LicenciaConducir, c.Activo, c.FechaCreacion
    FROM dbo.Clientes c
    WHERE c.Cedula = @Cedula;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Cliente_Crear
    @Nombre           NVARCHAR(100),
    @Cedula           NVARCHAR(20),
    @Correo           NVARCHAR(150) = NULL,
    @Telefono         NVARCHAR(20)  = NULL,
    @LicenciaConducir NVARCHAR(30)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Clientes (Nombre, Cedula, Correo, Telefono, LicenciaConducir)
    VALUES (@Nombre, @Cedula, @Correo, @Telefono, @LicenciaConducir);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Cliente_Actualizar
    @Id               INT,
    @Nombre           NVARCHAR(100),
    @Cedula           NVARCHAR(20),
    @Correo           NVARCHAR(150) = NULL,
    @Telefono         NVARCHAR(20)  = NULL,
    @LicenciaConducir NVARCHAR(30)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Clientes
       SET Nombre = @Nombre,
           Cedula = @Cedula,
           Correo = @Correo,
           Telefono = @Telefono,
           LicenciaConducir = @LicenciaConducir
     WHERE Id = @Id;

    IF @@ROWCOUNT = 0
        THROW 51000, N'Cliente no encontrado.', 1;
END
GO

/* Baja lÃ³gica: los clientes con historial no se borran fÃ­sicamente. */
CREATE OR ALTER PROCEDURE dbo.usp_Cliente_Desactivar
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
        UPDATE dbo.Clientes SET Activo = 0 WHERE Id = @Id;
        IF @@ROWCOUNT = 0
            THROW 51000, N'Cliente no encontrado.', 1;

        UPDATE u SET u.Activo = 0
        FROM dbo.Usuarios u
        JOIN dbo.Clientes c ON c.UsuarioId = u.Id
        WHERE c.Id = @Id;
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Cliente_ContarAlquileresActivos
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT COUNT(*) AS Total
    FROM dbo.Alquileres
    WHERE ClienteId = @Id AND Estado = N'Activo';
END
GO

/* ============================================================================
   CATEGORÃAS
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Categoria_Listar
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Nombre, Activo FROM dbo.Categorias WHERE Activo = 1 ORDER BY Nombre;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Categoria_ObtenerPorId
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Nombre, Activo FROM dbo.Categorias WHERE Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Categoria_Crear
    @Nombre NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Categorias (Nombre) VALUES (@Nombre);
    SELECT CAST(SCOPE_IDENTITY() AS INT) AS Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Categoria_Actualizar
    @Id INT, @Nombre NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Categorias SET Nombre = @Nombre WHERE Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Categoria_Desactivar
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Categorias SET Activo = 0 WHERE Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Parametros_Obtener
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (1) ComisionWalletGo, NombreComercial, Rnc, Telefono, Correo, Direccion,
           DiasMantenimientoPostDevolucion, PermitirRetirosWallet, DiasAvisoVencimiento,
           ImpuestoPct, RetencionPct, RecargoMoraPct, RetiroWalletClientePct
    FROM dbo.ParametrosGenerales ORDER BY Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Parametros_ActualizarComisionWalletGo
    @ComisionWalletGo DECIMAL(5,2)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.ParametrosGenerales SET ComisionWalletGo = @ComisionWalletGo WHERE Id = 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Configuracion_Actualizar
    @NombreComercial NVARCHAR(200), @Rnc NVARCHAR(20) = NULL, @Telefono NVARCHAR(30) = NULL,
    @Correo NVARCHAR(150) = NULL, @Direccion NVARCHAR(300) = NULL,
    @DiasMantenimientoPostDevolucion INT, @PermitirRetirosWallet BIT, @DiasAvisoVencimiento INT,
    @ImpuestoPct DECIMAL(5,2), @RetencionPct DECIMAL(5,2), @RecargoMoraPct DECIMAL(5,2), @RetiroWalletClientePct DECIMAL(5,2),
    @UsuarioId INT, @Usuario NVARCHAR(200), @Cambios NVARCHAR(500), @AnteriorJson NVARCHAR(MAX), @NuevoJson NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
        UPDATE dbo.ParametrosGenerales
           SET NombreComercial = @NombreComercial, Rnc = @Rnc, Telefono = @Telefono, Correo = @Correo,
               Direccion = @Direccion, DiasMantenimientoPostDevolucion = @DiasMantenimientoPostDevolucion,
               PermitirRetirosWallet = @PermitirRetirosWallet, DiasAvisoVencimiento = @DiasAvisoVencimiento,
               ImpuestoPct = @ImpuestoPct, RetencionPct = @RetencionPct, RecargoMoraPct = @RecargoMoraPct,
               RetiroWalletClientePct = @RetiroWalletClientePct,
               ComisionWalletGo = 100 - @RetiroWalletClientePct
         WHERE Id = 1;

        INSERT INTO dbo.ConfiguracionHistorial (UsuarioId, Usuario, Cambios, AnteriorJson, NuevoJson)
        VALUES (@UsuarioId, @Usuario, @Cambios, @AnteriorJson, @NuevoJson);
    COMMIT TRANSACTION;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Configuracion_Historial
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (100) Id, Fecha, Usuario, Cambios, AnteriorJson, NuevoJson
    FROM dbo.ConfiguracionHistorial
    ORDER BY Fecha DESC, Id DESC;
END
GO

/* ============================================================================
   VEHÃCULOS
   AlquilerActivoId: alquiler activo que ya comenzÃ³ (@Hoy). La API lo usa para
   derivar el estado "Alquilado".
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_Listar
    @Hoy              DATE,
    @Texto            NVARCHAR(100) = NULL,
    @CategoriaId      INT = NULL,
    @IncluirInactivos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SELECT v.Id, v.Placa, v.CategoriaId, c.Nombre AS CategoriaNombre, v.Marca, v.Modelo, v.Anio,
           v.PrecioDia, v.EstadoOperativo, v.MantenimientoHasta, v.FotoUrl, v.Activo,
           act.Id AS AlquilerActivoId, v.Color, v.Transmision, v.Capacidad, v.Observaciones
    FROM dbo.Vehiculos v
    JOIN dbo.Categorias c ON c.Id = v.CategoriaId
    OUTER APPLY (SELECT TOP (1) a.Id
                 FROM dbo.Alquileres a
                 WHERE a.VehiculoId = v.Id AND a.Estado = N'Activo' AND a.FechaInicio <= @Hoy
                 ORDER BY a.FechaInicio DESC) act
    WHERE (@IncluirInactivos = 1 OR v.Activo = 1)
      AND (@CategoriaId IS NULL OR v.CategoriaId = @CategoriaId)
      AND (@Texto IS NULL
           OR v.Placa  LIKE N'%' + @Texto + N'%'
           OR v.Marca  LIKE N'%' + @Texto + N'%'
           OR v.Modelo LIKE N'%' + @Texto + N'%')
    ORDER BY c.Nombre, v.Marca, v.Modelo;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_ObtenerPorId
    @Id  INT,
    @Hoy DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT v.Id, v.Placa, v.CategoriaId, c.Nombre AS CategoriaNombre, v.Marca, v.Modelo, v.Anio,
           v.PrecioDia, v.EstadoOperativo, v.MantenimientoHasta, v.FotoUrl, v.Activo,
           act.Id AS AlquilerActivoId, v.Color, v.Transmision, v.Capacidad, v.Observaciones
    FROM dbo.Vehiculos v
    JOIN dbo.Categorias c ON c.Id = v.CategoriaId
    OUTER APPLY (SELECT TOP (1) a.Id
                 FROM dbo.Alquileres a
                 WHERE a.VehiculoId = v.Id AND a.Estado = N'Activo' AND a.FechaInicio <= @Hoy
                 ORDER BY a.FechaInicio DESC) act
    WHERE v.Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_ExistePlaca
    @Placa     NVARCHAR(10),
    @ExcluirId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.Vehiculos
                                  WHERE Placa = @Placa AND (@ExcluirId IS NULL OR Id <> @ExcluirId))
                     THEN 1 ELSE 0 END AS BIT) AS Existe;
END
GO

/* VehÃ­culos activos SIN alquileres en conflicto con el rango.
   Si ademÃ¡s estÃ¡n en mantenimiento / fuera de servicio lo decide la API
   (se devuelven EstadoOperativo y MantenimientoHasta para ello). */
CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_ListarSinConflicto
    @FechaInicio DATE,
    @FechaFin    DATE,
    @Hoy         DATE,
    @CategoriaId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT v.Id, v.Placa, v.CategoriaId, c.Nombre AS CategoriaNombre, v.Marca, v.Modelo, v.Anio,
           v.PrecioDia, v.EstadoOperativo, v.MantenimientoHasta, v.FotoUrl, v.Activo,
           CAST(NULL AS INT) AS AlquilerActivoId, v.Color, v.Transmision, v.Capacidad, v.Observaciones
    FROM dbo.Vehiculos v
    JOIN dbo.Categorias c ON c.Id = v.CategoriaId
    WHERE v.Activo = 1
      AND (@CategoriaId IS NULL OR v.CategoriaId = @CategoriaId)
      AND NOT EXISTS (SELECT 1 FROM dbo.ufn_AlquileresEnConflicto(v.Id, @FechaInicio, @FechaFin, @Hoy, NULL))
    ORDER BY c.Nombre, v.PrecioDia;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_Crear
    @Placa       NVARCHAR(10),
    @CategoriaId INT,
    @Marca       NVARCHAR(50),
    @Modelo      NVARCHAR(50),
    @Anio        SMALLINT,
    @PrecioDia   DECIMAL(10,2),
    @FotoUrl     NVARCHAR(300) = NULL,
    @Color       NVARCHAR(30) = NULL,
    @Transmision NVARCHAR(20) = NULL,
    @Capacidad   INT = NULL,
    @Observaciones NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Vehiculos (Placa, CategoriaId, Marca, Modelo, Anio, PrecioDia, FotoUrl, Color, Transmision, Capacidad, Observaciones)
    VALUES (@Placa, @CategoriaId, @Marca, @Modelo, @Anio, @PrecioDia, @FotoUrl, @Color, @Transmision, @Capacidad, @Observaciones);

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_Actualizar
    @Id          INT,
    @Placa       NVARCHAR(10),
    @CategoriaId INT,
    @Marca       NVARCHAR(50),
    @Modelo      NVARCHAR(50),
    @Anio        SMALLINT,
    @PrecioDia   DECIMAL(10,2),
    @Color       NVARCHAR(30) = NULL,
    @Transmision NVARCHAR(20) = NULL,
    @Capacidad   INT = NULL,
    @Observaciones NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Vehiculos
       SET Placa = @Placa,
           CategoriaId = @CategoriaId,
           Marca = @Marca,
           Modelo = @Modelo,
           Anio = @Anio,
           PrecioDia = @PrecioDia,
           Color = @Color,
           Transmision = @Transmision,
           Capacidad = @Capacidad,
           Observaciones = @Observaciones
     WHERE Id = @Id;

    IF @@ROWCOUNT = 0
        THROW 51000, N'VehÃ­culo no encontrado.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_CambiarEstado
    @Id                 INT,
    @EstadoOperativo    NVARCHAR(20),
    @MantenimientoHasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Vehiculos
       SET EstadoOperativo = @EstadoOperativo,
           MantenimientoHasta = @MantenimientoHasta
     WHERE Id = @Id;

    IF @@ROWCOUNT = 0
        THROW 51000, N'VehÃ­culo no encontrado.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_ActualizarFoto
    @Id      INT,
    @FotoUrl NVARCHAR(300)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Vehiculos SET FotoUrl = @FotoUrl WHERE Id = @Id;
    IF @@ROWCOUNT = 0
        THROW 51000, N'VehÃ­culo no encontrado.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_Desactivar
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Vehiculos SET Activo = 0 WHERE Id = @Id;
    IF @@ROWCOUNT = 0
        THROW 51000, N'VehÃ­culo no encontrado.', 1;
END
GO

/* ============================================================================
   ALQUILERES
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_Listar
    @Hoy          DATE,
    @ClienteId    INT = NULL,
    @VehiculoId   INT = NULL,
    @Estado       NVARCHAR(20) = NULL,
    @SoloVencidos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SELECT a.Id, a.ClienteId, c.Nombre AS ClienteNombre, c.Cedula AS ClienteCedula,
           a.VehiculoId, v.Placa, v.Marca, v.Modelo,
           a.RegistradoPorUsuarioId, a.Canal, a.FechaInicio, a.FechaFinPactada, a.FechaDevolucion,
           a.PrecioDia, a.Dias, a.MontoBase, a.DiasMora, a.MontoMora, a.MontoTotal,
           a.Estado, a.Observaciones, a.FechaCreacion,
           COALESCE(f.TotalFacturado, 0) AS TotalFacturado
    FROM dbo.Alquileres a
    JOIN dbo.Clientes  c ON c.Id = a.ClienteId
    JOIN dbo.Vehiculos v ON v.Id = a.VehiculoId
    OUTER APPLY (SELECT SUM(x.Monto) AS TotalFacturado FROM dbo.Facturas x WHERE x.AlquilerId = a.Id) f
    WHERE (@ClienteId  IS NULL OR a.ClienteId  = @ClienteId)
      AND (@VehiculoId IS NULL OR a.VehiculoId = @VehiculoId)
      AND (@Estado     IS NULL OR a.Estado     = @Estado)
      AND (@SoloVencidos = 0 OR (a.Estado = N'Activo' AND a.FechaFinPactada < @Hoy))
    ORDER BY a.Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_ObtenerPorId
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT a.Id, a.ClienteId, c.Nombre AS ClienteNombre, c.Cedula AS ClienteCedula,
           a.VehiculoId, v.Placa, v.Marca, v.Modelo,
           a.RegistradoPorUsuarioId, a.Canal, a.FechaInicio, a.FechaFinPactada, a.FechaDevolucion,
           a.PrecioDia, a.Dias, a.MontoBase, a.DiasMora, a.MontoMora, a.MontoTotal,
           a.Estado, a.Observaciones, a.FechaCreacion,
           COALESCE(f.TotalFacturado, 0) AS TotalFacturado
    FROM dbo.Alquileres a
    JOIN dbo.Clientes  c ON c.Id = a.ClienteId
    JOIN dbo.Vehiculos v ON v.Id = a.VehiculoId
    OUTER APPLY (SELECT SUM(x.Monto) AS TotalFacturado FROM dbo.Facturas x WHERE x.AlquilerId = a.Id) f
    WHERE a.Id = @Id;
END
GO

/* Crea alquiler + factura inicial de forma atÃ³mica.
   Bloquea el vehÃ­culo para evitar doble alquiler concurrente. */
CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_Crear
    @ClienteId              INT,
    @VehiculoId             INT,
    @RegistradoPorUsuarioId INT = NULL,
    @Canal                  NVARCHAR(20),
    @FechaInicio            DATE,
    @FechaFinPactada        DATE,
    @PrecioDia              DECIMAL(10,2),
    @Dias                   INT,
    @MontoBase              DECIMAL(12,2),
    @MetodoPago             NVARCHAR(20),
    @ConceptoFactura        NVARCHAR(200),
    @Hoy                    DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @AlquilerId INT, @FacturaId INT;

    BEGIN TRANSACTION;

        -- Serializa operaciones sobre el mismo vehÃ­culo
        IF NOT EXISTS (SELECT 1 FROM dbo.Vehiculos WITH (UPDLOCK, HOLDLOCK) WHERE Id = @VehiculoId)
            THROW 51000, N'VehÃ­culo no encontrado.', 1;

        IF EXISTS (SELECT 1 FROM dbo.ufn_AlquileresEnConflicto(@VehiculoId, @FechaInicio, @FechaFinPactada, @Hoy, NULL))
            THROW 51001, N'El vehÃ­culo ya estÃ¡ comprometido en ese rango de fechas.', 1;

        INSERT INTO dbo.Alquileres
            (ClienteId, VehiculoId, RegistradoPorUsuarioId, Canal, FechaInicio, FechaFinPactada,
             PrecioDia, Dias, MontoBase, Estado)
        VALUES
            (@ClienteId, @VehiculoId, @RegistradoPorUsuarioId, @Canal, @FechaInicio, @FechaFinPactada,
             @PrecioDia, @Dias, @MontoBase, N'Activo');
        SET @AlquilerId = CAST(SCOPE_IDENTITY() AS INT);

        INSERT INTO dbo.Facturas (AlquilerId, Tipo, Concepto, Monto, MetodoPago)
        VALUES (@AlquilerId, N'Alquiler', @ConceptoFactura, @MontoBase, @MetodoPago);
        SET @FacturaId = CAST(SCOPE_IDENTITY() AS INT);

    COMMIT TRANSACTION;

    SELECT @AlquilerId AS AlquilerId, @FacturaId AS FacturaId;
END
GO

/* Modifica un alquiler activo. Si cambia el monto, la API envÃ­a el ajuste
   (positivo = cobro adicional, negativo = nota de crÃ©dito). */
CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_Modificar
    @Id              INT,
    @VehiculoId      INT,
    @FechaInicio     DATE,
    @FechaFinPactada DATE,
    @PrecioDia       DECIMAL(10,2),
    @Dias            INT,
    @MontoBase       DECIMAL(12,2),
    @MontoAjuste     DECIMAL(12,2),
    @MetodoPago      NVARCHAR(20) = NULL,
    @ConceptoAjuste  NVARCHAR(200) = NULL,
    @Hoy             DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FacturaAjusteId INT = NULL;

    BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM dbo.Vehiculos WITH (UPDLOCK, HOLDLOCK) WHERE Id = @VehiculoId)
            THROW 51000, N'VehÃ­culo no encontrado.', 1;

        IF EXISTS (SELECT 1 FROM dbo.ufn_AlquileresEnConflicto(@VehiculoId, @FechaInicio, @FechaFinPactada, @Hoy, @Id))
            THROW 51001, N'El vehÃ­culo ya estÃ¡ comprometido en ese rango de fechas.', 1;

        UPDATE dbo.Alquileres
           SET VehiculoId = @VehiculoId,
               FechaInicio = @FechaInicio,
               FechaFinPactada = @FechaFinPactada,
               PrecioDia = @PrecioDia,
               Dias = @Dias,
               MontoBase = @MontoBase,
               FechaActualizacion = SYSUTCDATETIME()
         WHERE Id = @Id
           AND Estado = N'Activo';

        IF @@ROWCOUNT = 0
            THROW 51002, N'El alquiler no existe o ya no estÃ¡ activo.', 1;

        IF @MontoAjuste <> 0
        BEGIN
            INSERT INTO dbo.Facturas (AlquilerId, Tipo, Concepto, Monto, MetodoPago)
            VALUES (@Id, N'Ajuste', @ConceptoAjuste, @MontoAjuste, @MetodoPago);
            SET @FacturaAjusteId = CAST(SCOPE_IDENTITY() AS INT);
        END

    COMMIT TRANSACTION;

    SELECT @FacturaAjusteId AS FacturaAjusteId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_Cancelar
    @Id               INT,
    @Motivo           NVARCHAR(500),
    @MontoReembolso   DECIMAL(12,2),
    @ConceptoAjuste   NVARCHAR(200) = NULL,
    @MetodoPago       NVARCHAR(20)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FacturaAjusteId INT = NULL;

    BEGIN TRANSACTION;
        UPDATE dbo.Alquileres
           SET Estado = N'Cancelado',
               Observaciones = @Motivo,
               FechaActualizacion = SYSUTCDATETIME()
         WHERE Id = @Id
           AND Estado = N'Activo';

        IF @@ROWCOUNT = 0
            THROW 51002, N'El alquiler no existe o ya no estÃ¡ activo.', 1;

        IF @MontoReembolso > 0
        BEGIN
            INSERT INTO dbo.Facturas (AlquilerId, Tipo, Concepto, Monto, MetodoPago)
            VALUES (@Id, N'Ajuste', @ConceptoAjuste, -@MontoReembolso, @MetodoPago);
            SET @FacturaAjusteId = CAST(SCOPE_IDENTITY() AS INT);
        END
    COMMIT TRANSACTION;

    SELECT @FacturaAjusteId AS FacturaAjusteId;
END
GO

/* DevoluciÃ³n: cierra el alquiler, factura la mora (si la API la calculÃ³)
   y envÃ­a el vehÃ­culo a mantenimiento hasta la fecha indicada por la API. */
CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_RegistrarDevolucion
    @Id                 INT,
    @FechaDevolucion    DATE,
    @DiasMora           INT,
    @MontoMora          DECIMAL(12,2),
    @MetodoPago         NVARCHAR(20) = NULL,
    @ConceptoMora       NVARCHAR(200) = NULL,
    @MantenimientoHasta DATE,
    @DanosEncontrados   BIT = 0,
    @Observaciones      NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @VehiculoId INT, @FacturaMoraId INT = NULL;

    BEGIN TRANSACTION;
        UPDATE dbo.Alquileres
           SET FechaDevolucion = @FechaDevolucion,
               DiasMora = @DiasMora,
               MontoMora = @MontoMora,
               Estado = N'Completado',
               DanosEncontrados = @DanosEncontrados,
               Observaciones = COALESCE(@Observaciones, Observaciones),
               FechaActualizacion = SYSUTCDATETIME(),
               @VehiculoId = VehiculoId
         WHERE Id = @Id
           AND Estado = N'Activo';

        IF @@ROWCOUNT = 0
            THROW 51002, N'El alquiler no existe o ya no estÃ¡ activo.', 1;

        IF @MontoMora > 0
        BEGIN
            INSERT INTO dbo.Facturas (AlquilerId, Tipo, Concepto, Monto, MetodoPago)
            VALUES (@Id, N'Mora', @ConceptoMora, @MontoMora, @MetodoPago);
            SET @FacturaMoraId = CAST(SCOPE_IDENTITY() AS INT);
        END

        UPDATE dbo.Vehiculos
           SET EstadoOperativo = N'Mantenimiento',
               MantenimientoHasta = @MantenimientoHasta
         WHERE Id = @VehiculoId
           AND EstadoOperativo <> N'FueraDeServicio';
    COMMIT TRANSACTION;

    SELECT @FacturaMoraId AS FacturaMoraId;
END
GO

/* ============================================================================
   FACTURAS
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Factura_Listar
    @ClienteId  INT = NULL,
    @AlquilerId INT = NULL,
    @Desde      DATETIME2(0) = NULL,
    @Hasta      DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT f.Id, f.AlquilerId, f.Tipo, f.Concepto, f.Monto, f.MetodoPago, f.FechaEmision,
           c.Id AS ClienteId, c.Nombre AS ClienteNombre, c.Cedula AS ClienteCedula,
           c.Telefono AS ClienteTelefono, c.Correo AS ClienteCorreo,
           v.Id AS VehiculoId, v.Placa, v.Marca, v.Modelo, cat.Nombre AS CategoriaNombre,
           a.FechaInicio, a.FechaFinPactada, a.Dias, a.PrecioDia
    FROM dbo.Facturas f
    JOIN dbo.Alquileres a  ON a.Id = f.AlquilerId
    JOIN dbo.Clientes   c  ON c.Id = a.ClienteId
    JOIN dbo.Vehiculos  v  ON v.Id = a.VehiculoId
    JOIN dbo.Categorias cat ON cat.Id = v.CategoriaId
    WHERE (@ClienteId  IS NULL OR a.ClienteId = @ClienteId)
      AND (@AlquilerId IS NULL OR f.AlquilerId = @AlquilerId)
      AND (@Desde IS NULL OR f.FechaEmision >= @Desde)
      AND (@Hasta IS NULL OR f.FechaEmision <  @Hasta)
    ORDER BY f.Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Factura_ObtenerPorId
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT f.Id, f.AlquilerId, f.Tipo, f.Concepto, f.Monto, f.MetodoPago, f.FechaEmision,
           c.Id AS ClienteId, c.Nombre AS ClienteNombre, c.Cedula AS ClienteCedula,
           c.Telefono AS ClienteTelefono, c.Correo AS ClienteCorreo,
           v.Id AS VehiculoId, v.Placa, v.Marca, v.Modelo, cat.Nombre AS CategoriaNombre,
           a.FechaInicio, a.FechaFinPactada, a.Dias, a.PrecioDia
    FROM dbo.Facturas f
    JOIN dbo.Alquileres a  ON a.Id = f.AlquilerId
    JOIN dbo.Clientes   c  ON c.Id = a.ClienteId
    JOIN dbo.Vehiculos  v  ON v.Id = a.VehiculoId
    JOIN dbo.Categorias cat ON cat.Id = v.CategoriaId
    WHERE f.Id = @Id;
END
GO

/* ============================================================================
   DASHBOARD
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Dashboard_Resumen
    @Hoy        DATE,
    @InicioMes  DATETIME2(0),
    @FinMes     DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        (SELECT COUNT(*) FROM dbo.Clientes WHERE Activo = 1)                                          AS TotalClientes,
        (SELECT COUNT(*) FROM dbo.Alquileres WHERE Estado = N'Activo')                                AS AlquileresActivos,
        (SELECT COUNT(*) FROM dbo.Alquileres WHERE Estado = N'Activo' AND FechaFinPactada < @Hoy)     AS AlquileresVencidos,
        (SELECT COUNT(*) FROM dbo.Alquileres WHERE Estado = N'Activo' AND FechaFinPactada <= @Hoy)    AS PendientesDevolucion,
        (SELECT COALESCE(SUM(Monto), 0) FROM dbo.Facturas)                                            AS IngresosTotales,
        (SELECT COALESCE(SUM(Monto), 0) FROM dbo.Facturas
          WHERE FechaEmision >= @InicioMes AND FechaEmision < @FinMes)                                AS IngresosMes;
END
GO

/* ---------------------------------------------------------------------------
   Wallet GO
   --------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.usp_Wallet_Movimientos
    @ClienteId INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Tipo, Monto, Concepto, Fecha, AlquilerId
    FROM dbo.WalletMovimientos
    WHERE ClienteId = @ClienteId
    ORDER BY Fecha DESC, Id DESC;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Wallet_Saldo
    @ClienteId INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT ISNULL(SUM(CASE WHEN Tipo = N'CREDITO' THEN Monto ELSE -Monto END), 0) AS Saldo
    FROM dbo.WalletMovimientos
    WHERE ClienteId = @ClienteId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Wallet_Acreditar
    @ClienteId INT, @Monto DECIMAL(12,2), @Concepto NVARCHAR(200), @AlquilerId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Monto > 0
        INSERT INTO dbo.WalletMovimientos (ClienteId, Tipo, Monto, Concepto, AlquilerId)
        VALUES (@ClienteId, N'CREDITO', @Monto, @Concepto, @AlquilerId);
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Wallet_Retirar
    @ClienteId INT, @Monto DECIMAL(12,2), @Concepto NVARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;
    IF @Monto > 0
        INSERT INTO dbo.WalletMovimientos (ClienteId, Tipo, Monto, Concepto)
        VALUES (@ClienteId, N'RETIRO', @Monto, @Concepto);
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Wallet_Debitar
    @ClienteId INT, @Monto DECIMAL(12,2), @Concepto NVARCHAR(200), @AlquilerId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Monto > 0
        INSERT INTO dbo.WalletMovimientos (ClienteId, Tipo, Monto, Concepto, AlquilerId)
        VALUES (@ClienteId, N'DEBITO', @Monto, @Concepto, @AlquilerId);
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Wallet_IngresosRetiros
    @Desde DATE = NULL, @Hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT m.Id, c.Nombre AS ClienteNombre, m.Monto, m.Fecha
    FROM dbo.WalletMovimientos m
    JOIN dbo.Clientes c ON c.Id = m.ClienteId
    WHERE m.Tipo = N'RETIRO'
      AND (@Desde IS NULL OR m.Fecha >= @Desde)
      AND (@Hasta IS NULL OR m.Fecha < DATEADD(DAY, 1, @Hasta))
    ORDER BY m.Fecha DESC;
END
GO

PRINT N'Procedimientos AutoGo creados.';
GO

/* ============================================================================
   UNICO DATO INICIAL: administrador para poder entrar por primera vez.
     Correo:     admin@autogo.com
     Contrasena: Admin2026   (el sistema obliga a cambiarla al primer ingreso)
   Todo lo demas (categorias, vehiculos, clientes) lo cargas tu desde la API.
   ============================================================================ */
IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE Correo = N'admin@autogo.com')
    INSERT INTO dbo.Usuarios (Nombre, Correo, PasswordHash, Rol, DebeCambiarPassword)
    VALUES (N'Administrador', N'admin@autogo.com', N'$2b$11$6D8YEP9BFUvDys0BP61OTu44wVnC4hnwrMANITSEhRLajWdycbpuS', N'Administrador', 1);
GO

SET NOEXEC OFF;
GO
PRINT N'Base AutoGo lista (tablas + procedimientos).';
GO

/* ============================================================================
   >>> Sistema-ADV_02_Seguridad_Auditoria_20261126.sql
   ============================================================================ */
/* ============================================================================
   AutoGo - ActualizaciÃ³n de seguridad y auditorÃ­a
   Archivo: Sistema-ADV_02_Seguridad_Auditoria_20261126.sql
   Fecha: 2026-11-26
   Objetivo: reforzar seguridad autenticaciÃ³n, permisos, auditorÃ­a y trazabilidad
   SIN TOCAR wallet ni pagos.
   Ejecutar sobre la base [Sistema-ADV] de Azure SQL.
   ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [Sistema-ADV];
GO

/* ============================================================================
   AutoGo - ActualizaciÃ³n de seguridad y auditorÃ­a
   Archivo: Sistema-ADV_02_Seguridad_Auditoria_20261126.sql
   Fecha: 2026-11-26
   Objetivo: reforzar seguridad autenticaciÃ³n, permisos, auditorÃ­a y trazabilidad
   SIN TOCAR wallet ni pagos.
   Ejecutar sobre la base [Sistema-ADV] de Azure SQL.
   ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [Sistema-ADV];
GO

/* ------------------------------------------------------------------------
   1) Campos adicionales para usuarios
   ------------------------------------------------------------------------ */
IF COL_LENGTH(N'dbo.Usuarios', N'IntentosFallidos') IS NULL
BEGIN
	ALTER TABLE dbo.Usuarios
		ADD IntentosFallidos INT NOT NULL CONSTRAINT DF_Usuarios_IntentosFallidos DEFAULT (0),
			BloqueadoHastaUtc DATETIME2(0) NULL,
			FechaUltimoCambioPassword DATETIME2(0) NULL;
END
GO

/* ------------------------------------------------------------------------
   2) Tabla de intentos de login
   ------------------------------------------------------------------------ */
IF OBJECT_ID(N'dbo.LoginIntentos', N'U') IS NULL
BEGIN
	CREATE TABLE dbo.LoginIntentos
	(
		Id           INT IDENTITY(1,1) NOT NULL,
		UsuarioId    INT NULL,
		Correo       NVARCHAR(150) NULL,
		Exito        BIT NOT NULL,
		IpAddress    NVARCHAR(64) NULL,
		UserAgent    NVARCHAR(512) NULL,
		FechaUtc     DATETIME2(0) NOT NULL CONSTRAINT DF_LoginIntentos_FechaUtc DEFAULT (SYSUTCDATETIME()),
		CONSTRAINT PK_LoginIntentos PRIMARY KEY CLUSTERED (Id)
	);
END
GO

/* ------------------------------------------------------------------------
   3) Tabla de auditorÃ­a general
   ------------------------------------------------------------------------ */
IF OBJECT_ID(N'dbo.AuditoriaAcciones', N'U') IS NULL
BEGIN
	CREATE TABLE dbo.AuditoriaAcciones
	(
		Id            INT IDENTITY(1,1) NOT NULL,
		UsuarioId     INT NULL,
		UsuarioNombre NVARCHAR(150) NULL,
		Entidad       NVARCHAR(100) NOT NULL,
		EntidadId     INT NULL,
		Accion        NVARCHAR(50) NOT NULL,
		Detalle       NVARCHAR(500) NULL,
		AntesJson     NVARCHAR(MAX) NULL,
		DespuesJson   NVARCHAR(MAX) NULL,
		IpAddress     NVARCHAR(64) NULL,
		FechaUtc      DATETIME2(0) NOT NULL CONSTRAINT DF_AuditoriaAcciones_FechaUtc DEFAULT (SYSUTCDATETIME()),
		CONSTRAINT PK_AuditoriaAcciones PRIMARY KEY CLUSTERED (Id)
	);
END
GO

/* ------------------------------------------------------------------------
   4) Ãndices para seguridad y trazabilidad
   ------------------------------------------------------------------------ */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Usuarios_BloqueadoHastaUtc' AND object_id = OBJECT_ID(N'dbo.Usuarios'))
BEGIN
	CREATE NONCLUSTERED INDEX IX_Usuarios_BloqueadoHastaUtc
		ON dbo.Usuarios (BloqueadoHastaUtc)
		INCLUDE (IntentosFallidos);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LoginIntentos_Usuario_Fecha' AND object_id = OBJECT_ID(N'dbo.LoginIntentos'))
BEGIN
	CREATE NONCLUSTERED INDEX IX_LoginIntentos_Usuario_Fecha
		ON dbo.LoginIntentos (UsuarioId, FechaUtc DESC);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AuditoriaAcciones_Entidad' AND object_id = OBJECT_ID(N'dbo.AuditoriaAcciones'))
BEGIN
	CREATE NONCLUSTERED INDEX IX_AuditoriaAcciones_Entidad
		ON dbo.AuditoriaAcciones (Entidad, EntidadId, FechaUtc DESC);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AuditoriaAcciones_Usuario' AND object_id = OBJECT_ID(N'dbo.AuditoriaAcciones'))
BEGIN
	CREATE NONCLUSTERED INDEX IX_AuditoriaAcciones_Usuario
		ON dbo.AuditoriaAcciones (UsuarioId, FechaUtc DESC);
END
GO

/* ------------------------------------------------------------------------
   5) Procedimiento: registrar intento de login
   ------------------------------------------------------------------------ */
IF OBJECT_ID(N'dbo.usp_Login_RegistrarIntento', N'P') IS NULL
BEGIN
	EXEC(N'
	CREATE PROCEDURE dbo.usp_Login_RegistrarIntento
		@UsuarioId INT = NULL,
		@Correo NVARCHAR(150) = NULL,
		@Exito BIT,
		@IpAddress NVARCHAR(64) = NULL,
		@UserAgent NVARCHAR(512) = NULL
	AS
	BEGIN
		SET NOCOUNT ON;
		INSERT INTO dbo.LoginIntentos (UsuarioId, Correo, Exito, IpAddress, UserAgent)
		VALUES (@UsuarioId, @Correo, @Exito, @IpAddress, @UserAgent);
	END
	');
END
GO

/* ------------------------------------------------------------------------
   6) Procedimiento: registrar auditorÃ­a global
   ------------------------------------------------------------------------ */
IF OBJECT_ID(N'dbo.usp_Auditoria_Registrar', N'P') IS NULL
BEGIN
	EXEC(N'
	CREATE PROCEDURE dbo.usp_Auditoria_Registrar
		@UsuarioId INT = NULL,
		@UsuarioNombre NVARCHAR(150) = NULL,
		@Entidad NVARCHAR(100),
		@EntidadId INT = NULL,
		@Accion NVARCHAR(50),
		@Detalle NVARCHAR(500) = NULL,
		@AntesJson NVARCHAR(MAX) = NULL,
		@DespuesJson NVARCHAR(MAX) = NULL,
		@IpAddress NVARCHAR(64) = NULL
	AS
	BEGIN
		SET NOCOUNT ON;
		INSERT INTO dbo.AuditoriaAcciones
			(UsuarioId, UsuarioNombre, Entidad, EntidadId, Accion, Detalle, AntesJson, DespuesJson, IpAddress)
		VALUES
			(@UsuarioId, @UsuarioNombre, @Entidad, @EntidadId, @Accion, @Detalle, @AntesJson, @DespuesJson, @IpAddress);
	END
	');
END
GO

/* ------------------------------------------------------------------------
   7) Procedimiento: actualizar bloqueo por intentos fallidos
   ------------------------------------------------------------------------ */
IF OBJECT_ID(N'dbo.usp_Usuario_ActualizarBloqueo', N'P') IS NULL
BEGIN
	EXEC(N'
	CREATE PROCEDURE dbo.usp_Usuario_ActualizarBloqueo
		@UsuarioId INT,
		@IntentosFallidos INT,
		@BloqueadoHastaUtc DATETIME2(0) = NULL
	AS
	BEGIN
		SET NOCOUNT ON;
		UPDATE dbo.Usuarios
		   SET IntentosFallidos = @IntentosFallidos,
			   BloqueadoHastaUtc = @BloqueadoHastaUtc
		 WHERE Id = @UsuarioId;
	END
	');
END
GO

/* ------------------------------------------------------------------------
   8) Procedimiento: verificar si un usuario estÃ¡ bloqueado
   ------------------------------------------------------------------------ */
IF OBJECT_ID(N'dbo.usp_Usuario_EstaBloqueado', N'P') IS NULL
BEGIN
	EXEC(N'
	CREATE PROCEDURE dbo.usp_Usuario_EstaBloqueado
		@UsuarioId INT,
		@AhoraUtc DATETIME2(0)
	AS
	BEGIN
		SET NOCOUNT ON;
		SELECT CAST(CASE WHEN u.BloqueadoHastaUtc IS NOT NULL AND u.BloqueadoHastaUtc > @AhoraUtc THEN 1 ELSE 0 END AS BIT) AS EstaBloqueado
		FROM dbo.Usuarios u
		WHERE u.Id = @UsuarioId;
	END
	');
END
GO

PRINT N'ActualizaciÃ³n de seguridad y auditorÃ­a aplicada correctamente.';
GO


/* ============================================================================
   >>> Sistema-ADV_03_WalletPago_20261129.sql
   ============================================================================ */
/* ============================================================================
   AutoGo - Pago de alquiler con saldo Wallet GO
   Archivo: Sistema-ADV_03_WalletPago_20261129.sql
   Fecha: 2026-11-29
   Objetivo: permitir que el cliente pague (total o parcialmente) un alquiler
   con su saldo de Wallet GO. Idempotente, ejecutar sobre [Sistema-ADV].
   ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [Sistema-ADV];
GO

/* ------------------------------------------------------------------------
   1) Permite el nuevo movimiento DEBITO (gasto de saldo) y el nuevo
      mÃ©todo de pago Wallet en las facturas.
   ------------------------------------------------------------------------ */
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'CK_WalletMovimientos_Tipo')
    ALTER TABLE dbo.WalletMovimientos DROP CONSTRAINT CK_WalletMovimientos_Tipo;
GO
ALTER TABLE dbo.WalletMovimientos
    ADD CONSTRAINT CK_WalletMovimientos_Tipo CHECK (Tipo IN (N'CREDITO', N'RETIRO', N'DEBITO'));
GO

IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'CK_Facturas_Metodo')
    ALTER TABLE dbo.Facturas DROP CONSTRAINT CK_Facturas_Metodo;
GO
ALTER TABLE dbo.Facturas
    ADD CONSTRAINT CK_Facturas_Metodo CHECK (MetodoPago IS NULL OR MetodoPago IN (N'Efectivo', N'Tarjeta', N'Transferencia', N'Wallet'));
GO

/* ------------------------------------------------------------------------
   2) Procedimiento: debitar Wallet GO (pago de alquiler con el saldo).
   ------------------------------------------------------------------------ */
CREATE OR ALTER PROCEDURE dbo.usp_Wallet_Debitar
    @ClienteId INT, @Monto DECIMAL(12,2), @Concepto NVARCHAR(200), @AlquilerId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @Monto > 0
        INSERT INTO dbo.WalletMovimientos (ClienteId, Tipo, Monto, Concepto, AlquilerId)
        VALUES (@ClienteId, N'DEBITO', @Monto, @Concepto, @AlquilerId);
END
GO

PRINT N'Pago de alquiler con Wallet GO aplicado correctamente.';
GO


/* ============================================================================
   >>> Sistema-ADV_04_CategoriaEditarDesactivar_20261129.sql
   ============================================================================ */
/* ============================================================================
   AutoGo - Editar y desactivar categorÃ­as de vehÃ­culos
   Archivo: Sistema-ADV_04_CategoriaEditarDesactivar_20261129.sql
   Fecha: 2026-11-29
   Objetivo: agregar los procedimientos que faltaban para renombrar y
   desactivar una categorÃ­a (antes solo existÃ­an listar y crear).
   Idempotente, ejecutar sobre [Sistema-ADV].
   ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [Sistema-ADV];
GO

CREATE OR ALTER PROCEDURE dbo.usp_Categoria_Actualizar
    @Id INT, @Nombre NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Categorias SET Nombre = @Nombre WHERE Id = @Id;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Categoria_Desactivar
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Categorias SET Activo = 0 WHERE Id = @Id;
END
GO

PRINT N'Editar/desactivar categorÃ­as aplicado correctamente.';
GO


/* ============================================================================
   >>> Sistema-ADV_05_DevolucionInspeccion_20261129.sql
   ============================================================================ */
/* ============================================================================
   AutoGo - InspecciÃ³n de devoluciÃ³n (daÃ±os/observaciones)
   Archivo: Sistema-ADV_05_DevolucionInspeccion_20261129.sql
   Fecha: 2026-11-29
   Objetivo: permitir registrar si se encontraron daÃ±os y observaciones al
   registrar la devoluciÃ³n de un alquiler (el frontend ya los enviaba, el
   backend no los aceptaba). Idempotente, ejecutar sobre [Sistema-ADV].
   ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [Sistema-ADV];
GO

IF COL_LENGTH(N'dbo.Alquileres', N'DanosEncontrados') IS NULL
BEGIN
    ALTER TABLE dbo.Alquileres
        ADD DanosEncontrados BIT NOT NULL CONSTRAINT DF_Alquileres_DanosEncontrados DEFAULT (0);
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Alquiler_RegistrarDevolucion
    @Id                 INT,
    @FechaDevolucion    DATE,
    @DiasMora           INT,
    @MontoMora          DECIMAL(12,2),
    @MetodoPago         NVARCHAR(20) = NULL,
    @ConceptoMora       NVARCHAR(200) = NULL,
    @MantenimientoHasta DATE,
    @DanosEncontrados   BIT = 0,
    @Observaciones      NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @VehiculoId INT, @FacturaMoraId INT = NULL;

    BEGIN TRANSACTION;
        UPDATE dbo.Alquileres
           SET FechaDevolucion = @FechaDevolucion,
               DiasMora = @DiasMora,
               MontoMora = @MontoMora,
               Estado = N'Completado',
               DanosEncontrados = @DanosEncontrados,
               Observaciones = COALESCE(@Observaciones, Observaciones),
               FechaActualizacion = SYSUTCDATETIME(),
               @VehiculoId = VehiculoId
         WHERE Id = @Id
           AND Estado = N'Activo';

        IF @@ROWCOUNT = 0
            THROW 51002, N'El alquiler no existe o ya no estÃ¡ activo.', 1;

        IF @MontoMora > 0
        BEGIN
            INSERT INTO dbo.Facturas (AlquilerId, Tipo, Concepto, Monto, MetodoPago)
            VALUES (@Id, N'Mora', @ConceptoMora, @MontoMora, @MetodoPago);
            SET @FacturaMoraId = CAST(SCOPE_IDENTITY() AS INT);
        END

        UPDATE dbo.Vehiculos
           SET EstadoOperativo = N'Mantenimiento',
               MantenimientoHasta = @MantenimientoHasta
         WHERE Id = @VehiculoId
           AND EstadoOperativo <> N'FueraDeServicio';
    COMMIT TRANSACTION;

    SELECT @FacturaMoraId AS FacturaMoraId;
END
GO

PRINT N'InspecciÃ³n de devoluciÃ³n (daÃ±os/observaciones) aplicado correctamente.';
GO


/* ============================================================================
   >>> Sistema-ADV_Datos_20261129.sql
   ============================================================================ */
/* ============================================================================
   AutoGo - Exportacion de datos (Sistema-ADV, instancia local)
   Generado: 2026-11-29 00:06:57
   Excluye: vehiculo de prueba QA00001.
   Ejecutar DESPUES del esquema (Version_Azure + migraciones 02-05).
   ============================================================================ */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE [Sistema-ADV];
GO

/* Limpia todo lo existente (incluidos los seeds del script de esquema) para reemplazar por completo. */
DELETE FROM dbo.TokensRecuperacion;
DELETE FROM dbo.AuditoriaAcciones;
DELETE FROM dbo.LoginIntentos;
DELETE FROM dbo.WalletMovimientos;
DELETE FROM dbo.Facturas;
DELETE FROM dbo.Alquileres;
DELETE FROM dbo.ConfiguracionHistorial;
DELETE FROM dbo.ParametrosGenerales;
DELETE FROM dbo.Vehiculos;
DELETE FROM dbo.Clientes;
DELETE FROM dbo.Categorias;
DELETE FROM dbo.Usuarios;
GO

/* ---------- Usuarios ---------- */
SET IDENTITY_INSERT dbo.Usuarios ON;
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (1, N'Administrador', N'admin@autogo.com', N'$2b$11$6D8YEP9BFUvDys0BP61OTu44wVnC4hnwrMANITSEhRLajWdycbpuS', N'Administrador', 0, 1, '2026-11-22 05:21:18.000', '2026-11-29 03:56:31.000', 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (2, N'Test Superadmin', N'test.superadmin@autogo.com', N'$2a$11$eigH62K.18zGG5Tp2AQiE.ZXIWbxEeQ/Jac08VYBBUWs9xvYIF2hW', N'Administrador', 0, 1, '2026-11-22 05:21:32.000', '2026-11-25 13:02:29.000', 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (3, N'Test Operador', N'test.operador@autogo.com', N'$2a$11$cYLMLsT/HQvP2CbqU5vgxug/D1q3ZoDOjD/U0Hp7cf4giIkE16nAq', N'Operador', 0, 1, '2026-11-22 05:21:32.000', '2026-11-29 03:56:51.000', 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (4, N'Test Operador Nuevo', N'test.operador.nuevo@autogo.com', N'$2a$11$qWrcMdBR7dZusyYplzs6YeOqk7WDnj81xjKIFkxlgR0xNAlMldwJi', N'Operador', 1, 1, '2026-11-22 05:21:32.000', NULL, 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (5, N'Pedro Operador', N'pedro.operador@autogo.com', N'$2a$11$P0WYXBVdLHZmiVVB6qIfr.HOw8WWk5VituLh59qmxoPNjGsXeJq9e', N'Operador', 0, 1, '2026-11-22 05:33:21.000', '2026-11-27 15:01:27.000', 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (6, N'Cliente Demo', N'cliente.demo@autogo.com', N'$2a$11$d0iXe/xWPT3x0u9B9SZjeuXY50SlXTa833GPVsGiwgTFX4LcaQnr.', N'Cliente', 0, 1, '2026-11-22 06:04:51.000', '2026-11-22 06:19:21.000', 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (7, N'Test Glass', N'testglass2@autogo.test', N'$2a$11$OtevSLsuRiJxeE2A.Zpe6OcpUFHUC62InlIV0YoyS9wGLuLIFdSb.', N'Cliente', 0, 1, '2026-11-25 21:15:40.000', '2026-11-26 12:33:41.000', 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (8, N'QA Admin Temp', N'qa.admin.temp@autogo.local', N'$2a$11$WG4fXZyz2HoRI76.pVrHMuHx//vec8dMfaKsbru.hrcZa9RMcf6g2', N'Administrador', 1, 0, '2026-11-29 03:51:51.000', NULL, 0, NULL, NULL);
INSERT INTO dbo.Usuarios ([Id], [Nombre], [Correo], [PasswordHash], [Rol], [DebeCambiarPassword], [Activo], [FechaCreacion], [UltimoAccesoUtc], [IntentosFallidos], [BloqueadoHastaUtc], [FechaUltimoCambioPassword]) VALUES (9, N'QA Cliente Portal', N'qa.cliente.portal@autogo.local', N'$2a$11$O7jZDx7M38ProGTDmLQLTunfzkSeHqjWWe.L7D/MQG4uh4Q1k2ZVS', N'Cliente', 0, 1, '2026-11-29 03:54:03.000', NULL, 0, NULL, NULL);
SET IDENTITY_INSERT dbo.Usuarios OFF;
DECLARE @maxid_Usuarios INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.Usuarios);
DBCC CHECKIDENT ('dbo.Usuarios', RESEED, @maxid_Usuarios);
GO

/* ---------- Categorias ---------- */
SET IDENTITY_INSERT dbo.Categorias ON;
INSERT INTO dbo.Categorias ([Id], [Nombre], [Activo]) VALUES (1, N'SUV', 1);
INSERT INTO dbo.Categorias ([Id], [Nombre], [Activo]) VALUES (2, N'QA Categoria Editada', 0);
SET IDENTITY_INSERT dbo.Categorias OFF;
DECLARE @maxid_Categorias INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.Categorias);
DBCC CHECKIDENT ('dbo.Categorias', RESEED, @maxid_Categorias);
GO

/* ---------- Clientes ---------- */
SET IDENTITY_INSERT dbo.Clientes ON;
INSERT INTO dbo.Clientes ([Id], [UsuarioId], [Nombre], [Cedula], [Correo], [Telefono], [LicenciaConducir], [Activo], [FechaCreacion]) VALUES (1, 6, N'Cliente Demo', N'001-1234567-8', N'cliente.demo@autogo.com', NULL, NULL, 1, '2026-11-22 06:04:51.000');
INSERT INTO dbo.Clientes ([Id], [UsuarioId], [Nombre], [Cedula], [Correo], [Telefono], [LicenciaConducir], [Activo], [FechaCreacion]) VALUES (2, NULL, N'pablo', N'123-9012938-0', N'aiodjas@mail.com', N'102-938-0218', N'1230918273901723', 1, '2026-11-22 06:59:49.000');
INSERT INTO dbo.Clientes ([Id], [UsuarioId], [Nombre], [Cedula], [Correo], [Telefono], [LicenciaConducir], [Activo], [FechaCreacion]) VALUES (3, 7, N'Test Glass', N'001-1234567-9', N'testglass2@autogo.test', N'809-123-4568', N'L12345679', 1, '2026-11-25 21:15:40.000');
INSERT INTO dbo.Clientes ([Id], [UsuarioId], [Nombre], [Cedula], [Correo], [Telefono], [LicenciaConducir], [Activo], [FechaCreacion]) VALUES (4, NULL, N'QA Cliente Temp', N'001-9999999-9', NULL, N'809-555-1234', NULL, 0, '2026-11-29 03:46:17.000');
INSERT INTO dbo.Clientes ([Id], [UsuarioId], [Nombre], [Cedula], [Correo], [Telefono], [LicenciaConducir], [Activo], [FechaCreacion]) VALUES (5, 9, N'QA Cliente Portal', N'001-8888888-8', N'qa.cliente.portal@autogo.local', NULL, NULL, 1, '2026-11-29 03:54:03.000');
SET IDENTITY_INSERT dbo.Clientes OFF;
DECLARE @maxid_Clientes INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.Clientes);
DBCC CHECKIDENT ('dbo.Clientes', RESEED, @maxid_Clientes);
GO

/* ---------- Vehiculos ---------- */
SET IDENTITY_INSERT dbo.Vehiculos ON;
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (1, N'A111111', 1, N'Toyota', N'RAV4', 2024, 3500.00, N'Disponible', NULL, N'/media/vehiculos/toyota-rav4.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (2, N'A222222', 1, N'Honda', N'CR-V', 2023, 3300.00, N'FueraDeServicio', NULL, N'/media/vehiculos/honda-cr-v.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (3, N'A333333', 1, N'Kia', N'Sportage', 2024, 3200.00, N'Disponible', NULL, N'/media/vehiculos/kia-sportage.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (4, N'A444444', 1, N'Hyundai', N'Tucson', 2022, 3000.00, N'Mantenimiento', NULL, N'/media/vehiculos/hyundai-tucson.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (5, N'A555555', 1, N'Nissan', N'X-Trail', 2023, 3100.00, N'Disponible', NULL, N'/media/vehiculos/nissan-xtrail.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (6, N'A666666', 1, N'Toyota', N'Corolla', 2024, 2400.00, N'Disponible', NULL, N'/media/vehiculos/toyota-corolla.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (7, N'A777777', 1, N'Chevrolet', N'Spark', 2022, 1800.00, N'Mantenimiento', '2026-11-30', N'/media/vehiculos/chevrolet-spark.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (8, N'A888888', 1, N'Jeep', N'Wrangler', 2023, 4200.00, N'Disponible', NULL, NULL, 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (9, N'A999999', 1, N'Mazda', N'CX-5', 2024, 3400.00, N'Disponible', NULL, N'/media/vehiculos/mazda-cx-5.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
INSERT INTO dbo.Vehiculos ([Id], [Placa], [CategoriaId], [Marca], [Modelo], [Anio], [PrecioDia], [EstadoOperativo], [MantenimientoHasta], [FotoUrl], [Activo], [FechaCreacion], [Color], [Transmision], [Capacidad], [Observaciones]) VALUES (10, N'A101010', 1, N'Ford', N'Explorer', 2022, 3900.00, N'Disponible', NULL, N'/media/vehiculos/ford-explorer.jpg', 1, '2026-11-22 06:20:31.000', NULL, NULL, NULL, NULL);
SET IDENTITY_INSERT dbo.Vehiculos OFF;
DECLARE @maxid_Vehiculos INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.Vehiculos);
DBCC CHECKIDENT ('dbo.Vehiculos', RESEED, @maxid_Vehiculos);
GO

/* ---------- ParametrosGenerales ---------- */
INSERT INTO dbo.ParametrosGenerales ([Id], [ComisionWalletGo], [NombreComercial], [Rnc], [Telefono], [Correo], [Direccion], [DiasMantenimientoPostDevolucion], [PermitirRetirosWallet], [DiasAvisoVencimiento], [ImpuestoPct], [RetencionPct], [RecargoMoraPct], [RetiroWalletClientePct]) VALUES (1, 70.00, N'AutoGo Rent a Car', N'', N'', N'', N'', 1, 1, 2, 0.00, 0.00, 30.00, 30.00);
GO

/* ---------- ConfiguracionHistorial ---------- */
SET IDENTITY_INSERT dbo.ConfiguracionHistorial ON;
INSERT INTO dbo.ConfiguracionHistorial ([Id], [Fecha], [UsuarioId], [Usuario], [Cambios], [AnteriorJson], [NuevoJson]) VALUES (1, '2026-11-29 03:45:30.000', 1, N'Administrador', N'Configuración institucional actualizada', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":null,"Telefono":null,"Correo":null,"Direccion":null,"DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0.00,"RetencionPct":0.00,"RecargoMoraPct":30.00,"RetiroWalletClientePct":30.00}', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0,"RetencionPct":0,"RecargoMoraPct":30,"RetiroWalletClientePct":30}');
INSERT INTO dbo.ConfiguracionHistorial ([Id], [Fecha], [UsuarioId], [Usuario], [Cambios], [AnteriorJson], [NuevoJson]) VALUES (2, '2026-11-29 03:45:38.000', 1, N'Administrador', N'Configuración institucional actualizada', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0.00,"RetencionPct":0.00,"RecargoMoraPct":30.00,"RetiroWalletClientePct":30.00}', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0,"RetencionPct":0,"RecargoMoraPct":30,"RetiroWalletClientePct":30}');
INSERT INTO dbo.ConfiguracionHistorial ([Id], [Fecha], [UsuarioId], [Usuario], [Cambios], [AnteriorJson], [NuevoJson]) VALUES (3, '2026-11-29 03:45:46.000', 1, N'Administrador', N'Configuración institucional actualizada', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0.00,"RetencionPct":0.00,"RecargoMoraPct":30.00,"RetiroWalletClientePct":30.00}', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0,"RetencionPct":0,"RecargoMoraPct":30,"RetiroWalletClientePct":30}');
INSERT INTO dbo.ConfiguracionHistorial ([Id], [Fecha], [UsuarioId], [Usuario], [Cambios], [AnteriorJson], [NuevoJson]) VALUES (4, '2026-11-29 03:45:54.000', 1, N'Administrador', N'Configuración institucional actualizada', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0.00,"RetencionPct":0.00,"RecargoMoraPct":30.00,"RetiroWalletClientePct":30.00}', N'{"NombreComercial":"AutoGo Rent a Car","Rnc":"","Telefono":"","Correo":"","Direccion":"","DiasMantenimientoPostDevolucion":1,"PermitirRetirosWallet":true,"DiasAvisoVencimiento":2,"ImpuestoPct":0,"RetencionPct":0,"RecargoMoraPct":30,"RetiroWalletClientePct":30}');
SET IDENTITY_INSERT dbo.ConfiguracionHistorial OFF;
DECLARE @maxid_ConfiguracionHistorial INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.ConfiguracionHistorial);
DBCC CHECKIDENT ('dbo.ConfiguracionHistorial', RESEED, @maxid_ConfiguracionHistorial);
GO

/* ---------- Alquileres ---------- */
SET IDENTITY_INSERT dbo.Alquileres ON;
INSERT INTO dbo.Alquileres ([Id], [ClienteId], [VehiculoId], [RegistradoPorUsuarioId], [Canal], [FechaInicio], [FechaFinPactada], [FechaDevolucion], [PrecioDia], [Dias], [MontoBase], [DiasMora], [MontoMora], [Estado], [Observaciones], [FechaCreacion], [FechaActualizacion], [DanosEncontrados]) VALUES (1, 1, 7, NULL, N'Portal', '2026-11-22', '2026-12-06', '2026-11-28', 1800.00, 14, 25200.00, 0, 0.00, N'Completado', NULL, '2026-11-22 06:22:09.000', '2026-11-29 03:51:13.000', 0);
INSERT INTO dbo.Alquileres ([Id], [ClienteId], [VehiculoId], [RegistradoPorUsuarioId], [Canal], [FechaInicio], [FechaFinPactada], [FechaDevolucion], [PrecioDia], [Dias], [MontoBase], [DiasMora], [MontoMora], [Estado], [Observaciones], [FechaCreacion], [FechaActualizacion], [DanosEncontrados]) VALUES (2, 1, 8, 1, N'Mostrador', '2027-01-15', '2027-01-18', NULL, 4200.00, 3, 12600.00, 0, 0.00, N'Activo', NULL, '2026-11-29 03:25:19.000', '2026-11-29 03:47:29.000', 0);
INSERT INTO dbo.Alquileres ([Id], [ClienteId], [VehiculoId], [RegistradoPorUsuarioId], [Canal], [FechaInicio], [FechaFinPactada], [FechaDevolucion], [PrecioDia], [Dias], [MontoBase], [DiasMora], [MontoMora], [Estado], [Observaciones], [FechaCreacion], [FechaActualizacion], [DanosEncontrados]) VALUES (3, 1, 10, 1, N'Mostrador', '2027-03-01', '2027-03-05', NULL, 3900.00, 4, 15600.00, 0, 0.00, N'Activo', NULL, '2026-11-29 03:32:50.000', NULL, 0);
INSERT INTO dbo.Alquileres ([Id], [ClienteId], [VehiculoId], [RegistradoPorUsuarioId], [Canal], [FechaInicio], [FechaFinPactada], [FechaDevolucion], [PrecioDia], [Dias], [MontoBase], [DiasMora], [MontoMora], [Estado], [Observaciones], [FechaCreacion], [FechaActualizacion], [DanosEncontrados]) VALUES (4, 1, 7, 1, N'Mostrador', '2027-05-01', '2027-05-05', NULL, 1800.00, 4, 7200.00, 0, 0.00, N'Cancelado', N'Cancelado', '2026-11-29 03:33:39.000', '2026-11-29 03:48:05.000', 0);
INSERT INTO dbo.Alquileres ([Id], [ClienteId], [VehiculoId], [RegistradoPorUsuarioId], [Canal], [FechaInicio], [FechaFinPactada], [FechaDevolucion], [PrecioDia], [Dias], [MontoBase], [DiasMora], [MontoMora], [Estado], [Observaciones], [FechaCreacion], [FechaActualizacion], [DanosEncontrados]) VALUES (5, 1, 8, 1, N'Mostrador', '2027-06-01', '2027-06-03', NULL, 4200.00, 2, 8400.00, 0, 0.00, N'Activo', NULL, '2026-11-29 03:33:53.000', NULL, 0);
INSERT INTO dbo.Alquileres ([Id], [ClienteId], [VehiculoId], [RegistradoPorUsuarioId], [Canal], [FechaInicio], [FechaFinPactada], [FechaDevolucion], [PrecioDia], [Dias], [MontoBase], [DiasMora], [MontoMora], [Estado], [Observaciones], [FechaCreacion], [FechaActualizacion], [DanosEncontrados]) VALUES (6, 5, 6, NULL, N'Portal', '2026-11-28', '2026-12-01', NULL, 2400.00, 3, 7200.00, 0, 0.00, N'Activo', NULL, '2026-11-29 03:54:19.000', NULL, 0);
SET IDENTITY_INSERT dbo.Alquileres OFF;
DECLARE @maxid_Alquileres INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.Alquileres);
DBCC CHECKIDENT ('dbo.Alquileres', RESEED, @maxid_Alquileres);
GO

/* ---------- Facturas ---------- */
SET IDENTITY_INSERT dbo.Facturas ON;
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (1, 1, N'Alquiler', N'Alquiler Chevrolet Spark (A777777) 22/11/2026-06/12/2026, 14 día(s)', 25200.00, N'Tarjeta', '2026-11-22 06:22:09.000');
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (2, 2, N'Alquiler', N'Alquiler Jeep Wrangler (A888888) 15/01/2027-17/01/2027, 2 día(s)', 8400.00, N'Efectivo', '2026-11-29 03:25:19.000');
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (3, 3, N'Alquiler', N'Alquiler Ford Explorer (A101010) 01/03/2027-05/03/2027, 4 día(s)', 15600.00, N'Tarjeta', '2026-11-29 03:32:50.000');
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (4, 4, N'Alquiler', N'Alquiler Chevrolet Spark (A777777) 01/05/2027-05/05/2027, 4 día(s)', 7200.00, N'Tarjeta', '2026-11-29 03:33:39.000');
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (5, 5, N'Alquiler', N'Alquiler Jeep Wrangler (A888888) 01/06/2027-03/06/2027, 2 día(s)', 8400.00, N'Wallet', '2026-11-29 03:33:53.000');
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (6, 2, N'Ajuste', N'Cargo adicional por modificación del alquiler #2 (3 día(s))', 4200.00, N'Efectivo', '2026-11-29 03:47:29.000');
INSERT INTO dbo.Facturas ([Id], [AlquilerId], [Tipo], [Concepto], [Monto], [MetodoPago], [FechaEmision]) VALUES (7, 6, N'Alquiler', N'Alquiler Toyota Corolla (A666666) 28/11/2026-01/12/2026, 3 día(s)', 7200.00, N'Efectivo', '2026-11-29 03:54:19.000');
SET IDENTITY_INSERT dbo.Facturas OFF;
DECLARE @maxid_Facturas INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.Facturas);
DBCC CHECKIDENT ('dbo.Facturas', RESEED, @maxid_Facturas);
GO

/* ---------- WalletMovimientos ---------- */
SET IDENTITY_INSERT dbo.WalletMovimientos ON;
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (1, 1, N'CREDITO', 1000.00, N'Credito de prueba QA', '2026-11-29 03:32:33.000', NULL);
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (4, 1, N'DEBITO', 1000.00, N'Pago del alquiler #4', '2026-11-29 03:33:39.000', 4);
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (5, 1, N'CREDITO', 50000.00, N'Credito de prueba QA 2', '2026-11-29 03:33:50.000', NULL);
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (6, 1, N'DEBITO', 8400.00, N'Pago del alquiler #5', '2026-11-29 03:33:53.000', 5);
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (7, 1, N'CREDITO', 7200.00, N'Reembolso por cancelación del alquiler #4', '2026-11-29 03:48:05.000', 4);
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (8, 5, N'CREDITO', 2000.00, N'Credito de prueba QA', '2026-11-29 03:54:44.000', NULL);
INSERT INTO dbo.WalletMovimientos ([Id], [ClienteId], [Tipo], [Monto], [Concepto], [Fecha], [AlquilerId]) VALUES (9, 5, N'RETIRO', 2000.00, N'Retiro de saldo Wallet GO', '2026-11-29 03:56:11.000', NULL);
SET IDENTITY_INSERT dbo.WalletMovimientos OFF;
DECLARE @maxid_WalletMovimientos INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.WalletMovimientos);
DBCC CHECKIDENT ('dbo.WalletMovimientos', RESEED, @maxid_WalletMovimientos);
GO

/* ---------- LoginIntentos ---------- */
SET IDENTITY_INSERT dbo.LoginIntentos ON;
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (1, 1, N'admin@autogo.com', 0, NULL, NULL, '2026-11-29 03:21:16.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (2, 1, N'admin@autogo.com', 1, NULL, NULL, '2026-11-29 03:24:18.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (3, 1, N'admin@autogo.com', 1, NULL, NULL, '2026-11-29 03:24:27.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (4, 1, N'admin@autogo.com', 1, NULL, NULL, '2026-11-29 03:24:43.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (5, 1, N'admin@autogo.com', 1, NULL, NULL, '2026-11-29 03:32:50.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (6, 1, N'admin@autogo.com', 1, NULL, NULL, '2026-11-29 03:38:28.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (7, 1, N'admin@autogo.com', 1, NULL, NULL, '2026-11-29 03:56:32.000');
INSERT INTO dbo.LoginIntentos ([Id], [UsuarioId], [Correo], [Exito], [IpAddress], [UserAgent], [FechaUtc]) VALUES (8, 3, N'test.operador@autogo.com', 1, NULL, NULL, '2026-11-29 03:56:51.000');
SET IDENTITY_INSERT dbo.LoginIntentos OFF;
DECLARE @maxid_LoginIntentos INT = (SELECT ISNULL(MAX([Id]),0) FROM dbo.LoginIntentos);
DBCC CHECKIDENT ('dbo.LoginIntentos', RESEED, @maxid_LoginIntentos);
GO

/* ---------- AuditoriaAcciones ---------- */
-- (sin filas)

/* ---------- TokensRecuperacion ---------- */
-- (sin filas)

PRINT N'Datos importados correctamente.';
GO




