using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Framework.Services.Vault;

/// <summary>
/// Cliente mínimo de la API HTTP de HashiCorp Vault (sin paquetes externos).
/// Inicia sesión con AppRole, guarda el token solo en memoria y, si Vault responde 403
/// (token vencido o revocado), vuelve a iniciar sesión una vez antes de fallar.
/// </summary>
public sealed class VaultHttpClient : IDisposable
{
    private readonly VaultOptions _options;
    private readonly HttpClient _http;
    private readonly SemaphoreSlim _loginLock = new(1, 1);
    private string? _token;
    private DateTimeOffset _tokenRenewAt = DateTimeOffset.MinValue;

    public VaultHttpClient(VaultOptions options)
    {
        if (string.IsNullOrWhiteSpace(options.RoleId) || string.IsNullOrWhiteSpace(options.SecretId))
        {
            throw new InvalidOperationException(
                "Vault:Enabled es true pero faltan Vault:RoleId o Vault:SecretId. " +
                "Configúralos con 'dotnet user-secrets' o con variables de entorno (Vault__RoleId, Vault__SecretId).");
        }

        _options = options;
        _http = new HttpClient
        {
            BaseAddress = new Uri(options.Address.TrimEnd('/') + "/"),
            Timeout = TimeSpan.FromSeconds(10)
        };
    }

    /// <summary>Lee el secreto KV v2 de la aplicación (claves con formato de configuración, ej. "Jwt:Key").</summary>
    public async Task<Dictionary<string, string?>> ReadKvAsync(CancellationToken ct = default)
    {
        var json = await GetAsync($"v1/{_options.KvMount}/data/{_options.KvPath}", ct);
        var values = json?["data"]?["data"]?.AsObject()
            ?? throw new InvalidOperationException($"Vault no devolvió datos en {_options.KvMount}/{_options.KvPath}.");

        var result = new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase);
        foreach (var (key, value) in values)
        {
            result[key] = value is JsonValue v && v.TryGetValue<string>(out var text) ? text : value?.ToJsonString();
        }
        return result;
    }

    /// <summary>Lee la credencial vigente del rol estático de base de datos (Vault la rota periódicamente).</summary>
    public async Task<(string Username, string Password)> ReadDatabaseCredentialsAsync(CancellationToken ct = default)
    {
        var json = await GetAsync($"v1/{_options.DatabaseMount}/static-creds/{_options.DatabaseRole}", ct);
        var username = json?["data"]?["username"]?.GetValue<string>();
        var password = json?["data"]?["password"]?.GetValue<string>();
        if (string.IsNullOrEmpty(username) || string.IsNullOrEmpty(password))
        {
            throw new InvalidOperationException($"Vault no devolvió credenciales para {_options.DatabaseRole}.");
        }
        return (username, password);
    }

    private async Task<JsonNode?> GetAsync(string path, CancellationToken ct)
    {
        for (var attempt = 0; ; attempt++)
        {
            var token = await GetTokenAsync(forceLogin: attempt > 0, ct);
            using var request = new HttpRequestMessage(HttpMethod.Get, path);
            request.Headers.Add("X-Vault-Token", token);
            using var response = await _http.SendAsync(request, ct);

            if (response.StatusCode == HttpStatusCode.Forbidden && attempt == 0)
            {
                continue; // token vencido o revocado: nueva sesión AppRole y un único reintento
            }

            await EnsureSuccessAsync(response, path, ct);
            return JsonNode.Parse(await response.Content.ReadAsStringAsync(ct));
        }
    }

    private async Task<string> GetTokenAsync(bool forceLogin, CancellationToken ct)
    {
        if (!forceLogin && _token is not null && DateTimeOffset.UtcNow < _tokenRenewAt)
        {
            return _token;
        }

        await _loginLock.WaitAsync(ct);
        try
        {
            if (!forceLogin && _token is not null && DateTimeOffset.UtcNow < _tokenRenewAt)
            {
                return _token;
            }

            using var response = await _http.PostAsJsonAsync(
                "v1/auth/approle/login",
                new { role_id = _options.RoleId, secret_id = _options.SecretId },
                ct);
            await EnsureSuccessAsync(response, "auth/approle/login", ct);

            var json = JsonNode.Parse(await response.Content.ReadAsStringAsync(ct));
            _token = json?["auth"]?["client_token"]?.GetValue<string>()
                ?? throw new InvalidOperationException("Vault no devolvió un token de AppRole.");
            var leaseSeconds = json?["auth"]?["lease_duration"]?.GetValue<int>() ?? 3600;
            // Se renueva al 80 % de la vida del token para no usar nunca uno vencido.
            _tokenRenewAt = DateTimeOffset.UtcNow.AddSeconds(leaseSeconds * 0.8);
            return _token;
        }
        finally
        {
            _loginLock.Release();
        }
    }

    private static async Task EnsureSuccessAsync(HttpResponseMessage response, string path, CancellationToken ct)
    {
        if (response.IsSuccessStatusCode)
        {
            return;
        }

        // Solo se informa el mensaje de Vault; nunca el token ni el secret_id.
        string detail;
        try
        {
            var body = JsonNode.Parse(await response.Content.ReadAsStringAsync(ct));
            detail = string.Join("; ", body?["errors"]?.AsArray().Select(e => e?.ToString()) ?? Enumerable.Empty<string?>());
        }
        catch (JsonException)
        {
            detail = response.ReasonPhrase ?? "";
        }

        throw new InvalidOperationException($"Vault respondió {(int)response.StatusCode} en '{path}': {detail}");
    }

    public void Dispose()
    {
        _http.Dispose();
        _loginLock.Dispose();
    }
}
