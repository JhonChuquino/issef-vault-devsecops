# Politica del analista de datos / reportes.
# Solo puede pedir credenciales TEMPORALES de solo lectura a la BD (secretos dinamicos).

path "database/creds/issef-lectura" {
  capabilities = ["read"]
}

# Puede renovar un lease si conoce su ID (para extender su sesion sin pedir otra credencial).
path "sys/leases/renew" {
  capabilities = ["update"]
}
