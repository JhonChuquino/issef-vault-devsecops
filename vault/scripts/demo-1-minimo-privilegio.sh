#!/bin/sh
# DEMO 1 - La aplicacion solo puede leer lo suyo (politica issef-api).
. /scripts/_comun.sh
usar_token_raiz
ROLE_ID=$(vault read -field=role_id auth/approle/role/issef-api/role-id)
SECRET_ID=$(vault write -f -field=secret_id auth/approle/role/issef-api/secret-id)

titulo "ISSEF inicia sesion en Vault con AppRole (role_id + secret_id)"
VAULT_TOKEN=$(vault write -field=token auth/approle/login role_id="$ROLE_ID" secret_id="$SECRET_ID")
export VAULT_TOKEN
vault token lookup -format=json | jq '{display_name: .data.display_name, policies: .data.policies, ttl_segundos: .data.ttl}'

titulo "Lo que SI puede hacer"
vault kv get -format=json secret/issef/app | jq '{claves: (.data.data | keys), version: .data.metadata.version}' \
  && ok "leer secret/issef/app (solo se muestran los nombres, no los valores)"
vault read -format=json database/static-creds/issef-app | jq '{usuario: .data.username, password: "********", rota_en_segundos: .data.ttl}' \
  && ok "leer su credencial de base de datos"

titulo "Lo que NO puede hacer"
vault kv put secret/issef/app hackeo=1        >/dev/null 2>&1 || falla "modificar sus propios secretos"
vault kv get secret/otro-sistema/app           >/dev/null 2>&1 || falla "leer secretos de otro sistema"
vault read database/creds/issef-lectura        >/dev/null 2>&1 || falla "pedir credenciales de analista"
vault write -f database/rotate-role/issef-app  >/dev/null 2>&1 || falla "rotar la contraseña de la BD"
vault policy list                              >/dev/null 2>&1 || falla "ver o cambiar politicas de Vault"
