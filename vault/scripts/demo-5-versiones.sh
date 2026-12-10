#!/bin/sh
# DEMO 5 - Versionado y rollback de un secreto (por ejemplo, una API key cambiada por error).
. /scripts/_comun.sh
login_usuario operador

ver() { vault kv get -format=json secret/issef/app | jq -r '"    version \(.data.metadata.version): Demo:Version = \(.data.data["Demo:Version"] // "(no existe)")"'; }

titulo "Estado actual"; ver
titulo "Se publica una nueva configuracion (v2 de la API key de prueba)"
vault kv patch secret/issef/app "Demo:Version=api-key-v2" >/dev/null; ver
titulo "Se publica otra, pero resulta erronea"
vault kv patch secret/issef/app "Demo:Version=api-key-ERRONEA" >/dev/null; ver
ANTERIOR=$(( $(vault kv metadata get -format=json secret/issef/app | jq .data.current_version) - 1 ))
titulo "Rollback del secreto a la version $ANTERIOR"
vault kv rollback -version="$ANTERIOR" secret/issef/app >/dev/null; ver
echo
echo "    ISSEF toma el valor corregido en su siguiente recarga (30 s), sin redeploy."
