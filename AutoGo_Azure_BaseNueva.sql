/* ============================================================================
   AutoGo - Creación desde cero (Azure SQL Database)
   Base NUEVA y VACÍA. Sin datos de prueba ni migraciones.
   Incluye: tablas, seguridad/auditoría, Wallet GO, procedimientos y
   un único usuario inicial:
       Correo:     admin@autogo.com
       Contraseña: Admin2026  (se obliga a cambiarla en el primer ingreso)

   USO: clic derecho sobre la base > Nueva consulta, pegar y ejecutar UNA vez.
   (No usa USE: en Azure SQL Database no está soportado.)
   Guardar/abrir el archivo como UTF-8.
   ============================================================================ */

SET NOEXEC OFF;
GO
IF OBJECT_ID(N'dbo.Usuarios', N'U') IS NOT NULL OR OBJECT_ID(N'dbo.Vehiculos', N'U') IS NOT NULL
BEGIN
    RAISERROR(N'ABORTADO: esta base ya tiene tablas de AutoGo. No se ejecutó nada.', 16, 1);
    SET NOEXEC ON;
END
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   TABLAS
   ============================================================================ */
CREATE TABLE dbo.Usuarios
(
    Id                        INT           IDENTITY(1,1) NOT NULL,
    Nombre                    NVARCHAR(100) NOT NULL,
    Correo                    NVARCHAR(150) NOT NULL,
    PasswordHash              NVARCHAR(255) NULL,
    Rol                       NVARCHAR(20)  NOT NULL CONSTRAINT DF_Usuarios_Rol DEFAULT (N'Cliente'),
    DebeCambiarPassword       BIT           NOT NULL CONSTRAINT DF_Usuarios_DebeCambiar DEFAULT (0),
    Activo                    BIT           NOT NULL CONSTRAINT DF_Usuarios_Activo DEFAULT (1),
    FechaCreacion             DATETIME2(0)  NOT NULL CONSTRAINT DF_Usuarios_FechaCreacion DEFAULT (SYSUTCDATETIME()),
    UltimoAccesoUtc           DATETIME2(0)  NULL,
    IntentosFallidos          INT           NOT NULL CONSTRAINT DF_Usuarios_IntentosFallidos DEFAULT (0),
    BloqueadoHastaUtc         DATETIME2(0)  NULL,
    FechaUltimoCambioPassword DATETIME2(0)  NULL,
    CONSTRAINT PK_Usuarios PRIMARY KEY (Id),
    CONSTRAINT UQ_Usuarios_Correo UNIQUE (Correo),
    CONSTRAINT CK_Usuarios_Rol CHECK (Rol IN (N'Administrador', N'Operador', N'Cliente'))
);
GO
CREATE NONCLUSTERED INDEX IX_Usuarios_BloqueadoHastaUtc
    ON dbo.Usuarios (BloqueadoHastaUtc) INCLUDE (IntentosFallidos);
GO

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
CREATE UNIQUE INDEX UX_Clientes_UsuarioId ON dbo.Clientes (UsuarioId) WHERE UsuarioId IS NOT NULL;
GO

CREATE TABLE dbo.Categorias
(
    Id     INT          IDENTITY(1,1) NOT NULL,
    Nombre NVARCHAR(50) NOT NULL,
    Activo BIT          NOT NULL CONSTRAINT DF_Categorias_Activo DEFAULT (1),
    CONSTRAINT PK_Categorias PRIMARY KEY (Id),
    CONSTRAINT UQ_Categorias_Nombre UNIQUE (Nombre)
);
GO

CREATE TABLE dbo.ParametrosGenerales
(
    Id                              INT           NOT NULL,
    ComisionWalletGo                DECIMAL(5,2)  NOT NULL CONSTRAINT DF_Parametros_ComisionWalletGo DEFAULT (70.00),
    NombreComercial                 NVARCHAR(200) NOT NULL CONSTRAINT DF_Parametros_NombreComercial DEFAULT (N'AutoGo Rent a Car'),
    Rnc                             NVARCHAR(20)  NULL,
    Telefono                        NVARCHAR(30)  NULL,
    Correo                          NVARCHAR(150) NULL,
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
-- Fila de configuración por defecto (necesaria para que el sistema funcione)
INSERT INTO dbo.ParametrosGenerales (Id, ComisionWalletGo) VALUES (1, 70.00);
GO

CREATE TABLE dbo.ConfiguracionHistorial
(
    Id           INT           IDENTITY(1,1) NOT NULL,
    Fecha        DATETIME2(0)  NOT NULL CONSTRAINT DF_ConfigHist_Fecha DEFAULT (SYSUTCDATETIME()),
    UsuarioId    INT           NOT NULL,
    Usuario      NVARCHAR(200) NOT NULL,
    Cambios      NVARCHAR(500) NOT NULL,
    AnteriorJson NVARCHAR(MAX) NOT NULL,
    NuevoJson    NVARCHAR(MAX) NOT NULL,
    CONSTRAINT PK_ConfiguracionHistorial PRIMARY KEY (Id)
);
GO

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

CREATE TABLE dbo.Alquileres
(
    Id                     INT           IDENTITY(1,1) NOT NULL,
    ClienteId              INT           NOT NULL,
    VehiculoId             INT           NOT NULL,
    RegistradoPorUsuarioId INT           NULL,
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

CREATE TABLE dbo.Facturas
(
    Id           INT           IDENTITY(1,1) NOT NULL,
    AlquilerId   INT           NOT NULL,
    Tipo         NVARCHAR(20)  NOT NULL,
    Concepto     NVARCHAR(200) NOT NULL,
    Monto        DECIMAL(12,2) NOT NULL,
    MetodoPago   NVARCHAR(20)  NULL,
    FechaEmision DATETIME2(0)  NOT NULL CONSTRAINT DF_Facturas_FechaEmision DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT PK_Facturas PRIMARY KEY (Id),
    CONSTRAINT FK_Facturas_Alquileres FOREIGN KEY (AlquilerId) REFERENCES dbo.Alquileres (Id),
    CONSTRAINT CK_Facturas_Tipo CHECK (Tipo IN (N'Alquiler', N'Mora', N'Ajuste')),
    CONSTRAINT CK_Facturas_Metodo CHECK (MetodoPago IS NULL OR MetodoPago IN (N'Efectivo', N'Tarjeta', N'Transferencia', N'Wallet')),
    CONSTRAINT CK_Facturas_Monto CHECK (Monto <> 0 AND (Tipo = N'Ajuste' OR Monto > 0))
);
GO
CREATE INDEX IX_Facturas_Alquiler ON dbo.Facturas (AlquilerId);
GO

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

CREATE TABLE dbo.WalletMovimientos
(
    Id         INT           IDENTITY(1,1) NOT NULL,
    ClienteId  INT           NOT NULL,
    Tipo       NVARCHAR(20)  NOT NULL,
    Monto      DECIMAL(12,2) NOT NULL,
    Concepto   NVARCHAR(200) NOT NULL,
    Fecha      DATETIME2(0)  NOT NULL CONSTRAINT DF_WalletMovimientos_Fecha DEFAULT (SYSUTCDATETIME()),
    AlquilerId INT           NULL,
    CONSTRAINT PK_WalletMovimientos PRIMARY KEY (Id),
    CONSTRAINT FK_WalletMovimientos_Clientes FOREIGN KEY (ClienteId) REFERENCES dbo.Clientes (Id),
    CONSTRAINT FK_WalletMovimientos_Alquileres FOREIGN KEY (AlquilerId) REFERENCES dbo.Alquileres (Id),
    CONSTRAINT CK_WalletMovimientos_Tipo CHECK (Tipo IN (N'CREDITO', N'RETIRO', N'DEBITO')),
    CONSTRAINT CK_WalletMovimientos_Monto CHECK (Monto > 0)
);
GO
CREATE INDEX IX_WalletMovimientos_Cliente ON dbo.WalletMovimientos (ClienteId);
GO

CREATE TABLE dbo.LoginIntentos
(
    Id        INT           IDENTITY(1,1) NOT NULL,
    UsuarioId INT           NULL,
    Correo    NVARCHAR(150) NULL,
    Exito     BIT           NOT NULL,
    IpAddress NVARCHAR(64)  NULL,
    UserAgent NVARCHAR(512) NULL,
    FechaUtc  DATETIME2(0)  NOT NULL CONSTRAINT DF_LoginIntentos_FechaUtc DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT PK_LoginIntentos PRIMARY KEY CLUSTERED (Id)
);
GO
CREATE NONCLUSTERED INDEX IX_LoginIntentos_Usuario_Fecha ON dbo.LoginIntentos (UsuarioId, FechaUtc DESC);
GO

CREATE TABLE dbo.AuditoriaAcciones
(
    Id            INT           IDENTITY(1,1) NOT NULL,
    UsuarioId     INT           NULL,
    UsuarioNombre NVARCHAR(150) NULL,
    Entidad       NVARCHAR(100) NOT NULL,
    EntidadId     INT           NULL,
    Accion        NVARCHAR(50)  NOT NULL,
    Detalle       NVARCHAR(500) NULL,
    AntesJson     NVARCHAR(MAX) NULL,
    DespuesJson   NVARCHAR(MAX) NULL,
    IpAddress     NVARCHAR(64)  NULL,
    FechaUtc      DATETIME2(0)  NOT NULL CONSTRAINT DF_AuditoriaAcciones_FechaUtc DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT PK_AuditoriaAcciones PRIMARY KEY CLUSTERED (Id)
);
GO
CREATE NONCLUSTERED INDEX IX_AuditoriaAcciones_Entidad ON dbo.AuditoriaAcciones (Entidad, EntidadId, FechaUtc DESC);
CREATE NONCLUSTERED INDEX IX_AuditoriaAcciones_Usuario ON dbo.AuditoriaAcciones (UsuarioId, FechaUtc DESC);
GO

PRINT N'Tablas AutoGo creadas.';
GO

/* ============================================================================
   FUNCIÓN
   Errores controlados (THROW): 51000 NO_ENCONTRADO, 51001 CONFLICTO_FECHAS,
   51002 ESTADO_INVALIDO, 51003 TOKEN_INVALIDO
   ============================================================================ */
CREATE OR ALTER FUNCTION dbo.ufn_AlquileresEnConflicto
(
    @VehiculoId        INT,
    @FechaInicio       DATE,
    @FechaFin          DATE,
    @Hoy               DATE,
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
   USUARIOS / AUTENTICACIÓN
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

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_ActualizarBloqueo
    @UsuarioId         INT,
    @IntentosFallidos  INT,
    @BloqueadoHastaUtc DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Usuarios
       SET IntentosFallidos = @IntentosFallidos,
           BloqueadoHastaUtc = @BloqueadoHastaUtc
     WHERE Id = @UsuarioId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Usuario_EstaBloqueado
    @UsuarioId INT,
    @AhoraUtc  DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT CAST(CASE WHEN u.BloqueadoHastaUtc IS NOT NULL AND u.BloqueadoHastaUtc > @AhoraUtc THEN 1 ELSE 0 END AS BIT) AS EstaBloqueado
    FROM dbo.Usuarios u
    WHERE u.Id = @UsuarioId;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Login_RegistrarIntento
    @UsuarioId INT = NULL,
    @Correo    NVARCHAR(150) = NULL,
    @Exito     BIT,
    @IpAddress NVARCHAR(64) = NULL,
    @UserAgent NVARCHAR(512) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.LoginIntentos (UsuarioId, Correo, Exito, IpAddress, UserAgent)
    VALUES (@UsuarioId, @Correo, @Exito, @IpAddress, @UserAgent);
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Auditoria_Registrar
    @UsuarioId     INT = NULL,
    @UsuarioNombre NVARCHAR(150) = NULL,
    @Entidad       NVARCHAR(100),
    @EntidadId     INT = NULL,
    @Accion        NVARCHAR(50),
    @Detalle       NVARCHAR(500) = NULL,
    @AntesJson     NVARCHAR(MAX) = NULL,
    @DespuesJson   NVARCHAR(MAX) = NULL,
    @IpAddress     NVARCHAR(64) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.AuditoriaAcciones
        (UsuarioId, UsuarioNombre, Entidad, EntidadId, Accion, Detalle, AntesJson, DespuesJson, IpAddress)
    VALUES
        (@UsuarioId, @UsuarioNombre, @Entidad, @EntidadId, @Accion, @Detalle, @AntesJson, @DespuesJson, @IpAddress);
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
            THROW 51003, N'El token de recuperación no es válido o ya expiró.', 1;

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
   CATEGORÍAS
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

/* ============================================================================
   PARÁMETROS / CONFIGURACIÓN
   ============================================================================ */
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
   VEHÍCULOS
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
    @Placa         NVARCHAR(10),
    @CategoriaId   INT,
    @Marca         NVARCHAR(50),
    @Modelo        NVARCHAR(50),
    @Anio          SMALLINT,
    @PrecioDia     DECIMAL(10,2),
    @FotoUrl       NVARCHAR(300) = NULL,
    @Color         NVARCHAR(30) = NULL,
    @Transmision   NVARCHAR(20) = NULL,
    @Capacidad     INT = NULL,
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
    @Id            INT,
    @Placa         NVARCHAR(10),
    @CategoriaId   INT,
    @Marca         NVARCHAR(50),
    @Modelo        NVARCHAR(50),
    @Anio          SMALLINT,
    @PrecioDia     DECIMAL(10,2),
    @Color         NVARCHAR(30) = NULL,
    @Transmision   NVARCHAR(20) = NULL,
    @Capacidad     INT = NULL,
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
        THROW 51000, N'Vehículo no encontrado.', 1;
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
        THROW 51000, N'Vehículo no encontrado.', 1;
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
        THROW 51000, N'Vehículo no encontrado.', 1;
END
GO

CREATE OR ALTER PROCEDURE dbo.usp_Vehiculo_Desactivar
    @Id INT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Vehiculos SET Activo = 0 WHERE Id = @Id;
    IF @@ROWCOUNT = 0
        THROW 51000, N'Vehículo no encontrado.', 1;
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

        IF NOT EXISTS (SELECT 1 FROM dbo.Vehiculos WITH (UPDLOCK, HOLDLOCK) WHERE Id = @VehiculoId)
            THROW 51000, N'Vehículo no encontrado.', 1;

        IF EXISTS (SELECT 1 FROM dbo.ufn_AlquileresEnConflicto(@VehiculoId, @FechaInicio, @FechaFinPactada, @Hoy, NULL))
            THROW 51001, N'El vehículo ya está comprometido en ese rango de fechas.', 1;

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
            THROW 51000, N'Vehículo no encontrado.', 1;

        IF EXISTS (SELECT 1 FROM dbo.ufn_AlquileresEnConflicto(@VehiculoId, @FechaInicio, @FechaFinPactada, @Hoy, @Id))
            THROW 51001, N'El vehículo ya está comprometido en ese rango de fechas.', 1;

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
            THROW 51002, N'El alquiler no existe o ya no está activo.', 1;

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
    @Id             INT,
    @Motivo         NVARCHAR(500),
    @MontoReembolso DECIMAL(12,2),
    @ConceptoAjuste NVARCHAR(200) = NULL,
    @MetodoPago     NVARCHAR(20)  = NULL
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
            THROW 51002, N'El alquiler no existe o ya no está activo.', 1;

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
            THROW 51002, N'El alquiler no existe o ya no está activo.', 1;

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
    JOIN dbo.Alquileres a   ON a.Id = f.AlquilerId
    JOIN dbo.Clientes   c   ON c.Id = a.ClienteId
    JOIN dbo.Vehiculos  v   ON v.Id = a.VehiculoId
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
    JOIN dbo.Alquileres a   ON a.Id = f.AlquilerId
    JOIN dbo.Clientes   c   ON c.Id = a.ClienteId
    JOIN dbo.Vehiculos  v   ON v.Id = a.VehiculoId
    JOIN dbo.Categorias cat ON cat.Id = v.CategoriaId
    WHERE f.Id = @Id;
END
GO

/* ============================================================================
   DASHBOARD
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_Dashboard_Resumen
    @Hoy       DATE,
    @InicioMes DATETIME2(0),
    @FinMes    DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        (SELECT COUNT(*) FROM dbo.Clientes WHERE Activo = 1)                                       AS TotalClientes,
        (SELECT COUNT(*) FROM dbo.Alquileres WHERE Estado = N'Activo')                             AS AlquileresActivos,
        (SELECT COUNT(*) FROM dbo.Alquileres WHERE Estado = N'Activo' AND FechaFinPactada < @Hoy)  AS AlquileresVencidos,
        (SELECT COUNT(*) FROM dbo.Alquileres WHERE Estado = N'Activo' AND FechaFinPactada <= @Hoy) AS PendientesDevolucion,
        (SELECT COALESCE(SUM(Monto), 0) FROM dbo.Facturas)                                         AS IngresosTotales,
        (SELECT COALESCE(SUM(Monto), 0) FROM dbo.Facturas
          WHERE FechaEmision >= @InicioMes AND FechaEmision < @FinMes)                             AS IngresosMes;
END
GO

/* ============================================================================
   WALLET GO
   ============================================================================ */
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
   ÚNICO DATO INICIAL: administrador para el primer ingreso.
     Correo:     admin@autogo.com
     Contraseña: Admin2026  (el sistema obliga a cambiarla al entrar)
   ============================================================================ */
IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE Correo = N'admin@autogo.com')
    INSERT INTO dbo.Usuarios (Nombre, Correo, PasswordHash, Rol, DebeCambiarPassword)
    VALUES (N'Administrador', N'admin@autogo.com',
            N'$2b$11$6D8YEP9BFUvDys0BP61OTu44wVnC4hnwrMANITSEhRLajWdycbpuS', N'Administrador', 1);
GO

SET NOEXEC OFF;
GO
PRINT N'AutoGo creado correctamente (sin datos de prueba).';
GO
