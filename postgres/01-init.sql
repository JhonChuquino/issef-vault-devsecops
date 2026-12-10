-- Se ejecuta una sola vez, cuando el volumen de PostgreSQL esta vacio.
-- Crea los roles que Vault va a administrar. Ninguno queda con una contraseña conocida:
--   vault_admin  -> contraseña de arranque de un solo uso; Vault la rota con rotate-root (script 01).
--   issef_app    -> sin contraseña; Vault le asigna una al crear el rol estatico (static role).
--   issef_lectura-> rol de grupo sin LOGIN; Vault crea usuarios temporales dentro de el (dynamic role).

-- Cuenta tecnica de Vault: puede crear roles, pero NO es superusuario (minimo privilegio).
CREATE ROLE vault_admin WITH LOGIN CREATEROLE PASSWORD 'vault-bootstrap-un-solo-uso'; -- gitleaks:allow

-- Usuario con el que se conecta ISSEF. Dueño de su base para que EF Core aplique las migraciones.
CREATE ROLE issef_app WITH LOGIN;
GRANT issef_app TO vault_admin WITH ADMIN OPTION;   -- PG16: necesario para que Vault rote su contraseña

-- Grupo de solo lectura para analistas / reportes.
CREATE ROLE issef_lectura NOLOGIN;
GRANT issef_lectura TO vault_admin WITH ADMIN OPTION;

CREATE DATABASE issef OWNER issef_app;
REVOKE ALL ON DATABASE issef FROM PUBLIC;
GRANT CONNECT ON DATABASE issef TO issef_lectura;
GRANT CONNECT ON DATABASE issef TO vault_admin;
