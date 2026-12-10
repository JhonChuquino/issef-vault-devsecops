# Politica de la aplicacion ISSEF (backend ASP.NET).
# Minimo privilegio: solo LEE su propio secreto y su credencial de BD. No puede escribir,
# listar otros secretos, ni ver los de otros sistemas.

path "secret/data/issef/app" {
  capabilities = ["read"]
}

path "database/static-creds/issef-app" {
  capabilities = ["read"]
}
