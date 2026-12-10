# Politica del operador DevSecOps (responsable del despliegue).
# Administra los secretos de ISSEF y sus rotaciones, pero NO puede tocar politicas,
# metodos de autenticacion ni dispositivos de auditoria (eso queda para el administrador de Vault).

path "secret/data/issef/*" {
  capabilities = ["create", "read", "update", "patch"]
}

# Navegar desde la interfaz web (solo ve nombres de carpetas, no valores)
path "secret/metadata/" {
  capabilities = ["list"]
}

path "secret/metadata/issef/*" {
  capabilities = ["read", "list"]
}

# Ver versiones anteriores y revertir (rollback de un secreto)
path "secret/undelete/issef/*" {
  capabilities = ["update"]
}

# Forzar la rotacion de la contraseña de la BD de ISSEF
path "database/rotate-role/issef-app" {
  capabilities = ["update"]
}

path "database/static-creds/issef-app" {
  capabilities = ["read"]
}

# Revocar credenciales dinamicas (incidente: credencial comprometida)
path "sys/leases/revoke-prefix/database/creds/issef-lectura" {
  capabilities = ["update", "sudo"]
}

path "sys/leases/lookup/database/creds/issef-lectura/*" {
  capabilities = ["list", "sudo"]
}

path "sys/leases/lookup" {
  capabilities = ["update"]
}

path "sys/leases/revoke" {
  capabilities = ["update"]
}

# Generar un nuevo secret_id para la app (rotacion de la credencial de la propia app)
path "auth/approle/role/issef-api/secret-id" {
  capabilities = ["update"]
}
