#!/bin/sh
# DEMO 3 - Secretos dinamicos: un analista recibe un usuario de BD temporal, de solo lectura,
# y el operador lo revoca al instante ante un incidente.
. /scripts/_comun.sh
login_usuario analista

titulo "El analista pide una credencial (Vault crea el usuario en PostgreSQL en ese momento)"
CRED=$(vault read -format=json database/creds/issef-lectura)
USR=$(echo "$CRED" | jq -r .data.username)
PWD_=$(echo "$CRED" | jq -r .data.password)
echo "$CRED" | jq '{usuario: .data.username, password: "********", vence_en_segundos: .lease_duration, lease_id: .lease_id}'

consultar() { PGPASSWORD="$PWD_" psql -h "$PG_HOST" -U "$USR" -d "$PG_DB" -tAc "$1" 2>&1; }

titulo "Usando la credencial temporal"
consultar "select 'tablas visibles: ' || count(*) from information_schema.tables where table_schema='public' and has_table_privilege(table_schema||'.'||quote_ident(table_name),'SELECT')" \
  && ok "puede leer datos del negocio"
consultar "select rolname, rolvaliduntil from pg_roles where rolname = current_user"
if consultar 'select count(*) from "AspNetUsers"' | grep -q 'permission denied'; then
  falla "leer la tabla de usuarios y contraseñas (AspNetUsers)"
fi
if consultar 'create table prueba(x int)' | grep -qiE 'permission denied|denied'; then
  falla "crear o modificar tablas"
fi

titulo "INCIDENTE: la credencial se filtro. El operador revoca todas las de analistas"
login_usuario operador
vault lease revoke -prefix database/creds/issef-lectura
sleep 1

titulo "La misma credencial, segundos despues"
if consultar "select 1" | grep -q '^1$'; then
  echo "    (todavia responde, reintenta en unos segundos)"
else
  falla "el usuario $USR ya no existe en PostgreSQL"
fi
