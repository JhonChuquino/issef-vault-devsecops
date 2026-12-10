-- Ejecutar DESPUES de que ISSEF haya arrancado una vez (EF Core ya creo las tablas):
--   docker compose exec postgres psql -U postgres -d issef -f /sql/05-permisos-lectura.sql
-- Da lectura de todas las tablas al grupo issef_lectura, EXCEPTO las de identidad
-- (usuarios, hashes de contraseña, tokens): minimo privilegio tambien para los analistas.

GRANT USAGE ON SCHEMA public TO issef_lectura;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO issef_lectura;

DO $$
DECLARE t record;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables
           WHERE schemaname = 'public' AND tablename LIKE 'AspNet%'
  LOOP
    EXECUTE format('REVOKE SELECT ON TABLE public.%I FROM issef_lectura', t.tablename);
  END LOOP;
END $$;
