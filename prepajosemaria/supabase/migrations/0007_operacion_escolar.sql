-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  0007 · Operación escolar: documentos, bajas y reglas académicas
--
--  Ejecutar DESPUÉS de 0006.
--
--  Qué agrega:
--    · Expediente documental del aspirante y del alumno (sin archivos en la
--      base: solo la ruta en Supabase Storage y su estado de validación).
--    · Movimientos del alumno: alta, cambio de grupo, baja, egreso.
--    · Fecha y motivo de baja en `alumnos`.
--    · Un solo tutor principal por alumno.
--    · Búsqueda de teléfonos sin formato.
--    · Protección contra choques de horario del mismo grupo o docente.
--    · Validación de que la calificación use un periodo del ciclo correcto.
--
--  No crea trámites de inscripción, pagos ni becas: el portal sigue siendo
--  de consulta y control escolar.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. TIPOS
-- ----------------------------------------------------------------------------
do $$ begin
  create type public.tipo_documento as enum (
    'acta_nacimiento',
    'curp',
    'certificado_secundaria',
    'fotografia',
    'comprobante_domicilio',
    'identificacion_tutor',
    'otro'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.estado_documento as enum (
    'pendiente',
    'recibido',
    'validado',
    'rechazado'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.tipo_movimiento as enum (
    'alta',
    'cambio_grupo',
    'baja_temporal',
    'baja_definitiva',
    'egreso',
    'reinscripcion'
  );
exception when duplicate_object then null; end $$;

-- ----------------------------------------------------------------------------
-- 2. EXPEDIENTE DOCUMENTAL
--    Un documento pertenece a un aspirante O a un alumno, nunca a los dos.
--    El archivo vive en Supabase Storage; aquí solo se guarda la ruta.
-- ----------------------------------------------------------------------------
create table if not exists public.documentos (
  id              uuid primary key default gen_random_uuid(),
  aspirante_id    uuid references public.aspirantes(id) on delete cascade,
  alumno_id       uuid references public.alumnos(persona_id) on delete cascade,
  tipo            public.tipo_documento not null,
  archivo_path    text,
  nombre_original text,
  mime_type       text,
  tamano_bytes    bigint,
  estado          public.estado_documento not null default 'pendiente',
  observaciones   text,
  validado_por    uuid references public.perfiles(id) on delete set null,
  validado_en     timestamptz,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now(),
  constraint ck_documento_un_dueno
    check (num_nonnulls(aspirante_id, alumno_id) = 1),
  constraint ck_documento_validado
    check (estado <> 'validado' or validado_en is not null)
);

create index if not exists ix_documentos_aspirante
  on public.documentos (aspirante_id, tipo) where aspirante_id is not null;

create index if not exists ix_documentos_alumno
  on public.documentos (alumno_id, tipo) where alumno_id is not null;

-- Para instalaciones que ya tenían la tabla creada sin estos metadatos.
alter table public.documentos
  add column if not exists nombre_original text,
  add column if not exists mime_type       text,
  add column if not exists tamano_bytes    bigint;

alter table public.documentos drop constraint if exists ck_documento_tamano;
alter table public.documentos add constraint ck_documento_tamano
  check (tamano_bytes is null or tamano_bytes > 0);

drop trigger if exists tr_documentos_actualizado on public.documentos;
create trigger tr_documentos_actualizado
before update on public.documentos
for each row execute function public.tocar_actualizado();

alter table public.documentos enable row level security;

drop policy if exists documentos_admin on public.documentos;
create policy documentos_admin on public.documentos
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

grant select, insert, update, delete on public.documentos to authenticated;
grant all on public.documentos to service_role;

-- ----------------------------------------------------------------------------
-- 3. MOVIMIENTOS DEL ALUMNO
--    Bitácora append-only: no se edita ni se borra. Si hubo un error, se
--    registra el movimiento de corrección.
-- ----------------------------------------------------------------------------
create table if not exists public.movimientos_alumno (
  id                uuid primary key default gen_random_uuid(),
  alumno_id         uuid not null references public.alumnos(persona_id) on delete cascade,
  ciclo_id          uuid references public.ciclos_escolares(id) on delete set null,
  tipo              public.tipo_movimiento not null,
  fecha             date not null default current_date,
  motivo            text,
  grupo_anterior_id uuid references public.grupos(id) on delete set null,
  grupo_nuevo_id    uuid references public.grupos(id) on delete set null,
  registrado_por    uuid references public.perfiles(id) on delete set null,
  creado_en         timestamptz not null default now()
);

create index if not exists ix_movimientos_alumno
  on public.movimientos_alumno (alumno_id, fecha desc);

alter table public.movimientos_alumno enable row level security;

drop policy if exists movimientos_alumno_ver on public.movimientos_alumno;
create policy movimientos_alumno_ver on public.movimientos_alumno
  for select to authenticated
  using (public.es_administrativo());

drop policy if exists movimientos_alumno_crear on public.movimientos_alumno;
create policy movimientos_alumno_crear on public.movimientos_alumno
  for insert to authenticated
  with check (public.es_administrativo());

grant select, insert on public.movimientos_alumno to authenticated;
grant all on public.movimientos_alumno to service_role;

-- ----------------------------------------------------------------------------
-- 4. BAJA DEL ALUMNO
--    `estado` ya existía. Estas columnas permiten saber cuándo y por qué.
-- ----------------------------------------------------------------------------
alter table public.alumnos
  add column if not exists fecha_baja  date,
  add column if not exists motivo_baja text;

comment on column public.alumnos.fecha_baja is
  'Se llena cuando el alumno causa baja o egresa.';

-- ----------------------------------------------------------------------------
-- 5. UN SOLO TUTOR PRINCIPAL POR ALUMNO
--    Evita que el portal muestre dos contactos principales distintos.
-- ----------------------------------------------------------------------------
create unique index if not exists ux_alumno_tutor_principal
  on public.alumno_tutor (alumno_id) where contacto_principal;

-- ----------------------------------------------------------------------------
-- 6. TELÉFONOS SIN FORMATO
--    `numero` conserva el formato capturado; `numero_digitos` sirve para
--    buscar y comparar sin espacios, guiones ni paréntesis.
-- ----------------------------------------------------------------------------
alter table public.telefonos
  add column if not exists numero_digitos text
  generated always as (regexp_replace(numero, '\D', '', 'g')) stored;

create index if not exists ix_telefonos_digitos
  on public.telefonos (numero_digitos);

-- ----------------------------------------------------------------------------
-- 7. PERIODOS DE EVALUACIÓN SIN ORDEN DUPLICADO
-- ----------------------------------------------------------------------------
create unique index if not exists ux_periodos_ciclo_orden
  on public.periodos_evaluacion (ciclo_id, orden);

-- ----------------------------------------------------------------------------
-- 8. HORARIOS: SIN DUPLICADOS NI CHOQUES
--    Un grupo no puede tener dos materias a la misma hora y un docente no
--    puede estar en dos grupos a la misma hora.
-- ----------------------------------------------------------------------------
create unique index if not exists ux_horarios_asignacion_dia_inicio
  on public.horarios (asignacion_id, dia, hora_inicio);

create or replace function public.validar_horario()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_grupo   uuid;
  v_docente uuid;
begin
  select a.grupo_id, a.docente_id
    into v_grupo, v_docente
    from public.asignaciones a
   where a.id = new.asignacion_id;

  if v_grupo is null then
    return new;  -- la llave foránea dará el error correspondiente
  end if;

  if exists (
    select 1
      from public.horarios h
      join public.asignaciones a on a.id = h.asignacion_id
     where h.id <> new.id
       and h.dia = new.dia
       and h.hora_inicio < new.hora_fin
       and h.hora_fin > new.hora_inicio
       and (
         a.grupo_id = v_grupo
         or (v_docente is not null and a.docente_id = v_docente)
       )
  ) then
    raise exception 'El horario se cruza con otra clase del mismo grupo o docente'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

drop trigger if exists tr_horarios_validar on public.horarios;
create trigger tr_horarios_validar
before insert or update of asignacion_id, dia, hora_inicio, hora_fin
on public.horarios
for each row execute function public.validar_horario();

-- ----------------------------------------------------------------------------
-- 9. CALIFICACIONES: EL PERIODO DEBE SER DEL CICLO DEL GRUPO
-- ----------------------------------------------------------------------------
create or replace function public.validar_calificacion()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_ciclo_asignacion uuid;
  v_ciclo_periodo    uuid;
begin
  select g.ciclo_id
    into v_ciclo_asignacion
    from public.asignaciones a
    join public.grupos g on g.id = a.grupo_id
   where a.id = new.asignacion_id;

  select pe.ciclo_id
    into v_ciclo_periodo
    from public.periodos_evaluacion pe
   where pe.id = new.periodo_id;

  if v_ciclo_asignacion is not null
     and v_ciclo_periodo is not null
     and v_ciclo_asignacion <> v_ciclo_periodo then
    raise exception 'El periodo de evaluación no pertenece al ciclo del grupo'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

drop trigger if exists tr_calificaciones_validar on public.calificaciones;
create trigger tr_calificaciones_validar
before insert or update of asignacion_id, periodo_id
on public.calificaciones
for each row execute function public.validar_calificacion();

-- ----------------------------------------------------------------------------
-- 10. COMPROBACIÓN
-- ----------------------------------------------------------------------------
select table_name
  from information_schema.tables
 where table_schema = 'public'
   and table_name in ('documentos', 'movimientos_alumno')
 order by table_name;

select column_name
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'alumnos'
   and column_name in ('fecha_baja', 'motivo_baja')
 order by column_name;
