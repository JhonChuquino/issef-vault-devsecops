#!/bin/sh
# Inicializa Vault (solo la primera vez) y lo desbloquea (cada vez que el contenedor reinicia).
# Shamir: 3 llaves, se necesitan 2 para abrir. En produccion cada llave la guarda una persona distinta
# y NUNCA quedan en el mismo servidor; aqui se guardan en un volumen solo por ser laboratorio.
. /scripts/_comun.sh

if ! vault status -format=json 2>/dev/null | grep -q '"initialized": true'; then
  titulo "Inicializando Vault (3 llaves Shamir, umbral 2)"
  vault operator init -key-shares=3 -key-threshold=2 > "$LLAVES"
  chmod 600 "$LLAVES"
  ok "Llaves y token raiz generados en $LLAVES (volumen vault-keys)"
fi

if vault status -format=json 2>/dev/null | grep -q '"sealed": true'; then
  titulo "Desbloqueando Vault con 2 de 3 llaves"
  for i in 1 2; do
    vault operator unseal "$(grep "Unseal Key $i:" "$LLAVES" | awk '{print $NF}')" >/dev/null
  done
fi

vault status | grep -E 'Initialized|Sealed|Total Shares|Threshold|Version'
