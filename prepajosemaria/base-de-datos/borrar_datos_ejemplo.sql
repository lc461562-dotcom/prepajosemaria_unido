-- ============================================================================
--  Borrar los datos de ejemplo
--
--  Elimina solo lo que creó 03_datos_ejemplo.sql: las personas con correo
--  @demo.local (alumnos, docentes y tutores), sus horarios, calificaciones y
--  asistencias, y el grupo 1° A si quedó vacío.
--  El catálogo real (materias, ciclo, periodos) no se toca.
-- ============================================================================

begin;

create temp table tmp_demo_personas on commit drop as
  select id from public.personas
   where correo like '%@demo.local';

create temp table tmp_demo_docentes on commit drop as
  select persona_id from public.docentes
   where persona_id in (select id from tmp_demo_personas);

create temp table tmp_demo_asignaciones on commit drop as
  select id from public.asignaciones
   where docente_id in (select persona_id from tmp_demo_docentes);

delete from public.horarios
 where asignacion_id in (select id from tmp_demo_asignaciones);

delete from public.asignaciones
 where id in (select id from tmp_demo_asignaciones);

-- Al borrar la persona caen en cascada su alumno, docente o tutor, y con ellos
-- calificaciones, asistencias, teléfonos y vínculos.
delete from public.personas
 where id in (select id from tmp_demo_personas);

delete from public.grupos g
 where g.semestre = 1
   and g.nombre = 'A'
   and not exists (select 1 from public.alumno_grupo ag where ag.grupo_id = g.id);

delete from public.direcciones d
 where not exists (select 1 from public.personas p where p.direccion_id = d.id);

commit;

-- Debe devolver 0.
select count(*) as alumnos_demo
from public.alumnos
where matricula in ('26-0001', '26-0002', '26-0003');
