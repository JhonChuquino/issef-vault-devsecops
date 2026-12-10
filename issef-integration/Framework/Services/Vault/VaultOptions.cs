namespace Framework.Services.Vault;

/// <summary>
/// Sección "Vault" de la configuración. Ninguno de estos valores es una credencial de negocio:
/// RoleId identifica a la app y SecretId (lo único sensible) se entrega con dotnet user-secrets
/// o con la variable de entorno Vault__SecretId, nunca en appsettings.json ni en un .env.
/// </summary>
public sealed class VaultOptions
{
    public const string SectionName = "Vault";

    /// <summary>false = ISSEF funciona exactamente como antes (appsettings + user-secrets).</summary>
    public bool Enabled { get; set; }

    public string Address { get; set; } = "http://localhost:8200";
    public string RoleId { get; set; } = "";
    public string SecretId { get; set; } = "";

    public string KvMount { get; set; } = "secret";
    public string KvPath { get; set; } = "issef/app";

    public string DatabaseMount { get; set; } = "database";
    public string DatabaseRole { get; set; } = "issef-app";

    /// <summary>Cada cuánto se vuelven a leer los secretos de KV (API keys, etc.).</summary>
    public int ReloadSeconds { get; set; } = 30;

    /// <summary>Cada cuánto se vuelve a pedir la contraseña de la BD (para soportar rotaciones).</summary>
    public int DatabasePasswordRefreshSeconds { get; set; } = 15;
}
