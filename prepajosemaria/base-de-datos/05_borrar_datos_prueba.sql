-- ============================================================================
--  05 · BORRAR LOS DATOS DE PRUEBA
--
--  Deja la base limpia para cargar 06_datos_escuela.sql. Borra:
--    · Todas las cuentas de acceso (Authentication) que NO son de administrador.
--    · Todas las personas (alumnos, docentes, tutores, aspirantes) excepto
--      las de los administradores, con sus teléfonos, calificaciones,
--      asistencias, movimientos y documentos.
--    · Grupos, asignaciones, horarios, domicilios, secundarias, salones,
--      bitácora e intentos de inicio de sesión.
--  Conserva: tu cuenta de administrador, los catálogos (géneros, áreas,
--  parentescos…), el plan de estudios con sus materias, el ciclo 2026-2027
--  y sus periodos de evaluación.
--
--  Cómo usarlo: Supabase → SQL Editor → pega todo → Run.
--  Primero puedes ejecutar solo la consulta de "REVISIÓN" para ver qué se queda.
-- ============================================================================

-- REVISIÓN: cuentas de administrador que se conservan (debe salir la tuya).
select u.email, pf.rol
from auth.users u
join public.perfiles pf on pf.id_perfil = u.id
where pf.rol = 'admin';

begin;

-- Personas y cuentas que se conservan: las de los administradores.
create temp table tmp_admin on commit drop as
  select pf.id_perfil, pf.id_persona
  from public.perfiles pf
  where pf.rol = 'admin';

do $$
begin
  if not exists (select 1 from tmp_admin) then
    raise exception 'No hay ninguna cuenta de administrador: no se borra nada para no perder el acceso.';
  end if;
end $$;

-- 1. Cuentas de prueba (con ellas se borran sus perfiles).
delete from auth.users u
where u.id not in (select id_perfil from tmp_admin);

-- 2. Aspirantes, expedientes y personas de prueba. Al borrar la persona se borran
--    en cascada su alumno, docente o tutor, teléfonos, inscripciones a grupos,
--    calificaciones, asistencias y movimientos.
delete from public.aspirantes;
delete from public.documentos where id_persona not in (select id_persona from tmp_admin);
delete from public.personas  where id_persona not in (select id_persona from tmp_admin);

-- 3. Estructura escolar de prueba (con los grupos se van asignaciones y horarios).
delete from public.grupos;
delete from public.ciclos_escolares where nombre <> '2026-2027';

-- 4. Catálogos que llenó la captura de prueba.
delete from public.direcciones d
where not exists (select 1 from public.personas p where p.id_direccion = d.id_direccion);
delete from public.escuelas_secundaria;
delete from public.colonias c
where not exists (select 1 from public.direcciones d where d.id_colonia = c.id_colonia);
delete from public.municipios m
where not exists (select 1 from public.colonias c where c.id_municipio = m.id_municipio);
delete from public.estados e
where not exists (select 1 from public.municipios m where m.id_estado = e.id_estado);
delete from public.aulas;

-- 5. Registros del sistema.
delete from public.bitacora;
delete from public.intentos_inicio_sesion;
alter sequence public.aspirantes_folio_seq restart with 1;

commit;

-- COMPROBACIÓN: todo en 0 menos administradores.
select (select count(*) from public.perfiles where rol = 'admin') as administradores,
       (select count(*) from auth.users)                           as cuentas,
       (select count(*) from public.alumnos)                       as alumnos,
       (select count(*) from public.docentes)                      as docentes,
       (select count(*) from public.grupos)                        as grupos,
       (select count(*) from public.aspirantes)                    as aspirantes;
