#!/bin/sh
# Entrega a ISSEF su identidad AppRole: role_id (fijo, no es secreto) + secret_id (secreto, vence en 24h).
# Volver a ejecutarlo genera un secret_id NUEVO (rotacion de la credencial de la propia aplicacion).
. /scripts/_comun.sh
usar_token_raiz

ROLE_ID=$(vault read -field=role_id auth/approle/role/issef-api/role-id)
SECRET_ID=$(vault write -f -field=secret_id auth/approle/role/issef-api/secret-id)

titulo "Credenciales de ISSEF para Vault"
echo "Ejecuta esto en la carpeta del proyecto ISSEF (Framework/Framework). Se guarda con"
echo "dotnet user-secrets, FUERA del repositorio, y no queda en ningun archivo .env:"
echo
echo "  dotnet user-secrets set \"Vault:Enabled\"  \"true\""
echo "  dotnet user-secrets set \"Vault:RoleId\"   \"$ROLE_ID\""
echo "  dotnet user-secrets set \"Vault:SecretId\" \"$SECRET_ID\""
echo
echo "  (y borra de user-secrets la cadena de conexion y Jwt:Key antiguas si las tenias:"
echo "   dotnet user-secrets remove \"ConnectionStrings:DefaultConnection\""
echo "   dotnet user-secrets remove \"Jwt:Key\")"
