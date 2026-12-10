using Microsoft.Extensions.Configuration;

namespace Framework.Services.Vault;

public sealed class VaultConfigurationSource(VaultHttpClient client, TimeSpan reloadInterval) : IConfigurationSource
{
    public IConfigurationProvider Build(IConfigurationBuilder builder) => new VaultConfigurationProvider(client, reloadInterval);
}

/// <summary>
/// Expone el secreto KV de Vault como una fuente más de IConfiguration (con prioridad sobre
/// appsettings.json y user-secrets). Se recarga periódicamente: si un operador rota una API key
/// en Vault, ISSEF la usa en la siguiente recarga sin redesplegar.
/// Si Vault no responde al arrancar, ISSEF NO arranca (fail-fast): es preferible a correr con secretos viejos o vacíos.
/// </summary>
public sealed class VaultConfigurationProvider(VaultHttpClient client, TimeSpan reloadInterval)
    : ConfigurationProvider, IDisposable
{
    private Timer? _timer;
    private int _reloading;

    public override void Load()
    {
        Data = client.ReadKvAsync().GetAwaiter().GetResult();
        _timer ??= new Timer(_ => Reload(), null, reloadInterval, reloadInterval);
    }

    private void Reload()
    {
        if (Interlocked.Exchange(ref _reloading, 1) == 1)
        {
            return;
        }

        try
        {
            var fresh = client.ReadKvAsync().GetAwaiter().GetResult();
            if (!SameValues(fresh, Data))
            {
                Data = fresh;
                Console.WriteLine($"[Vault] {DateTime.Now:HH:mm:ss} configuración actualizada desde Vault ({fresh.Count} claves).");
                OnReload();
            }
        }
        catch (Exception ex)
        {
            // Si Vault cae un momento se conserva la última configuración válida.
            Console.Error.WriteLine($"[Vault] No se pudo recargar la configuración: {ex.Message}");
        }
        finally
        {
            Interlocked.Exchange(ref _reloading, 0);
        }
    }

    private static bool SameValues(IDictionary<string, string?> a, IDictionary<string, string?> b) =>
        a.Count == b.Count && a.All(kv => b.TryGetValue(kv.Key, out var v) && v == kv.Value);

    public void Dispose() => _timer?.Dispose();
}
