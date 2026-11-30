using System.Text.Json;
using System.Linq;
using AutoGo.Application.Abstractions;
using AutoGo.Application.Common;
using AutoGo.Application.Dtos;
using AutoGo.Domain.Entities;

namespace AutoGo.Application.Services;

public interface ICategoriaService
{
    Task<IReadOnlyList<CategoriaDto>> ListarAsync(CancellationToken ct = default);
    Task<CategoriaDto> CrearAsync(string nombre, CancellationToken ct = default);
    Task<CategoriaDto> ActualizarAsync(int id, string nombre, CancellationToken ct = default);
    Task DesactivarAsync(int id, CancellationToken ct = default);
}

public sealed class CategoriaService(ICategoriaRepository categorias) : ICategoriaService
{
    public async Task<IReadOnlyList<CategoriaDto>> ListarAsync(CancellationToken ct = default) =>
        (await categorias.ListarAsync(ct)).Select(c => c.ToDto()).ToList();

    public async Task<CategoriaDto> CrearAsync(string nombre, CancellationToken ct = default)
    {
        var categoria = Categoria.Crear(nombre);
        var id = await categorias.CrearAsync(categoria, ct);
        return (await categorias.ObtenerPorIdAsync(id, ct) ?? throw new NotFoundException("Categoría", id)).ToDto();
    }

    public async Task<CategoriaDto> ActualizarAsync(int id, string nombre, CancellationToken ct = default)
    {
        var categoria = await categorias.ObtenerPorIdAsync(id, ct) ?? throw new NotFoundException("Categoría", id);
        categoria.Renombrar(nombre);
        await categorias.ActualizarAsync(categoria, ct);
        return categoria.ToDto();
    }

    public async Task DesactivarAsync(int id, CancellationToken ct = default)
    {
        var categoria = await categorias.ObtenerPorIdAsync(id, ct) ?? throw new NotFoundException("Categoría", id);
        await categorias.DesactivarAsync(categoria.Id, ct);
    }
}

public interface IParametrosService
{
    Task<ParametrosGenerales> ObtenerAsync(CancellationToken ct = default);
    Task<ParametrosGenerales> ActualizarComisionWalletGoAsync(decimal comisionWalletGo, CancellationToken ct = default);
}

public sealed class ParametrosService(IParametrosRepository parametros) : IParametrosService
{
    public Task<ParametrosGenerales> ObtenerAsync(CancellationToken ct = default) => parametros.ObtenerAsync(ct);

    public async Task<ParametrosGenerales> ActualizarComisionWalletGoAsync(decimal comisionWalletGo, CancellationToken ct = default)
    {
        if (comisionWalletGo < 0 || comisionWalletGo > 100)
            throw new Domain.Common.DomainException(Domain.Common.CodigosError.DatoInvalido, "La comisión Wallet GO debe estar entre 0 y 100.");
        await parametros.ActualizarComisionWalletGoAsync(comisionWalletGo, ct);
        return await parametros.ObtenerAsync(ct);
    }
}

public interface IConfiguracionService
{
    Task<ConfiguracionDto> ObtenerAsync(CancellationToken ct = default);
    Task<ConfiguracionDto> ActualizarAsync(ConfiguracionInput input, CancellationToken ct = default);
    Task<IReadOnlyList<HistorialConfiguracionDto>> HistorialAsync(CancellationToken ct = default);
}

public sealed class ConfiguracionService(IParametrosRepository parametros, ICurrentUser actual) : IConfiguracionService
{
    private static readonly JsonSerializerOptions JsonCamelCase = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

    public async Task<ConfiguracionDto> ObtenerAsync(CancellationToken ct = default) => (await parametros.ObtenerAsync(ct)).ToConfiguracionDto();

    public async Task<ConfiguracionDto> ActualizarAsync(ConfiguracionInput input, CancellationToken ct = default)
    {
        foreach (var pct in new[] { input.ImpuestoPct, input.RetencionPct, input.RecargoMoraPct, input.RetiroWalletClientePct })
            if (pct < 0 || pct > 100)
                throw new Domain.Common.DomainException(Domain.Common.CodigosError.DatoInvalido, "Los porcentajes deben estar entre 0 y 100.");

        var anterior = (await parametros.ObtenerAsync(ct)).ToConfiguracionDto();
        var anteriorJson = JsonSerializer.Serialize(anterior, JsonCamelCase);
        var nuevoJson = JsonSerializer.Serialize(input, JsonCamelCase);

        var cambios = new List<string>();
        void Comparar(string campo, object? antes, object? despues)
        {
            if (!Equals(antes, despues)) cambios.Add(campo);
        }
        Comparar("nombreComercial", anterior.NombreComercial, input.NombreComercial);
        Comparar("rnc", anterior.Rnc, input.Rnc);
        Comparar("telefono", anterior.Telefono, input.Telefono);
        Comparar("correo", anterior.Correo, input.Correo);
        Comparar("direccion", anterior.Direccion, input.Direccion);
        Comparar("diasMantenimientoPostDevolucion", anterior.DiasMantenimientoPostDevolucion, input.DiasMantenimientoPostDevolucion);
        Comparar("permitirRetirosWallet", anterior.PermitirRetirosWallet, input.PermitirRetirosWallet);
        Comparar("diasAvisoVencimiento", anterior.DiasAvisoVencimiento, input.DiasAvisoVencimiento);
        Comparar("impuestoPct", anterior.ImpuestoPct, input.ImpuestoPct);
        Comparar("retencionPct", anterior.RetencionPct, input.RetencionPct);
        Comparar("recargoMoraPct", anterior.RecargoMoraPct, input.RecargoMoraPct);
        Comparar("retiroWalletClientePct", anterior.RetiroWalletClientePct, input.RetiroWalletClientePct);

        // Si se tocó algún parámetro de un grupo, se informan todos los del grupo (no solo el que cambió),
        // para que el historial muestre cómo quedó el conjunto completo tras guardar ese formulario.
        void CompletarGrupo(params string[] grupo)
        {
            if (cambios.Any(grupo.Contains))
                foreach (var campo in grupo)
                    if (!cambios.Contains(campo)) cambios.Add(campo);
        }
        CompletarGrupo("impuestoPct", "retencionPct", "recargoMoraPct");
        CompletarGrupo("retiroWalletClientePct", "permitirRetirosWallet");

        var cambiosJson = JsonSerializer.Serialize(cambios);
        var usuarioId = actual.UsuarioId ?? 0;
        var nombre = actual.Nombre ?? $"Usuario #{usuarioId}";
        var usuario = actual.Correo != null
            ? $"{actual.Correo} - {nombre}{(actual.Rol != null ? $" ({actual.Rol})" : "")}"
            : $"{nombre}{(actual.Rol != null ? $" ({actual.Rol})" : "")}";

        await parametros.ActualizarConfiguracionAsync(input, usuarioId, usuario, cambiosJson,
            anteriorJson, nuevoJson, ct);

        return (await parametros.ObtenerAsync(ct)).ToConfiguracionDto();
    }

    public async Task<IReadOnlyList<HistorialConfiguracionDto>> HistorialAsync(CancellationToken ct = default) =>
        (await parametros.ObtenerHistorialAsync(ct))
        .Select(h => new HistorialConfiguracionDto(h.Id, h.Fecha, h.Usuario, h.Cambios, h.AnteriorJson, h.NuevoJson))
        .ToList();
}

public interface IDashboardService
{
    Task<DashboardDto> ObtenerAsync(CancellationToken ct = default);
}

public sealed class DashboardService(IDashboardRepository dashboard, IVehiculoRepository vehiculos, IClock clock)
    : IDashboardService
{
    public async Task<DashboardDto> ObtenerAsync(CancellationToken ct = default)
    {
        var hoy = clock.Hoy;
        var primerDia = new DateOnly(hoy.Year, hoy.Month, 1);
        var resumen = await dashboard.ObtenerResumenAsync(hoy, clock.InicioDelDiaUtc(primerDia),
            clock.InicioDelDiaUtc(primerDia.AddMonths(1)), ct);

        // El estado visible del vehículo es una regla de dominio: se calcula aquí, no en SQL.
        var estados = (await vehiculos.ListarAsync(hoy, null, null, false, ct))
            .GroupBy(v => v.EstadoActual(hoy))
            .ToDictionary(g => g.Key, g => g.Count());
        int Contar(Domain.Enums.EstadoVehiculo e) => estados.GetValueOrDefault(e);

        return new DashboardDto(
            resumen.TotalClientes,
            estados.Values.Sum(),
            Contar(Domain.Enums.EstadoVehiculo.Disponible),
            Contar(Domain.Enums.EstadoVehiculo.Alquilado),
            Contar(Domain.Enums.EstadoVehiculo.Mantenimiento),
            Contar(Domain.Enums.EstadoVehiculo.FueraDeServicio),
            resumen.AlquileresActivos,
            resumen.AlquileresVencidos,
            resumen.PendientesDevolucion,
            resumen.IngresosTotales,
            resumen.IngresosMes);
    }
}
