# ISSEF + HashiCorp Vault: gestión centralizada de secretos

Caso aplicativo del **Grupo 3**, Unidad IV de *Mantenimiento de Software* (UNAS–FIIS, 2026-II):
**Seguridad en el despliegue (DevSecOps) y gestión centralizada de secretos**.

**Problema.** El historial de Git de ISSEF (backend ASP.NET Core + PostgreSQL) todavía guarda
cadenas de conexión con contraseña y API keys de servicios de IA que alguna vez se escribieron en
`appsettings.json` (CWE-798: credenciales en el código). Un archivo limpio hoy no borra lo que ya se subió.

**Solución.** ISSEF deja de leer secretos de archivos. Al arrancar, se identifica ante **HashiCorp Vault**
con **AppRole** y recibe solo lo que su política permite:

| Secreto | Dónde estaba | Dónde está ahora |
|---|---|---|
| Contraseña de PostgreSQL | `appsettings.json` / user-secrets | Vault **la genera y la rota** (rol estático); ISSEF la vuelve a pedir cada 15 s |
| Cadena de conexión (sin contraseña) y `Jwt:Key` | `appsettings.json` / user-secrets | KV v2 `secret/issef/app`, con versiones y rollback |
| API keys (Groq, Gemini, OpenAI, SMTP) | historial de Git | KV v2 `secret/issef/app` (se cargan con `vault kv patch`) |
| Acceso de analistas a la BD | usuario compartido | **Secretos dinámicos**: usuario temporal de 5 min, de solo lectura y revocable |

## Arquitectura

```mermaid
flowchart LR
    subgraph Host["PC del equipo"]
        ISSEF["ISSEF backend<br/>ASP.NET Core (.NET 10)"]
    end
    subgraph Docker["docker compose"]
        V["HashiCorp Vault<br/>KV v2 · Database · AppRole · Userpass"]
        A[("audit.log")]
        PG[("PostgreSQL 16<br/>BD issef")]
    end
    Op["Operador DevSecOps"] -- "userpass: rota y revoca" --> V
    An["Analista"] -- "userpass: pide credencial temporal" --> V
    ISSEF -- "1. AppRole login (role_id + secret_id)" --> V
    V -- "2. KV: Jwt:Key, conexión, API keys" --> ISSEF
    V -- "3. contraseña vigente de issef_app" --> ISSEF
    ISSEF -- "4. conexión con la contraseña que dio Vault" --> PG
    V -- "crea, rota y borra usuarios (vault_admin)" --> PG
    V --> A
```

**Políticas (mínimo privilegio):**

| Identidad | Método | Puede | No puede |
|---|---|---|---|
| `issef-api` (la app) | AppRole | leer `secret/issef/app` y su credencial de BD | escribir secretos, rotar, ver otros sistemas |
| `operador` | userpass | editar secretos de ISSEF, rotar la BD, revocar credenciales, rollback | cambiar políticas, auditoría o métodos de login |
| `analista` | userpass | pedir un usuario de BD temporal de solo lectura | leer la tabla de usuarios (`AspNetUsers`), escribir |
| `vault_admin` (en PostgreSQL) | — | crear, rotar y borrar los roles que administra Vault | no es superusuario; su contraseña solo la conoce Vault (`rotate-root`) |

## Requisitos

- Docker Desktop.
- .NET 10 SDK y una copia local de ISSEF (`Framework`) que ya compile.
- Para el escaneo de secretos no hace falta instalar nada: Gitleaks corre en Docker.

## Paso a paso

### 1. Levantar Vault y PostgreSQL
```bash
docker compose up -d --build
docker compose exec vault sh /scripts/00-init-unseal.sh   # inicializa (1.ª vez) y desbloquea con 2 de 3 llaves
docker compose exec vault sh /scripts/01-configurar.sh    # auditoría, políticas, KV, BD, AppRole, usuarios
```
Vault queda en http://localhost:8200 (interfaz web incluida) y PostgreSQL en `127.0.0.1:55433`.

> Cada vez que se reinicia el contenedor, Vault arranca **sellado**: vuelve a ejecutar `00-init-unseal.sh`.

### 2. Aplicar el cambio en ISSEF (en una rama, sin tocar `main`)
Desde la carpeta raíz del repositorio de ISSEF (`Framework`):
```bash
git checkout -b feature/vault-secretos
# copia la carpeta Vault al proyecto (en PowerShell: Copy-Item -Recurse)
cp -r <ruta-de-este-repo>/issef-integration/Framework/Services/Vault Framework/Services/
git apply <ruta-de-este-repo>/issef-integration/issef-vault.patch
```
El parche cambia `Program.cs` (unas 15 líneas) y agrega la sección `"Vault"` a `appsettings.json`
con `"Enabled": false`. **Con Vault apagado, ISSEF se comporta igual que antes.**
No se agrega ningún paquete NuGet: el cliente de Vault usa `HttpClient`.

### 3. Darle a ISSEF su identidad AppRole
```bash
docker compose exec vault sh /scripts/02-credenciales-app.sh
```
El script imprime tres comandos `dotnet user-secrets set ...`. Ejecútalos dentro de `Framework/Framework`.
El `secret_id` queda en los user-secrets de Windows, **fuera del repositorio**, y vence en 24 h
(vuelve a ejecutar el script para obtener uno nuevo).

### 4. Arrancar ISSEF
```bash
dotnet run --project Framework
```
En la consola debe aparecer `[Vault] Secretos cargados desde http://localhost:8200`.
EF Core crea las tablas en la BD `issef` y ya no existe ninguna contraseña en los archivos.
Luego, **una sola vez**, da permisos de lectura a los analistas:
```bash
docker compose exec postgres psql -U postgres -d issef -f /sql/05-permisos-lectura.sql
```

### 5. (Opcional) Cargar las API keys reales
La forma más cómoda es la interfaz web: entra a http://localhost:8200 con el método **Username**,
usuario `operador` (su contraseña aparece con
`docker compose exec vault sh -c 'cat /vault/keys/usuarios.txt'`), abre `secret/issef/app`,
pulsa **Create new version** y agrega por ejemplo `Groq:ApiKey`. ISSEF toma el valor en menos de 30 s.

## Demos para el video

| # | Comando | Qué muestra |
|---|---|---|
| 0 | Gitleaks sobre el repositorio de ISSEF (ver abajo) | **El problema**: secretos en el historial de Git |
| 1 | `docker compose exec vault sh /scripts/demo-1-minimo-privilegio.sh` | La app solo lee lo suyo; todo lo demás, `permission denied` |
| 2 | `docker compose exec vault sh /scripts/demo-2-rotacion-bd.sh` | Rotación de la contraseña de la BD: la vieja deja de servir e ISSEF sigue funcionando |
| 3 | `docker compose exec vault sh /scripts/demo-3-secreto-dinamico.sh` | Usuario temporal de solo lectura, bloqueado en `AspNetUsers`, revocado ante un "incidente" |
| 4 | `docker compose exec vault sh /scripts/demo-4-auditoria.sh` | Quién hizo qué y cuándo; las contraseñas aparecen como HMAC, nunca en claro |
| 5 | `docker compose exec vault sh /scripts/demo-5-versiones.sh` | Versionado y **rollback de un secreto** sin redesplegar |

Durante la demo 2, deja ISSEF abierto y usa el sistema antes y después de la rotación.

### Escaneo de secretos con Gitleaks
Sobre el repositorio de ISSEF (todo el historial). `--redact` oculta los valores para poder mostrarlo en pantalla.
En PowerShell:
```powershell
docker run --rm -v "C:\Users\<usuario>\source\repos\Framework:/repo" --entrypoint sh zricethezav/gitleaks:latest `
  -c "git config --global --add safe.directory '*' && gitleaks detect --source /repo --redact -v"
```
Sobre **este** repositorio no debe encontrar nada: es la evidencia de que la solución no introduce secretos.
Además, `.github/workflows/gitleaks.yml` repite el escaneo en cada push de GitHub y falla el pipeline si aparece una credencial.

## Apagar y limpiar
```bash
docker compose down        # detiene y conserva los datos (luego hay que volver a desbloquear Vault)
docker compose down -v     # borra TODO: Vault, llaves, auditoría y la BD de prueba
```

## Limitaciones del laboratorio (para la discusión)

- **Sin TLS** entre ISSEF, Vault y PostgreSQL. En producción: `tls_cert_file` en Vault y `sslmode=verify-full`.
- **Llaves de desbloqueo y token raíz en un volumen del mismo servidor.** En producción se reparten entre custodios
  o se usa *auto-unseal* con un KMS (AWS KMS, Azure Key Vault), y el token raíz se revoca tras la configuración.
- **El "secreto cero"**: alguien debe entregarle el `secret_id` a la app. Aquí se usa user-secrets; en producción,
  *response wrapping*, la identidad de la plataforma (Kubernetes, AWS IAM, Azure Managed Identity) o Vault Agent.
- **Ventana de rotación**: tras rotar, las conexiones nuevas pueden fallar hasta 15 s, hasta que ISSEF pida la
  contraseña nueva. Las que ya estaban abiertas siguen funcionando.
- **El frontend Angular** aún tiene un campo `geminiApiKey`. Una clave en el navegador siempre es pública:
  la llamada a Gemini debe pasar por el backend, que sí lee la clave de Vault.
- **Rotar las claves que ya se filtraron** (OpenAI, Groq, Gemini, BD en la nube, SMTP) es obligatorio
  aunque se adopte Vault: Vault protege los secretos de ahora en adelante, no los que ya están en el historial.
