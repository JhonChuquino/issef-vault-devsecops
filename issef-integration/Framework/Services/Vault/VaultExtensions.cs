using Microsoft.Extensions.Configuration;
using Npgsql;

namespace Framework.Services.Vault;

public static class VaultExtensions
{
    /// <summary>
    /// Si Vault:Enabled es true, agrega Vault como fuente de configuración y devuelve el cliente
    /// (para pedir la contraseña de la BD). Si es false devuelve null y no cambia nada.
    /// </summary>
    public static VaultHttpClient? AddIssefVault(this ConfigurationManager configuration)
    {
        var options = configuration.GetSection(VaultOptions.SectionName).Get<VaultOptions>() ?? new VaultOptions();
        if (!options.Enabled)
        {
            return null;
        }

        var client = new VaultHttpClient(options);
        IConfigurationBuilder builder = configuration;
        builder.Add(new VaultConfigurationSource(client, TimeSpan.FromSeconds(Math.Max(5, options.ReloadSeconds))));
        Console.WriteLine($"[Vault] Secretos cargados desde {options.Address} ({options.KvMount}/{options.KvPath}).");
        return client;
    }

    /// <summary>
    /// La contraseña de PostgreSQL no se escribe en ningún archivo: Npgsql la pide a Vault y la
    /// refresca periódicamente, así una rotación no obliga a reiniciar ISSEF.
    /// </summary>
    public static NpgsqlDataSourceBuilder UseVaultPassword(
        this NpgsqlDataSourceBuilder dataSource, VaultHttpClient vault, IConfiguration configuration)
    {
        var seconds = configuration.GetValue("Vault:DatabasePasswordRefreshSeconds", 15);
        return dataSource.UsePeriodicPasswordProvider(
            async (_, ct) => (await vault.ReadDatabaseCredentialsAsync(ct)).Password,
            successRefreshInterval: TimeSpan.FromSeconds(Math.Max(5, seconds)),
            failureRefreshInterval: TimeSpan.FromSeconds(5));
    }
}
