-- ============================================================================
--  Permisos de acceso
--
--  Deja los permisos en un estado conocido, sin importar cómo estén ahora.
--  Se puede ejecutar tantas veces como haga falta.
--
--  Resultado esperado:
--    anon          → solo INSERT en aspirantes (el formulario del sitio)
--    authenticated → SELECT/INSERT/UPDATE/DELETE en tablas, SELECT en vistas
--    service_role  → todo (solo se usa en el servidor)
-- ============================================================================

-- 1. Uso del esquema
grant usage on schema public to anon, authenticated;

-- 2. Punto de partida limpio.
--    Si el proyecto traía privilegios heredados (por ejemplo TRUNCATE, que el
--    RLS no protege), aquí se eliminan.
revoke all on all tables    in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

-- 3. Personal con sesión: alumnos, docentes, control escolar.
--    El RLS decide después qué filas ve cada quien.
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on all functions in schema public to authenticated;

-- 4. Visitantes sin sesión: solo enviar el formulario.
--    Sin SELECT, no pueden leer lo que otros enviaron.
grant insert on public.aspirantes to anon;

-- 5. Las vistas son de solo lectura: aunque "all tables" las incluye,
--    no tiene sentido permitir escribir en ellas.
do $$
declare v record;
begin
  for v in select viewname from pg_views where schemaname = 'public'
  loop
    execute format('revoke insert, update, delete on public.%I from authenticated', v.viewname);
    execute format('grant select on public.%I to authenticated', v.viewname);
  end loop;
end $$;

-- 6. Servidor (scripts y Edge Functions): no depende de RLS
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- 7. Mismas reglas para las tablas que se creen en el futuro.
alter default privileges in schema public revoke all on tables    from anon;
alter default privileges in schema public revoke all on sequences from anon;

alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;

alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;

-- ============================================================================
--  Comprobación
-- ============================================================================

-- a) ¿Todas las tablas tienen RLS?
select count(*) filter (where rowsecurity) as tablas_con_rls,
       count(*)                          as tablas_totales
from pg_tables
where schemaname = 'public';

-- b) Detalle de anon: debe aparecer SOLO aspirantes / INSERT.
select table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee = 'anon'
order by table_name, privilege_type;

-- c) Resumen por rol
select grantee,
       string_agg(distinct privilege_type, ', ' order by privilege_type) as privilegios
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('anon', 'authenticated', 'service_role')
group by grantee
order by grantee;
