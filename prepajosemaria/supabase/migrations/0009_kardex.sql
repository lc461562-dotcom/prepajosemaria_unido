-- ============================================================================
--  0009 · Kardex (historial académico por ciclo)
--  Ejecutar después de 0008. Se puede repetir sin problema; no borra datos.
-- ============================================================================
create or replace view public.vista_kardex
with (security_invoker = true) as
select
  cal.alumno_id,
  ce.id        as ciclo_id,
  ce.nombre    as ciclo,
  g.semestre,
  g.nombre     as grupo,
  m.clave,
  m.nombre     as materia,
  round(avg(cal.valor), 1) as promedio,
  count(*)     as evaluaciones
from public.calificaciones cal
join public.asignaciones a on a.id = cal.asignacion_id
join public.grupos g on g.id = a.grupo_id
join public.ciclos_escolares ce on ce.id = g.ciclo_id
join public.materias m on m.id = a.materia_id
group by cal.alumno_id, ce.id, ce.nombre, g.semestre, g.nombre, m.clave, m.nombre;

grant select on public.vista_kardex to authenticated;

select 'vista_kardex existe' as prueba,
       exists (select 1 from pg_views where schemaname = 'public' and viewname = 'vista_kardex') as ok;
