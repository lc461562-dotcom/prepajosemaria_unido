-- ============================================================================
--  Borrar los datos de ejemplo
--
--  Elimina solo lo que creó 04_datos_ejemplo.sql: las personas con correo
--  @demo.local (alumnos, docentes y tutores), sus horarios, calificaciones y
--  asistencias, y el grupo 1° A si quedó vacío.
--  El catálogo real (materias, ciclo, periodos) no se toca.
-- ============================================================================

begin;

create temp table tmp_demo_personas on commit drop as
  select id_persona from public.personas
   where correo like '%@demo.local';

create temp table tmp_demo_docentes on commit drop as
  select id_docente from public.docentes
   where id_docente in (select id_persona from tmp_demo_personas);

create temp table tmp_demo_asignaciones on commit drop as
  select id_asignacion from public.asignaciones
   where id_docente in (select id_docente from tmp_demo_docentes);

delete from public.horarios
 where id_asignacion in (select id_asignacion from tmp_demo_asignaciones);

delete from public.asignaciones
 where id_asignacion in (select id_asignacion from tmp_demo_asignaciones);

-- Al borrar la persona caen en cascada su alumno, docente o tutor, y con ellos
-- calificaciones, asistencias, teléfonos y vínculos.
delete from public.personas
 where id_persona in (select id_persona from tmp_demo_personas);

delete from public.grupos g
 where g.semestre = 1
   and g.nombre = 'A'
   and not exists (select 1 from public.alumno_grupo ag where ag.id_grupo = g.id_grupo);

delete from public.direcciones d
 where not exists (select 1 from public.personas p where p.id_direccion = d.id_direccion);

commit;

-- Debe devolver 0.
select count(*) as alumnos_demo
from public.alumnos
where matricula in ('26-0001', '26-0002', '26-0003');
