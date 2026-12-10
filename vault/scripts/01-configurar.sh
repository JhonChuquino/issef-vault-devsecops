#!/bin/sh
# Configuracion completa de Vault para ISSEF. Se puede volver a ejecutar sin romper nada.
. /scripts/_comun.sh
usar_token_raiz

titulo "1. Auditoria: todo acceso a Vault queda registrado"
vault audit list 2>/dev/null | grep -q '^file/' \
  || vault audit enable file file_path=/vault/logs/audit.log
ok "audit log en /vault/logs/audit.log"

titulo "2. Politicas de acceso (minimo privilegio)"
for p in issef-api issef-operador issef-analista; do
  vault policy write "$p" "/policies/$p.hcl" >/dev/null && ok "politica $p"
done

titulo "3. Secretos estaticos de ISSEF (KV v2, con versiones)"
vault secrets list | grep -q '^secret/' || vault secrets enable -path=secret -version=2 kv
if ! vault kv get secret/issef/app >/dev/null 2>&1; then
  JWT_KEY=$(head -c 48 /dev/urandom | base64 | tr -d '\n')
  vault kv put secret/issef/app \
    "ConnectionStrings:DefaultConnection=Host=127.0.0.1;Port=55433;Database=issef;Username=issef_app" \
    "Jwt:Key=$JWT_KEY" >/dev/null
  ok "secret/issef/app creado (Jwt:Key aleatoria de 64 caracteres; la conexion NO lleva contraseña)"
else
  ok "secret/issef/app ya existia (no se modifica)"
fi

titulo "4. Motor de base de datos (credenciales generadas por Vault)"
vault secrets list | grep -q '^database/' || vault secrets enable database
if ! vault read database/config/issef-postgres >/dev/null 2>&1; then
  # Contraseña de arranque definida en postgres/01-init.sql. Deja de servir en el rotate-root de abajo.
  BOOTSTRAP_PASS=vault-bootstrap-un-solo-uso # gitleaks:allow
  vault write database/config/issef-postgres \
    plugin_name=postgresql-database-plugin \
    connection_url="postgresql://{{username}}:{{password}}@${PG_HOST}:5432/${PG_DB}?sslmode=disable" \
    username=vault_admin \
    password="$BOOTSTRAP_PASS" \
    password_authentication=scram-sha-256 \
    allowed_roles="issef-app,issef-lectura" >/dev/null
  # La contraseña de arranque deja de servir: a partir de aqui SOLO Vault conoce la de vault_admin.
  vault write -f database/rotate-root/issef-postgres >/dev/null
  ok "conexion creada y contraseña de vault_admin rotada (rotate-root)"
else
  ok "conexion issef-postgres ya existia"
fi

# Rol ESTATICO: el usuario issef_app existe siempre; Vault solo le cambia la contraseña.
vault write database/static-roles/issef-app \
  db_name=issef-postgres username=issef_app rotation_period=24h >/dev/null
ok "rol estatico issef-app (rotacion automatica cada 24h)"

# Rol DINAMICO: cada pedido crea un usuario nuevo que se borra solo al vencer.
vault write database/roles/issef-lectura \
  db_name=issef-postgres \
  creation_statements="CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}' IN ROLE issef_lectura;" \
  revocation_statements="REVOKE issef_lectura FROM \"{{name}}\"; DROP ROLE IF EXISTS \"{{name}}\";" \
  default_ttl=5m max_ttl=1h >/dev/null
ok "rol dinamico issef-lectura (usuarios temporales de 5 minutos)"

titulo "5. AppRole: identidad de la aplicacion ISSEF"
vault auth list | grep -q '^approle/' || vault auth enable approle >/dev/null
vault write auth/approle/role/issef-api \
  token_policies=issef-api token_ttl=1h token_max_ttl=4h \
  secret_id_ttl=24h secret_id_num_uses=0 >/dev/null
ok "rol issef-api (token de 1h, secret_id valido 24h)"

titulo "6. Usuarios humanos (RBAC)"
vault auth list | grep -q '^userpass/' || vault auth enable userpass >/dev/null
touch "$USUARIOS"; chmod 600 "$USUARIOS"
for par in operador:issef-operador analista:issef-analista; do
  u=${par%%:*}; pol=${par#*:}
  if ! grep -q "^$u=" "$USUARIOS"; then
    clave=$(head -c 24 /dev/urandom | base64 | tr -d '/+=\n' | cut -c1-24)
    vault write "auth/userpass/users/$u" password="$clave" token_policies="$pol" token_ttl=30m >/dev/null
    echo "$u=$clave" >> "$USUARIOS"
  fi
  ok "usuario $u -> politica $pol"
done

titulo "Listo. Siguiente paso: sh /scripts/02-credenciales-app.sh"
