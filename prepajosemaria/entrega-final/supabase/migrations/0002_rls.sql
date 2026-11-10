-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  0002 · Funciones de apoyo, RLS y permisos
--
--  Ejecutar DESPUÉS de 0001_tipos_y_tablas.sql.
--  Regla general: nadie ve nada si no hay política que lo permita.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. FUNCIONES DE APOYO
--    security definer: consultan perfiles aunque el usuario no pueda leerlos
--    directamente. search_path fijo para evitar ataques de esquema.
-- ----------------------------------------------------------------------------
create or replace function public.rol_actual()
returns public.rol_usuario
language sql stable security definer set search_path = public, pg_temp
as $$
  select rol from public.perfiles where id = auth.uid() and activo;
$$;

create or replace function public.es_administrativo()
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select coalesce(
    (select rol in ('admin','control_escolar')
       from public.perfiles where id = auth.uid() and activo),
    false
  );
$$;

-- Persona ligada a la cuenta que está usando el portal.
create or replace function public.persona_actual()
returns uuid
language sql stable security definer set search_path = public, pg_temp
as $$
  select persona_id from public.perfiles where id = auth.uid() and activo;
$$;

-- Persona de la cuenta, solo si además es alumno.
create or replace function public.alumno_actual()
returns uuid
language sql stable security definer set search_path = public, pg_temp
as $$
  select p.persona_id
    from public.perfiles p
    join public.alumnos a on a.persona_id = p.persona_id
   where p.id = auth.uid()
     and p.activo;
$$;

-- Administración, el propio alumno, su tutor autorizado o un docente que le da clase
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
            where ag.alumno_id = p_alumno
              and ag.activo
              and a.docente_id = public.persona_actual()
         );
$$;

-- ¿La cuenta actual puede ver los datos de esta persona?
--   · administración: todo
--   · uno mismo
--   · docentes: su nombre es parte del directorio de la escuela
--   · alumnos que el docente atiende o que el tutor tiene a su cargo
create or replace function public.puede_ver_persona(p_persona uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select public.es_administrativo()
      or p_persona = public.persona_actual()
      or exists (select 1 from public.docentes d where d.persona_id = p_persona)
      or (exists (select 1 from public.alumnos a where a.persona_id = p_persona)
          and public.puede_ver_alumno(p_persona))
      or exists (
           select 1
             from public.alumno_tutor at
            where at.tutor_id = p_persona
              and public.puede_ver_alumno(at.alumno_id)
         );
$$;

create or replace function public.docente_imparte(p_asignacion uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.asignaciones a
     where a.id = p_asignacion
       and a.docente_id = public.persona_actual()
  );
$$;

-- ----------------------------------------------------------------------------
-- 2. PROTEGER EL ROL DE UNA CUENTA
--    Un usuario puede editar sus datos, pero no su rol, su estado ni la
--    persona a la que está ligada.
-- ----------------------------------------------------------------------------
create or replace function public.proteger_perfil()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if not public.es_administrativo() then
    new.rol       := old.rol;
    new.activo    := old.activo;
    new.persona_id := old.persona_id;
  end if;
  return new;
end;
$$;

drop trigger if exists tr_perfiles_proteger on public.perfiles;
create trigger tr_perfiles_proteger
before update on public.perfiles
for each row execute function public.proteger_perfil();

-- ----------------------------------------------------------------------------
-- 3. ACTIVAR RLS EN TODAS LAS TABLAS
-- ----------------------------------------------------------------------------
alter table public.generos            enable row level security;
alter table public.tipos_telefono     enable row level security;
alter table public.parentescos        enable row level security;
alter table public.areas              enable row level security;
alter table public.escuelas_secundaria enable row level security;

alter table public.direcciones        enable row level security;
alter table public.personas           enable row level security;
alter table public.telefonos          enable row level security;

alter table public.perfiles           enable row level security;
alter table public.alumnos            enable row level security;
alter table public.tutores            enable row level security;
alter table public.alumno_tutor       enable row level security;
alter table public.docentes           enable row level security;

alter table public.ciclos_escolares   enable row level security;
alter table public.planes_estudio     enable row level security;
alter table public.materias           enable row level security;
alter table public.grupos             enable row level security;
alter table public.alumno_grupo       enable row level security;
alter table public.asignaciones       enable row level security;
alter table public.horarios           enable row level security;
alter table public.periodos_evaluacion enable row level security;
alter table public.calificaciones     enable row level security;
alter table public.asistencias        enable row level security;

-- ----------------------------------------------------------------------------
-- 4. POLÍTICAS
-- ----------------------------------------------------------------------------

-- 4.1 Perfiles
drop policy if exists perfiles_ver on public.perfiles;
create policy perfiles_ver on public.perfiles
  for select to authenticated
  using (id = auth.uid() or public.es_administrativo());

drop policy if exists perfiles_editar_propio on public.perfiles;
create policy perfiles_editar_propio on public.perfiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

drop policy if exists perfiles_admin on public.perfiles;
create policy perfiles_admin on public.perfiles
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

-- 4.2 Catálogos: lectura para cuentas activas, escritura administrativa
do $$
declare
  t text;
begin
  foreach t in array array[
    'generos','tipos_telefono','parentescos','areas','escuelas_secundaria'
  ] loop
    execute format('drop policy if exists %1$s_ver on public.%1$I;', t);
    execute format(
      'create policy %1$s_ver on public.%1$I for select to authenticated using (true);', t);
    execute format('drop policy if exists %1$s_admin on public.%1$I;', t);
    execute format(
      'create policy %1$s_admin on public.%1$I for all to authenticated
         using (public.es_administrativo())
         with check (public.es_administrativo());', t);
  end loop;
end $$;

-- 4.3 Personas, domicilios y teléfonos
drop policy if exists personas_ver on public.personas;
create policy personas_ver on public.personas
  for select to authenticated
  using (public.puede_ver_persona(id));

drop policy if exists personas_editar_propio on public.personas;
create policy personas_editar_propio on public.personas
  for update to authenticated
  using (id = public.persona_actual())
  with check (id = public.persona_actual());

drop policy if exists personas_admin on public.personas;
create policy personas_admin on public.personas
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

drop policy if exists direcciones_ver on public.direcciones;
create policy direcciones_ver on public.direcciones
  for select to authenticated
  using (
    public.es_administrativo()
    or exists (
         select 1 from public.personas p
          where p.direccion_id = direcciones.id
            and public.puede_ver_persona(p.id)
       )
  );

drop policy if exists direcciones_admin on public.direcciones;
create policy direcciones_admin on public.direcciones
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

drop policy if exists telefonos_ver on public.telefonos;
create policy telefonos_ver on public.telefonos
  for select to authenticated
  using (public.puede_ver_persona(persona_id));

drop policy if exists telefonos_admin on public.telefonos;
create policy telefonos_admin on public.telefonos
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

-- 4.4 Alumnos
drop policy if exists alumnos_ver on public.alumnos;
create policy alumnos_ver on public.alumnos
  for select to authenticated
  using (public.puede_ver_alumno(persona_id));

drop policy if exists alumnos_admin on public.alumnos;
create policy alumnos_admin on public.alumnos
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

-- 4.5 Tutores y vínculos
drop policy if exists tutores_ver on public.tutores;
create policy tutores_ver on public.tutores
  for select to authenticated
  using (
    public.es_administrativo()
    or persona_id = public.persona_actual()
    or exists (
      select 1 from public.alumno_tutor at
       where at.tutor_id = tutores.persona_id
         and public.puede_ver_alumno(at.alumno_id)
    )
  );

drop policy if exists tutores_admin on public.tutores;
create policy tutores_admin on public.tutores
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

drop policy if exists alumno_tutor_ver on public.alumno_tutor;
create policy alumno_tutor_ver on public.alumno_tutor
  for select to authenticated
  using (
    public.es_administrativo()
    or public.puede_ver_alumno(alumno_id)
  );

drop policy if exists alumno_tutor_admin on public.alumno_tutor;
create policy alumno_tutor_admin on public.alumno_tutor
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

-- 4.6 Docentes
drop policy if exists docentes_ver on public.docentes;
create policy docentes_ver on public.docentes
  for select to authenticated
  using (true);

drop policy if exists docentes_admin on public.docentes;
create policy docentes_admin on public.docentes
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

-- 4.7 Estructura académica: lectura para cuentas activas, escritura administrativa
do $$
declare
  t text;
begin
  foreach t in array array[
    'ciclos_escolares','planes_estudio','materias','grupos',
    'asignaciones','horarios','periodos_evaluacion'
  ] loop
    execute format('drop policy if exists %1$s_ver on public.%1$I;', t);
    execute format(
      'create policy %1$s_ver on public.%1$I for select to authenticated using (true);', t);
    execute format('drop policy if exists %1$s_admin on public.%1$I;', t);
    execute format(
      'create policy %1$s_admin on public.%1$I for all to authenticated
         using (public.es_administrativo())
         with check (public.es_administrativo());', t);
  end loop;
end $$;

-- 4.8 Pertenencia del alumno a su grupo
drop policy if exists alumno_grupo_ver on public.alumno_grupo;
create policy alumno_grupo_ver on public.alumno_grupo
  for select to authenticated
  using (public.puede_ver_alumno(alumno_id));

drop policy if exists alumno_grupo_admin on public.alumno_grupo;
create policy alumno_grupo_admin on public.alumno_grupo
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

-- 4.9 Calificaciones
drop policy if exists calificaciones_ver on public.calificaciones;
create policy calificaciones_ver on public.calificaciones
  for select to authenticated
  using (public.puede_ver_alumno(alumno_id) or public.docente_imparte(asignacion_id));

drop policy if exists calificaciones_capturar on public.calificaciones;
create policy calificaciones_capturar on public.calificaciones
  for insert to authenticated
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());

drop policy if exists calificaciones_editar on public.calificaciones;
create policy calificaciones_editar on public.calificaciones
  for update to authenticated
  using (public.docente_imparte(asignacion_id) or public.es_administrativo())
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());

drop policy if exists calificaciones_borrar on public.calificaciones;
create policy calificaciones_borrar on public.calificaciones
  for delete to authenticated
  using (public.es_administrativo());

-- 4.10 Asistencias
drop policy if exists asistencias_ver on public.asistencias;
create policy asistencias_ver on public.asistencias
  for select to authenticated
  using (public.puede_ver_alumno(alumno_id) or public.docente_imparte(asignacion_id));

drop policy if exists asistencias_capturar on public.asistencias;
create policy asistencias_capturar on public.asistencias
  for insert to authenticated
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());

drop policy if exists asistencias_editar on public.asistencias;
create policy asistencias_editar on public.asistencias
  for update to authenticated
  using (public.docente_imparte(asignacion_id) or public.es_administrativo())
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());

-- ----------------------------------------------------------------------------
-- 5. PERMISOS
--    RLS decide las filas; estos GRANT solo abren la puerta a las tablas.
-- ----------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;

grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;

-- service_role se usa solo en el servidor (Edge Functions o scripts).
-- No depende de "Exponer automáticamente nuevas tablas".
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

grant select on public.vista_alumno_detalle   to authenticated;
grant select on public.vista_horario_alumno   to authenticated;
grant select on public.vista_boleta           to authenticated;
grant select on public.vista_asistencia_resumen to authenticated;
