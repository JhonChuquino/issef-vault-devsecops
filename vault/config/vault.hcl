# Configuracion del servidor Vault (modo servidor, NO modo dev).
# Los datos se guardan cifrados en disco y Vault arranca SELLADO:
# hay que desbloquearlo con 2 de las 3 llaves Shamir (script 00-init-unseal.sh).

storage "file" {
  path = "/vault/file"
}

listener "tcp" {
  address = "0.0.0.0:8200"
  # Laboratorio local. En produccion: tls_cert_file / tls_key_file (cifrado en transito).
  tls_disable = 1
}

api_addr      = "http://127.0.0.1:8200"
ui            = true
disable_mlock = true
