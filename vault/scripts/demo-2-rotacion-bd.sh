#!/bin/sh
# DEMO 2 - Rotacion de la contraseña de la BD de ISSEF sin tocar codigo ni reiniciar la app.
. /scripts/_comun.sh
login_usuario operador

probar() {  # probar <usuario> <password> <etiqueta>
  if PGPASSWORD="$2" psql -h "$PG_HOST" -U "$1" -d "$PG_DB" -tAc "select 'conexion ok como ' || current_user" 2>/dev/null; then
    ok "$3"
  else
    falla "$3 -> la contraseña ya no sirve"
  fi
}

titulo "Credencial actual de issef_app (la administra Vault)"
ANTES=$(vault read -format=json database/static-creds/issef-app)
echo "$ANTES" | jq '{usuario: .data.username, password: (.data.password[0:4] + "****"), ultima_rotacion: .data.last_vault_rotation, proxima_en_segundos: .data.ttl}'
CLAVE_VIEJA=$(echo "$ANTES" | jq -r .data.password)
probar issef_app "$CLAVE_VIEJA" "conexion con la contraseña actual"

titulo "El operador fuerza la rotacion (ej. sospecha de filtracion)"
vault write -f database/rotate-role/issef-app >/dev/null
DESPUES=$(vault read -format=json database/static-creds/issef-app)
echo "$DESPUES" | jq '{usuario: .data.username, password: (.data.password[0:4] + "****"), ultima_rotacion: .data.last_vault_rotation}'
CLAVE_NUEVA=$(echo "$DESPUES" | jq -r .data.password)

titulo "Resultado"
probar issef_app "$CLAVE_VIEJA" "contraseña vieja"
probar issef_app "$CLAVE_NUEVA" "contraseña nueva"
echo
echo "    ISMAQ sigue funcionando: vuelve a pedir la contraseña a Vault cada 15 segundos."
