#!/bin/sh
# Funciones compartidas por los scripts. Se ejecutan DENTRO del contenedor de Vault:
#   docker compose exec vault sh /scripts/<script>.sh
set -eu

export VAULT_ADDR="${VAULT_ADDR:-http://127.0.0.1:8200}"
LLAVES=/vault/keys/init.txt
USUARIOS=/vault/keys/usuarios.txt
PG_HOST=postgres
PG_DB=issef

titulo() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()     { printf '\033[1;32m    OK:\033[0m %s\n' "$*"; }
falla()  { printf '\033[1;31m    BLOQUEADO (esperado):\033[0m %s\n' "$*"; }

usar_token_raiz() {
  [ -f "$LLAVES" ] || { echo "Primero ejecuta 00-init-unseal.sh"; exit 1; }
  VAULT_TOKEN=$(grep 'Initial Root Token' "$LLAVES" | awk '{print $NF}')
  export VAULT_TOKEN
}

clave_de() { grep "^$1=" "$USUARIOS" | cut -d= -f2-; }

login_usuario() {   # login_usuario operador|analista  -> exporta VAULT_TOKEN de ese usuario
  VAULT_TOKEN=$(vault login -no-store -token-only -method=userpass \
                username="$1" password="$(clave_de "$1")")
  export VAULT_TOKEN
}
