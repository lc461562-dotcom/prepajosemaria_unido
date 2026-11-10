-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  0008 · Correcciones de seguridad e integridad
--
--  Ejecutar DESPUÉS de 0001 … 0007. NO borra datos y se puede ejecutar de
--  nuevo sin duplicar nada.
--
--  Corrige:
--    1. Fuga de datos de docentes: cualquier alumno o tutor con sesión podía leer
--       CURP, fecha de nacimiento, correo, domicilio y teléfonos de TODOS los
--       docentes. Ahora solo se ve nombre, área y correo institucional, por medio
--       de la función public.directorio_docentes().
--    2. Edición de la propia persona (CURP, nombre, domicilio…): el portal es de
--       consulta, así que esa política se elimina.
--    3. El trigger que protege el rol revertía en silencio los cambios hechos desde
--       el SQL Editor (no hay sesión de usuario ahí).
--    4. Un docente solo ve a los alumnos de sus grupos del ciclo ACTIVO.
--    5. Integridad que las llaves foráneas no cubren: la materia debe ser del mismo
--       semestre que el grupo, y las calificaciones y asistencias solo se capturan a
--       alumnos del grupo de la asignación; el docente no puede cambiar a quién
--       pertenece un registro ni falsificar «registrado_por».
--    6. Falta de política de borrado de asistencias (solo administración).
--
--  NO cierra la ejecución de funciones a `anon` a propósito: la política pública de
--  `aspirantes` llama a es_administrativo(), y quitarle ese permiso rompería el
--  formulario «Apartar lugar».
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. DIRECTORIO DE DOCENTES (solo nombre, área y correo institucional)
--    security definer: lee `personas` aunque el alumno no tenga permiso sobre la
--    fila. Solo responde a cuentas con perfil activo; `anon` no puede usarla.
--    Sin sesión (SQL Editor, service_role) devuelve todos.
-- ----------------------------------------------------------------------------
create or replace function public.directorio_docentes()
returns table (persona_id uuid, nombre text, apellidos text, area text, correo text)
language sql stable security definer set search_path = public, pg_temp
as $$
  select d.persona_id, p.nombre, p.apellidos, ar.nombre, p.correo
    from public.docentes d
    join public.personas p on p.id = d.persona_id
    left join public.areas ar on ar.id = d.area_id
   where auth.uid() is null
      or exists (select 1 from public.perfiles pf where pf.id = auth.uid() and pf.activo);
$$;

revoke all on function public.directorio_docentes() from public, anon;
grant execute on function public.directorio_docentes() to authenticated, service_role;

-- Las dos vistas que mostraban el nombre del docente leían `personas` con los
-- permisos de quien consulta. Ahora toman el nombre del directorio.
-- (Mismas columnas y mismo orden: create or replace view no admite cambiarlas.)
create or replace view public.vista_horario_alumno
with (security_invoker = true) as
select
  ag.alumno_id,
  ag.ciclo_id,
  h.dia,
  h.hora_inicio,
  h.hora_fin,
  m.clave,
  m.nombre as materia,
  dp.nombre || ' ' || dp.apellidos as docente,
  h.aula
from public.alumno_grupo ag
join public.asignaciones a on a.grupo_id = ag.grupo_id
join public.materias m on m.id = a.materia_id
left join public.directorio_docentes() dp on dp.persona_id = a.docente_id
join public.horarios h on h.asignacion_id = a.id
where ag.activo;

create or replace view public.vista_boleta
with (security_invoker = true) as
select
  cal.alumno_id,
  cal.periodo_id,
  pe.nombre as periodo,
  pe.orden,
  g.semestre,
  g.nombre as grupo,
  m.clave,
  m.nombre as materia,
  dp.nombre || ' ' || dp.apellidos as docente,
  cal.valor
from public.calificaciones cal
join public.asignaciones a on a.id = cal.asignacion_id
join public.materias m on m.id = a.materia_id
join public.grupos g on g.id = a.grupo_id
left join public.directorio_docentes() dp on dp.persona_id = a.docente_id
join public.periodos_evaluacion pe on pe.id = cal.periodo_id;

grant select on public.vista_horario_alumno to authenticated;
grant select on public.vista_boleta to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Quién puede ver a quién
-- ----------------------------------------------------------------------------

-- Los docentes YA NO son visibles para el resto por esta vía.
create or replace function public.puede_ver_persona(p_persona uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select public.es_administrativo()
      or p_persona = public.persona_actual()
      or (exists (select 1 from public.alumnos a where a.persona_id = p_persona)
          and public.puede_ver_alumno(p_persona))
      or exists (
           select 1
             from public.alumno_tutor at
            where at.tutor_id = p_persona
              and public.puede_ver_alumno(at.alumno_id)
         );
$$;

-- El docente ve a los alumnos de sus grupos del ciclo activo (no de ciclos pasados).
create or replace function public.puede_ver_alumno(p_alumno uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select public.es_administrativo()
      or p_alumno = public.alumno_actual()
      or exists (
           select 1
             from public.alumno_tutor at
            where at.alumno_id = p_alumno
              and at.tutor_id = public.persona_actual()
              and at.puede_ver_calificaciones
         )
      or exists (
           select 1
             from public.alumno_grupo ag
             join public.asignaciones a on a.grupo_id = ag.grupo_id
             join public.ciclos_escolares ce on ce.id = ag.ciclo_id and ce.activo
            where ag.alumno_id = p_alumno
              and ag.activo
              and a.docente_id = public.persona_actual()
         );
$$;

-- La cédula y el área del docente solo las ve administración o el propio docente.
drop policy if exists docentes_ver on public.docentes;
create policy docentes_ver on public.docentes
  for select to authenticated
  using (public.es_administrativo() or persona_id = public.persona_actual());

-- El portal es de consulta: nadie edita su propia fila de `personas`.
drop policy if exists personas_editar_propio on public.personas;

-- ----------------------------------------------------------------------------
-- 3. Trigger que protege el rol y el estado de la cuenta
--    Sin sesión (SQL Editor, scripts con service_role) no hay auth.uid(): esos
--    cambios los hace quien administra la base y no se bloquean.
-- ----------------------------------------------------------------------------
create or replace function public.proteger_perfil()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and not public.es_administrativo() then
    new.rol        := old.rol;
    new.activo     := old.activo;
    new.persona_id := old.persona_id;
  end if;
  return new;
end;
$$;

-- ----------------------------------------------------------------------------
-- 4. Asistencias: solo administración borra
-- ----------------------------------------------------------------------------
drop policy if exists asistencias_borrar on public.asistencias;
create policy asistencias_borrar on public.asistencias
  for delete to authenticated
  using (public.es_administrativo());

-- ----------------------------------------------------------------------------
-- 5. REGLAS DE INTEGRIDAD
--    Los triggers llevan nombres propios (tr_*_integridad) para no pisar los de
--    la migración 0007 (tr_calificaciones_validar, tr_horarios_validar).
-- ----------------------------------------------------------------------------

-- La materia debe ser del mismo semestre que el grupo donde se asigna.
create or replace function public.validar_asignacion()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_sem_grupo   smallint;
  v_sem_materia smallint;
begin
  select semestre into v_sem_grupo   from public.grupos   where id = new.grupo_id;
  select semestre into v_sem_materia from public.materias where id = new.materia_id;
  if v_sem_grupo is distinct from v_sem_materia then
    raise exception 'La materia es de % semestre y el grupo es de % semestre',
      v_sem_materia, v_sem_grupo using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists tr_asignaciones_integridad on public.asignaciones;
create trigger tr_asignaciones_integridad
before insert or update of grupo_id, materia_id on public.asignaciones
for each row execute function public.validar_asignacion();

-- Calificaciones y asistencias:
--   · el alumno debe pertenecer al grupo de la asignación;
--   · quien no es de administración no puede cambiar a qué alumno ni a qué
--     asignación pertenece un registro ya capturado, y «registrado_por» siempre
--     es la propia persona.
-- security definer: el docente no puede leer alumno_grupo directamente.
create or replace function public.validar_registro_academico()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_grupo uuid;
begin
  if auth.uid() is not null and not public.es_administrativo() then
    if tg_op = 'UPDATE' then
      new.alumno_id     := old.alumno_id;
      new.asignacion_id := old.asignacion_id;
      if tg_table_name = 'calificaciones' then
        new.periodo_id := old.periodo_id;
      end if;
    end if;
    new.registrado_por := auth.uid();
  end if;

  select grupo_id into v_grupo from public.asignaciones where id = new.asignacion_id;
  if not exists (
    select 1 from public.alumno_grupo ag
     where ag.alumno_id = new.alumno_id and ag.grupo_id = v_grupo
  ) then
    raise exception 'El alumno no pertenece al grupo de esta asignación'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists tr_calificaciones_integridad on public.calificaciones;
create trigger tr_calificaciones_integridad
before insert or update on public.calificaciones
for each row execute function public.validar_registro_academico();

drop trigger if exists tr_asistencias_integridad on public.asistencias;
create trigger tr_asistencias_integridad
before insert or update on public.asistencias
for each row execute function public.validar_registro_academico();

-- ----------------------------------------------------------------------------
-- 6. COMPROBACIÓN (debe devolver 5 filas, todas con ok = true)
-- ----------------------------------------------------------------------------
select 'directorio_docentes existe' as prueba,
       exists (select 1 from pg_proc where proname = 'directorio_docentes') as ok
union all
select 'ya no existe personas_editar_propio',
       not exists (select 1 from pg_policies
                    where schemaname = 'public' and policyname = 'personas_editar_propio')
union all
select 'docentes_ver restringida',
       exists (select 1 from pg_policies
                where schemaname = 'public' and policyname = 'docentes_ver'
                  and qual like '%es_administrativo%')
union all
select 'triggers de integridad (3)',
       (select count(*) from pg_trigger
         where tgname in ('tr_asignaciones_integridad', 'tr_calificaciones_integridad',
                          'tr_asistencias_integridad') and not tgisinternal) = 3
union all
select 'trigger 0007 sigue activo',
       exists (select 1 from pg_trigger where tgname = 'tr_calificaciones_validar' and not tgisinternal);
