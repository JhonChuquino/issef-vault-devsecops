#!/bin/sh
# DEMO 4 - Pista de auditoria: quien hizo que, cuando y desde donde.
# Los valores secretos NUNCA aparecen en claro: Vault los guarda como HMAC-SHA256.
. /scripts/_comun.sh
N=${1:-25}

titulo "Ultimas $N operaciones registradas en /vault/logs/audit.log"
tail -n 400 /vault/logs/audit.log \
 | jq -r 'select(.type=="response")
          | [ (.time[11:19]),
              (.auth.display_name // "-"),
              .request.operation,
              .request.path,
              (if .error then "DENEGADO" else "ok" end) ] | @tsv' \
 | grep -v 'sys/internal\|sys/capabilities' | tail -n "$N" \
 | awk -F'\t' 'BEGIN{printf "%-9s %-22s %-7s %-45s %s\n","HORA(UTC)","QUIEN","ACCION","RUTA","RESULTADO"}
               {printf "%-9s %-22s %-7s %-45s %s\n",$1,$2,$3,$4,$5}'

titulo "Ejemplo: asi queda guardada una contraseña en el log (hasheada, no legible)"
grep '"database/static-creds/issef-app"' /vault/logs/audit.log | grep '"response"' | tail -n 1 \
 | jq '{hora: .time, quien: .auth.display_name, ruta: .request.path, password_en_el_log: .response.data.password}'
