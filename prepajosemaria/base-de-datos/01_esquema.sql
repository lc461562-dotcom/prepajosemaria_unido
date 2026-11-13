-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  ESQUEMA COMPLETO DE LA BASE DE DATOS (Supabase / PostgreSQL)
--
--  Crea la base desde cero, ya normalizada: tipos, tablas, llaves, índices,
--  funciones, triggers, vistas, seguridad por filas (RLS) y permisos.
--
--  Cómo usarlo:
--    1. Supabase → SQL Editor → New query.
--    2. Pega este archivo completo y pulsa Run.
--    3. Después ejecuta 02_catalogos.sql (datos base de la escuela).
--
--  ¡OJO! La primera instrucción BORRA todo el esquema public con sus datos.
--  Las cuentas de Authentication no se borran, pero quedan sin perfil.
--
--  Orden del archivo:
--     1. Tipos                    8. Evaluación y asistencia
--     2. Funciones de texto       9. Aspirantes y expediente
--     3. Catálogos               10. Movimientos y auditoría
--     4. Domicilio               11. Funciones de seguridad
--     5. Personas                12. Funciones de alta
--     6. Cuentas y papeles       13. Triggers
--     7. Estructura académica    14. Vistas
--                                15. Seguridad por filas (RLS)
--                                16. Permisos
-- ============================================================================

drop schema if exists public cascade;
create schema public;
grant usage on schema public to anon, authenticated, service_role;
grant all   on schema public to postgres, service_role;


-- ----------------------------------------------------------------------------
-- 1. TIPOS
--    Listas cerradas de valores. PostgreSQL valida que no se escriba otra cosa.
-- ----------------------------------------------------------------------------

create type public.rol_usuario       as enum ('admin','control_escolar','docente','alumno','tutor');
create type public.estado_alumno     as enum ('activo','egresado','baja_temporal','baja_definitiva');
create type public.turno_grupo       as enum ('matutino','vespertino');
create type public.tipo_materia      as enum ('obligatoria','optativa');
create type public.tipo_evaluacion   as enum ('diagnostica','parcial','ordinario','extraordinario');
create type public.estado_asistencia as enum ('presente','falta','retardo','justificada');
create type public.estado_aspirante  as enum ('nuevo','contactado','documentos','inscrito','descartado');
create type public.origen_aspirante  as enum ('contacto','aspirantes','telefono','presencial','redes');
create type public.tipo_documento    as enum ('acta_nacimiento','curp','certificado_secundaria','fotografia',
                                              'comprobante_domicilio','identificacion_tutor','otro');
create type public.estado_documento  as enum ('pendiente','recibido','validado','rechazado');
create type public.tipo_movimiento   as enum ('alta','cambio_grupo','baja_temporal','baja_definitiva','egreso','reinscripcion');


-- ----------------------------------------------------------------------------
-- 2. FUNCIONES DE TEXTO
--    Las usan los catálogos para no duplicar «Centro» y «centro ».
-- ----------------------------------------------------------------------------

create or replace function public.tocar_actualizado()
returns trigger
language plpgsql
as $$
begin
  new.actualizado_en = now();
  return new;
end;
$$;

create or replace function public.texto_limpio(p text)
returns text language sql immutable as $$
  select nullif(btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g')), '');
$$;

create or replace function public.clave_texto(p text)
returns text language sql immutable as $$
  select translate(lower(public.texto_limpio(p)), 'áéíóúüñàèìòù', 'aeiouunaeiou');
$$;

create or replace function public.nombre_propio(p text)
returns text language sql immutable as $$
  select case
           when public.texto_limpio(p) is null then null
           when public.texto_limpio(p) = upper(public.texto_limpio(p))
             or public.texto_limpio(p) = lower(public.texto_limpio(p))
           then initcap(public.texto_limpio(p))
           else public.texto_limpio(p)
         end;
$$;

create or replace function public.grupos_apellido(p text)
returns text[] language plpgsql immutable as $$
declare
  particulas constant text[] := array['de','del','la','las','los','y','san','santa','van','von','da','di','mc','mac'];
  palabra text;
  actual  text := '';
  grupos  text[] := '{}';
begin
  if public.texto_limpio(p) is null then
    return grupos;
  end if;
  foreach palabra in array regexp_split_to_array(public.texto_limpio(p), ' ') loop
    actual := case when actual = '' then palabra else actual || ' ' || palabra end;
    if lower(palabra) <> all (particulas) then
      grupos := grupos || actual;
      actual := '';
    end if;
  end loop;
  if actual <> '' then
    grupos := grupos || actual;
  end if;
  return grupos;
end;
$$;

create or replace function public.separar_apellidos(p text, out paterno text, out materno text, out dudoso boolean)
language plpgsql immutable as $$
declare
  g text[] := public.grupos_apellido(p);
  n int := coalesce(array_length(g, 1), 0);
begin
  dudoso := n <> 2 and n <> 1 or public.texto_limpio(p) ~* '(^| )(de|del|la|las|los|y|san|santa|van|von|da|di|mc|mac)( |$)';
  if n = 0 then
    paterno := ''; materno := null; dudoso := true;
  elsif n = 1 then
    paterno := g[1]; materno := null;
  else
    paterno := g[1];
    materno := array_to_string(g[2:n], ' ');
  end if;
end;
$$;

create or replace function public.separar_nombre_completo(p text, out nombre text, out paterno text, out materno text)
language plpgsql immutable as $$
declare
  g text[] := public.grupos_apellido(p);
  n int := coalesce(array_length(g, 1), 0);
begin
  if n = 0 then
    nombre := ''; paterno := '';
  elsif n = 1 then
    nombre := g[1]; paterno := '';
  elsif n = 2 then
    nombre := g[1]; paterno := g[2];
  else
    nombre := array_to_string(g[1:n-2], ' ');
    paterno := g[n-1];
    materno := g[n];
  end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 3. CATÁLOGOS
--    Valores que se repetirían como texto. Cada uno tiene id propio y nombre único.
-- ----------------------------------------------------------------------------

create table public.generos (
  id     smallint generated by default as identity primary key,
  nombre text not null unique
);

create table public.tipos_telefono (
  id     smallint generated by default as identity primary key,
  nombre text not null unique
);

create table public.parentescos (
  id     smallint generated by default as identity primary key,
  nombre text not null unique
);

-- Área de conocimiento: la usan las materias y la especialidad del docente.
create table public.areas (
  id     smallint generated by default as identity primary key,
  nombre text not null unique
);

create table public.ocupaciones (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_ocupaciones_nombre on public.ocupaciones (public.clave_texto(nombre));

create table public.aulas (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_aulas_nombre on public.aulas (public.clave_texto(nombre));

-- Medio por el que se contactó a un aspirante.
create table public.canales_contacto (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_canales_contacto_nombre on public.canales_contacto (public.clave_texto(nombre));


-- ----------------------------------------------------------------------------
-- 4. DOMICILIO
--    estados → municipios → colonias (con su código postal) → direcciones.
--    La calle queda como texto: su nombre no determina nada más.
-- ----------------------------------------------------------------------------

create table public.estados (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_estados_nombre on public.estados (public.clave_texto(nombre));

create table public.municipios (
  id        integer generated by default as identity primary key,
  estado_id smallint not null references public.estados(id),
  nombre    text not null
);
create unique index ux_municipios_nombre on public.municipios (estado_id, public.clave_texto(nombre));

create table public.colonias (
  id            integer generated by default as identity primary key,
  municipio_id  integer not null references public.municipios(id),
  nombre        text not null,
  codigo_postal char(5) check (codigo_postal ~ '^[0-9]{5}$')
);
create unique index ux_colonias_nombre
  on public.colonias (municipio_id, public.clave_texto(nombre), coalesce(codigo_postal, ''));
create index ix_colonias_cp on public.colonias (codigo_postal);

-- Escuela de procedencia del alumno (secundaria).
create table public.escuelas_secundaria (
  id           smallint generated by default as identity primary key,
  nombre       text not null unique,
  municipio_id integer references public.municipios(id)
);

-- Domicilio. Tabla aparte porque dos hermanos pueden compartirlo.
create table public.direcciones (
  id               uuid primary key default gen_random_uuid(),
  calle            text not null,
  numero_exterior  text,
  numero_interior  text,
  colonia_id       integer references public.colonias(id),
  referencias      text,
  creado_en        timestamptz not null default now(),
  actualizado_en   timestamptz not null default now()
);
create index ix_direcciones_colonia on public.direcciones (colonia_id);


-- ----------------------------------------------------------------------------
-- 5. PERSONAS
--    Alumnos, docentes, tutores y aspirantes son personas con distinto papel.
-- ----------------------------------------------------------------------------

create table public.personas (
  id               uuid primary key default gen_random_uuid(),
  nombre           text not null,
  apellido_paterno text not null,
  apellido_materno text,
  curp             text unique,
  fecha_nacimiento date,
  genero_id        smallint references public.generos(id) on delete set null,
  correo           text,
  direccion_id     uuid references public.direcciones(id) on delete set null,
  creado_en        timestamptz not null default now(),
  actualizado_en   timestamptz not null default now()
);
create index ix_personas_nombre on public.personas (apellido_paterno, apellido_materno, nombre);
create index ix_personas_correo on public.personas (lower(correo)) where correo is not null;

-- Una persona puede tener varios teléfonos (solo dígitos); uno es el principal.
create table public.telefonos (
  id               uuid primary key default gen_random_uuid(),
  persona_id       uuid not null references public.personas(id) on delete cascade,
  tipo_telefono_id smallint not null references public.tipos_telefono(id),
  numero           text not null,
  es_principal     boolean not null default false,
  creado_en        timestamptz not null default now(),
  constraint ck_telefono_numero check (numero ~ '^[0-9]{7,15}$'),
  constraint ux_telefonos_persona_numero unique (persona_id, numero)
);
create index ix_telefonos_persona on public.telefonos (persona_id);
create index ix_telefonos_numero  on public.telefonos (numero);
create unique index ux_telefono_principal on public.telefonos (persona_id) where es_principal;


-- ----------------------------------------------------------------------------
-- 6. CUENTAS Y PAPELES
--    perfiles = cuenta de acceso (su id es el de auth.users) y su rol.
--    alumnos, docentes y tutores comparten la llave con su persona.
-- ----------------------------------------------------------------------------

create table public.perfiles (
  id                    uuid primary key references auth.users(id) on delete cascade,
  persona_id            uuid not null unique references public.personas(id) on delete cascade,
  rol                   public.rol_usuario not null default 'alumno',
  activo                boolean not null default true,
  debe_cambiar_password boolean not null default false,
  ultimo_acceso         timestamptz,
  creado_en             timestamptz not null default now(),
  actualizado_en        timestamptz not null default now()
);
create index ix_perfiles_rol on public.perfiles (rol);

create table public.alumnos (
  persona_id            uuid primary key references public.personas(id) on delete cascade,
  matricula             text not null unique,
  escuela_secundaria_id smallint references public.escuelas_secundaria(id) on delete set null,
  foto_path             text,
  fecha_ingreso         date,
  estado                public.estado_alumno not null default 'activo',
  creado_en             timestamptz not null default now(),
  actualizado_en        timestamptz not null default now()
);
create index ix_alumnos_estado on public.alumnos (estado);

create table public.docentes (
  persona_id     uuid primary key references public.personas(id) on delete cascade,
  cedula         text unique,
  area_id        smallint references public.areas(id) on delete set null,
  activo         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

create table public.tutores (
  persona_id     uuid primary key references public.personas(id) on delete cascade,
  ocupacion_id   smallint references public.ocupaciones(id),
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

-- N:M alumno ↔ tutor (un tutor puede tener varios hijos y un alumno varios tutores).
create table public.alumno_tutor (
  alumno_id                uuid not null references public.alumnos(persona_id) on delete cascade,
  tutor_id                 uuid not null references public.tutores(persona_id) on delete cascade,
  parentesco_id            smallint references public.parentescos(id) on delete set null,
  contacto_principal       boolean not null default false,
  puede_ver_calificaciones boolean not null default true,
  creado_en                timestamptz not null default now(),
  primary key (alumno_id, tutor_id)
);
create unique index ux_alumno_tutor_principal on public.alumno_tutor (alumno_id) where contacto_principal;


-- ----------------------------------------------------------------------------
-- 7. ESTRUCTURA ACADÉMICA
-- ----------------------------------------------------------------------------

create table public.ciclos_escolares (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null unique,      -- '2026-2027'
  fecha_inicio   date not null,
  fecha_fin      date not null,
  activo         boolean not null default false,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  constraint ck_ciclo_fechas check (fecha_fin > fecha_inicio)
);
create unique index ux_ciclo_activo on public.ciclos_escolares (activo) where activo;   -- solo un ciclo activo

create table public.planes_estudio (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null,
  clave          text unique,
  anio           smallint,
  vigente        boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

create table public.materias (
  id             uuid primary key default gen_random_uuid(),
  plan_id        uuid not null references public.planes_estudio(id) on delete cascade,
  area_id        smallint references public.areas(id) on delete set null,
  clave          text,
  nombre         text not null,
  semestre       smallint not null check (semestre between 1 and 6),
  horas_semana   smallint check (horas_semana > 0),
  creditos       smallint,
  tipo           public.tipo_materia not null default 'obligatoria',
  activa         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (plan_id, clave),
  unique (plan_id, semestre, nombre)
);
create index ix_materias_semestre on public.materias (semestre);

create table public.grupos (
  id             uuid primary key default gen_random_uuid(),
  ciclo_id       uuid not null references public.ciclos_escolares(id) on delete cascade,
  semestre       smallint not null check (semestre between 1 and 6),
  nombre         text not null,             -- 'A', 'B'…
  turno          public.turno_grupo not null default 'matutino',
  aula_id        smallint references public.aulas(id),
  capacidad      smallint check (capacidad > 0),
  tutor_id       uuid references public.docentes(persona_id) on delete set null,
  activo         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (ciclo_id, semestre, nombre, turno)
);
create index ix_grupos_ciclo on public.grupos (ciclo_id);

-- N:M alumno ↔ grupo (historial por ciclo). El ciclo se sabe por el grupo.
create table public.alumno_grupo (
  id         uuid primary key default gen_random_uuid(),
  alumno_id  uuid not null references public.alumnos(persona_id) on delete cascade,
  grupo_id   uuid not null references public.grupos(id) on delete restrict,
  fecha_alta date not null default current_date,
  activo     boolean not null default true,
  creado_en  timestamptz not null default now()
);
create index ix_alumno_grupo_grupo on public.alumno_grupo (grupo_id);

-- Materia que un docente imparte en un grupo. Tiene id propio porque
-- horarios, calificaciones y asistencias apuntan a ella.
create table public.asignaciones (
  id         uuid primary key default gen_random_uuid(),
  grupo_id   uuid not null references public.grupos(id) on delete cascade,
  materia_id uuid not null references public.materias(id) on delete restrict,
  docente_id uuid references public.docentes(persona_id) on delete set null,
  creado_en  timestamptz not null default now(),
  unique (grupo_id, materia_id)
);
create index ix_asignaciones_docente on public.asignaciones (docente_id);

create table public.horarios (
  id            uuid primary key default gen_random_uuid(),
  asignacion_id uuid not null references public.asignaciones(id) on delete cascade,
  dia           smallint not null check (dia between 1 and 5),   -- 1 = lunes
  hora_inicio   time not null,
  hora_fin      time not null,
  aula_id       smallint references public.aulas(id),
  constraint ck_horario_horas check (hora_fin > hora_inicio)
);
create index ix_horarios_asignacion on public.horarios (asignacion_id);
create unique index ux_horarios_asignacion_dia_inicio on public.horarios (asignacion_id, dia, hora_inicio);


-- ----------------------------------------------------------------------------
-- 8. EVALUACIÓN Y ASISTENCIA
-- ----------------------------------------------------------------------------

create table public.periodos_evaluacion (
  id           uuid primary key default gen_random_uuid(),
  ciclo_id     uuid not null references public.ciclos_escolares(id) on delete cascade,
  nombre       text not null,
  tipo         public.tipo_evaluacion not null default 'parcial',
  orden        smallint not null default 1,
  fecha_inicio date,
  fecha_fin    date,
  unique (ciclo_id, nombre)
);
create unique index ux_periodos_ciclo_orden on public.periodos_evaluacion (ciclo_id, orden);

-- Una calificación por alumno, asignación y periodo.
create table public.calificaciones (
  id             uuid primary key default gen_random_uuid(),
  alumno_id      uuid not null references public.alumnos(persona_id) on delete cascade,
  asignacion_id  uuid not null references public.asignaciones(id) on delete cascade,
  periodo_id     uuid not null references public.periodos_evaluacion(id) on delete cascade,
  valor          numeric(4,2) not null check (valor between 0 and 10),
  comentario     text,
  registrado_por uuid references public.perfiles(id) on delete set null,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (alumno_id, asignacion_id, periodo_id)
);
create index ix_calificaciones_alumno  on public.calificaciones (alumno_id);
create index ix_calificaciones_periodo on public.calificaciones (periodo_id);

create table public.asistencias (
  id             uuid primary key default gen_random_uuid(),
  alumno_id      uuid not null references public.alumnos(persona_id) on delete cascade,
  asignacion_id  uuid not null references public.asignaciones(id) on delete cascade,
  fecha          date not null,
  estado         public.estado_asistencia not null default 'presente',
  observacion    text,
  registrado_por uuid references public.perfiles(id) on delete set null,
  creado_en      timestamptz not null default now(),
  unique (alumno_id, asignacion_id, fecha)
);
create index ix_asistencias_fecha on public.asistencias (fecha);


-- ----------------------------------------------------------------------------
-- 9. ASPIRANTES Y EXPEDIENTE
--    El aspirante es una persona: su nombre, teléfono y correo viven en personas.
--    Al inscribirlo se usa la misma persona (no se duplica).
-- ----------------------------------------------------------------------------

create sequence public.aspirantes_folio_seq;

create table public.aspirantes (
  id                       uuid primary key default gen_random_uuid(),
  folio                    text,                       -- ASP-2026-00001 (lo pone un trigger)
  persona_id               uuid not null references public.personas(id) on delete cascade,
  tutor_id                 uuid references public.tutores(persona_id) on delete set null,
  ciclo_id                 uuid references public.ciclos_escolares(id) on delete set null,
  grado_interes            smallint check (grado_interes between 1 and 3),
  turno_interes            public.turno_grupo,
  escuela_secundaria_id    smallint references public.escuelas_secundaria(id) on delete set null,
  origen                   public.origen_aspirante not null default 'contacto',
  estado                   public.estado_aspirante not null default 'nuevo',
  asignado_a               uuid references public.perfiles(id) on delete set null,
  como_se_entero           text,
  mensaje                  text,
  notas                    text,
  acepta_privacidad        boolean not null default false,
  acepta_privacidad_en     timestamptz,
  aviso_privacidad_version text,
  ip                       inet,
  user_agent               text,
  convertido_en            timestamptz,
  ultimo_contacto_en       date,
  proximo_contacto_en      date,
  creado_en                timestamptz not null default now(),
  actualizado_en           timestamptz not null default now(),
  constraint ck_aspirante_convertido check (convertido_en is null or estado = 'inscrito')
);
create unique index ux_aspirantes_folio on public.aspirantes (folio) where folio is not null;
create index ix_aspirantes_creado  on public.aspirantes (creado_en desc);
create index ix_aspirantes_estado  on public.aspirantes (estado);
create index ix_aspirantes_persona on public.aspirantes (persona_id);
create index ix_aspirantes_ip      on public.aspirantes (ip, creado_en);

-- Llamadas, mensajes y visitas al aspirante.
create table public.seguimiento_aspirante (
  id               uuid primary key default gen_random_uuid(),
  aspirante_id     uuid not null references public.aspirantes(id) on delete cascade,
  canal_id         smallint not null references public.canales_contacto(id),
  fecha            timestamptz not null default now(),
  nota             text not null,
  estado_anterior  public.estado_aspirante,
  estado_nuevo     public.estado_aspirante,
  proximo_contacto date,
  registrado_por   uuid references public.perfiles(id) on delete set null,
  creado_en        timestamptz not null default now()
);
create index ix_seguimiento_aspirante on public.seguimiento_aspirante (aspirante_id, fecha desc);

-- Expediente: el archivo vive en Supabase Storage; aquí solo la ruta y su revisión.
create table public.documentos (
  id              uuid primary key default gen_random_uuid(),
  persona_id      uuid not null references public.personas(id) on delete cascade,
  tipo            public.tipo_documento not null,
  estado          public.estado_documento not null default 'pendiente',
  archivo_path    text,
  nombre_original text,
  mime_type       text,
  tamano_bytes    bigint,
  observaciones   text,
  validado_por    uuid references public.perfiles(id) on delete set null,
  validado_en     timestamptz,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now(),
  constraint ck_documento_tamano   check (tamano_bytes is null or tamano_bytes > 0),
  constraint ck_documento_validado check (estado <> 'validado' or validado_en is not null)
);
create index ix_documentos_persona on public.documentos (persona_id);


-- ----------------------------------------------------------------------------
-- 10. MOVIMIENTOS Y AUDITORÍA
-- ----------------------------------------------------------------------------

-- Altas, cambios de grupo, bajas y egresos (aquí viven la fecha y el motivo de baja).
-- No se edita ni se borra: si hubo un error se registra otro movimiento.
create table public.movimientos_alumno (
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
create index ix_movimientos_alumno on public.movimientos_alumno (alumno_id, fecha desc);

-- Una fila por operación sensible. La escribe el servidor (service_role).
-- actor_correo es una copia a propósito: si la cuenta se borra, la auditoría
-- sigue diciendo quién hizo el cambio.
create table public.bitacora (
  id           bigint generated by default as identity primary key,
  actor_id     uuid references public.perfiles(id) on delete set null,
  actor_correo text,
  accion       text not null,             -- alta_alumno, importar_alumnos, restablecer_clave…
  tabla        text,
  registro_id  text,
  datos        jsonb,
  ip           inet,
  creado_en    timestamptz not null default now()
);
create index ix_bitacora_fecha on public.bitacora (creado_en desc);
create index ix_bitacora_actor on public.bitacora (actor_id);
create index ix_bitacora_tabla on public.bitacora (tabla, registro_id);

-- Intentos de inicio de sesión (bloqueo tras varios fallos). Solo el servidor.
create table public.intentos_login (
  id            bigint generated by default as identity primary key,
  identificador text not null,
  ip            inet,
  exito         boolean not null default false,
  creado_en     timestamptz not null default now()
);
create index ix_intentos_login_identificador on public.intentos_login (identificador);
create index ix_intentos_login_fecha on public.intentos_login (creado_en desc);


-- ----------------------------------------------------------------------------
-- 11. FUNCIONES DE SEGURIDAD
--    security definer: consultan perfiles aunque quien pregunta no pueda leerlos.
--    search_path fijo para evitar ataques de esquema.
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

create or replace function public.persona_actual()
returns uuid
language sql stable security definer set search_path = public, pg_temp
as $$
  select persona_id from public.perfiles where id = auth.uid() and activo;
$$;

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
             join public.grupos g on g.id = ag.grupo_id
             join public.ciclos_escolares ce on ce.id = g.ciclo_id and ce.activo
             join public.asignaciones a on a.grupo_id = ag.grupo_id
            where ag.alumno_id = p_alumno
              and ag.activo
              and a.docente_id = public.persona_actual()
         );
$$;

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

create or replace function public.directorio_docentes()
returns table (persona_id uuid, nombre text, apellidos text, area text, correo text)
language sql stable security definer set search_path = public, pg_temp
as $$
  select d.persona_id, p.nombre, concat_ws(' ', p.apellido_paterno, p.apellido_materno), ar.nombre, p.correo
    from public.docentes d
    join public.personas p on p.id = d.persona_id
    left join public.areas ar on ar.id = d.area_id
   where auth.uid() is null
      or exists (select 1 from public.perfiles pf where pf.id = auth.uid() and pf.activo);
$$;

create or replace function public.correo_acceso_de_matricula(p_matricula text)
returns text
language sql stable security definer set search_path = public, auth, pg_temp
as $$
  select u.email::text
    from public.alumnos a
    join public.perfiles pf on pf.persona_id = a.persona_id and pf.activo
    join auth.users u on u.id = pf.id
   where upper(a.matricula) = upper(btrim(p_matricula))
   limit 1;
$$;

-- ----------------------------------------------------------------------------
-- 12. FUNCIONES DE ALTA Y CATÁLOGOS
--    obtener_*: buscan un valor del catálogo y, si no existe, lo crean.
--    registrar_*: dan de alta en un solo paso (si algo falla, no queda nada a medias).
-- ----------------------------------------------------------------------------

create or replace function public.obtener_estado(p_nombre text)
returns smallint language plpgsql as $$
declare v smallint;
begin
  if public.texto_limpio(p_nombre) is null then return null; end if;
  select id into v from public.estados where public.clave_texto(nombre) = public.clave_texto(p_nombre);
  if v is null then
    insert into public.estados (nombre) values (public.nombre_propio(p_nombre)) returning id into v;
  end if;
  return v;
end $$;

create or replace function public.obtener_municipio(p_nombre text, p_estado smallint)
returns integer language plpgsql as $$
declare v integer;
begin
  if public.texto_limpio(p_nombre) is null or p_estado is null then return null; end if;
  select id into v from public.municipios
   where estado_id = p_estado and public.clave_texto(nombre) = public.clave_texto(p_nombre);
  if v is null then
    insert into public.municipios (estado_id, nombre) values (p_estado, public.nombre_propio(p_nombre)) returning id into v;
  end if;
  return v;
end $$;

create or replace function public.obtener_colonia(p_nombre text, p_cp text, p_municipio integer)
returns integer language plpgsql as $$
declare
  v  integer;
  cp text := nullif(regexp_replace(coalesce(p_cp, ''), '\D', '', 'g'), '');
begin
  if public.texto_limpio(p_nombre) is null or p_municipio is null then return null; end if;
  if cp is not null and cp !~ '^[0-9]{5}$' then
    raise exception 'El código postal «%» no es válido (5 dígitos).', p_cp using errcode = '23514';
  end if;
  select id into v from public.colonias
   where municipio_id = p_municipio
     and public.clave_texto(nombre) = public.clave_texto(p_nombre)
     and coalesce(codigo_postal, '') = coalesce(cp, '');
  if v is null then
    insert into public.colonias (municipio_id, nombre, codigo_postal)
    values (p_municipio, public.nombre_propio(p_nombre), cp) returning id into v;
  end if;
  return v;
end $$;

create or replace function public.obtener_catalogo(p_tabla text, p_nombre text)
returns smallint language plpgsql as $$
declare v smallint;
begin
  if p_tabla not in ('aulas', 'ocupaciones', 'canales_contacto') then
    raise exception 'Catálogo no permitido: %', p_tabla;
  end if;
  if public.texto_limpio(p_nombre) is null then return null; end if;
  execute format('select id from public.%I where public.clave_texto(nombre) = public.clave_texto($1)', p_tabla)
    into v using p_nombre;
  if v is null then
    execute format('insert into public.%I (nombre) values (public.nombre_propio($1)) returning id', p_tabla)
      into v using p_nombre;
  end if;
  return v;
end $$;

create or replace function public.obtener_municipio_por_nombre(p_nombre text, p_estado_defecto text default 'Puebla')
returns integer language plpgsql as $$
declare
  v integer;
  n integer;
begin
  if public.texto_limpio(p_nombre) is null then return null; end if;
  select count(*), min(id) into n, v from public.municipios where public.clave_texto(nombre) = public.clave_texto(p_nombre);
  if n = 1 then return v; end if;
  return public.obtener_municipio(p_nombre, public.obtener_estado(p_estado_defecto));
end $$;

create or replace function public.obtener_escuela(p_nombre text)
returns smallint language plpgsql as $$
declare v smallint;
begin
  if public.texto_limpio(p_nombre) is null then return null; end if;
  select id into v from public.escuelas_secundaria
   where public.clave_texto(nombre) = public.clave_texto(p_nombre)
   order by id limit 1;
  if v is null then
    insert into public.escuelas_secundaria (nombre) values (public.texto_limpio(p_nombre)) returning id into v;
  end if;
  return v;
end $$;

create or replace function public.obtener_ciclo(p_nombre text)
returns uuid language plpgsql as $$
declare
  v  uuid;
  a1 int;
begin
  if p_nombre is null or p_nombre !~ '^\d{4}-\d{4}$' then return null; end if;
  select id into v from public.ciclos_escolares where nombre = p_nombre;
  if v is null then
    a1 := split_part(p_nombre, '-', 1)::int;
    if split_part(p_nombre, '-', 2)::int <> a1 + 1 then return null; end if;
    insert into public.ciclos_escolares (nombre, fecha_inicio, fecha_fin, activo)
    values (p_nombre, make_date(a1, 8, 1), make_date(a1 + 1, 7, 31), false)
    returning id into v;
  end if;
  return v;
end $$;

create or replace function public.crear_direccion(
  p_calle text, p_numero_exterior text, p_numero_interior text,
  p_colonia text, p_municipio text, p_estado text, p_cp text, p_referencias text default null)
returns uuid language plpgsql as $$
declare
  v_col integer;
  v_id  uuid;
begin
  if public.texto_limpio(p_calle) is null then return null; end if;
  if public.texto_limpio(p_colonia) is not null or public.texto_limpio(p_municipio) is not null
     or public.texto_limpio(p_estado) is not null or public.texto_limpio(p_cp) is not null then
    v_col := public.obtener_colonia(
      coalesce(public.texto_limpio(p_colonia), '(Sin colonia)'), p_cp,
      public.obtener_municipio(coalesce(public.texto_limpio(p_municipio), '(Sin municipio)'),
        public.obtener_estado(coalesce(public.texto_limpio(p_estado), 'Puebla'))));
  end if;
  insert into public.direcciones (calle, numero_exterior, numero_interior, colonia_id, referencias)
  values (public.texto_limpio(p_calle), public.texto_limpio(p_numero_exterior),
          public.texto_limpio(p_numero_interior), v_col, public.texto_limpio(p_referencias))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.registrar_aspirante(p jsonb)
returns text
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_nombre  text := public.texto_limpio(p->>'nombre');
  v_pat     text := public.texto_limpio(p->>'apellido_paterno');
  v_mat     text := public.texto_limpio(p->>'apellido_materno');
  v_tel     text := regexp_replace(coalesce(p->>'telefono', ''), '\D', '', 'g');
  v_correo  text := lower(public.texto_limpio(p->>'correo'));
  v_nac     date;
  v_grado   smallint;
  v_origen  public.origen_aspirante := coalesce(nullif(p->>'origen', ''), 'contacto')::public.origen_aspirante;
  v_ip      inet;
  v_persona uuid;
  v_folio   text;
begin
  begin
    v_nac := nullif(p->>'fecha_nacimiento', '')::date;
    v_grado := nullif(p->>'grado_interes', '')::smallint;
    v_ip := nullif(p->>'ip', '')::inet;
  exception when others then
    raise exception 'Datos no válidos' using errcode = '22023';
  end;

  if coalesce((p->>'acepta_privacidad')::boolean, false) is not true
     or v_nombre is null or v_pat is null
     or v_tel !~ '^[0-9]{10,15}$'
     or (v_correo is not null and v_correo !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')
     or (v_grado is not null and v_grado not between 1 and 3)
     or v_origen not in ('contacto', 'aspirantes', 'redes')
     or length(v_nombre) > 80 or length(v_pat) > 80 or length(coalesce(v_mat, '')) > 80 then
    raise exception 'Datos no válidos' using errcode = '22023';
  end if;

  -- Límite por conexión: 5 registros por hora.
  if v_ip is not null and (select count(*) from public.aspirantes
                            where ip = v_ip and creado_en > now() - interval '1 hour') >= 5 then
    raise exception 'Demasiados registros desde esta conexión' using errcode = '54000';
  end if;

  insert into public.personas (nombre, apellido_paterno, apellido_materno, correo, fecha_nacimiento)
  values (v_nombre, v_pat, v_mat, v_correo, v_nac)
  returning id into v_persona;

  insert into public.telefonos (persona_id, tipo_telefono_id, numero, es_principal)
  values (v_persona, (select id from public.tipos_telefono where nombre = 'Celular'), v_tel, true);

  insert into public.aspirantes (persona_id, ciclo_id, grado_interes, escuela_secundaria_id, mensaje, origen, estado,
                                 acepta_privacidad, aviso_privacidad_version, ip, user_agent)
  values (v_persona, public.obtener_ciclo(p->>'ciclo'), v_grado,
          public.obtener_escuela(left(p->>'colegio', 120)),
          left(public.texto_limpio(p->>'mensaje'), 2000), v_origen, 'nuevo',
          true, left(p->>'aviso_privacidad_version', 20), v_ip, left(p->>'user_agent', 250))
  returning folio into v_folio;

  return v_folio;
end $$;

create or replace function public.registrar_alumno(p jsonb)
returns uuid
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_asp      public.aspirantes;
  v_persona  uuid;
  v_dir      uuid;
  v_tutor    uuid;
  v_grupo    uuid := nullif(p->>'grupo_id', '')::uuid;
  v_ciclo    uuid;
  v_celular  smallint := (select id from public.tipos_telefono where nombre = 'Celular');
  v_tel      text := regexp_replace(coalesce(p->>'telefono', ''), '\D', '', 'g');
  v_ttel     text := regexp_replace(coalesce(p->>'tutor_telefono', ''), '\D', '', 'g');
  v_nombre   text := public.texto_limpio(p->>'nombre');
  v_pat      text := public.texto_limpio(p->>'apellido_paterno');
begin
  if v_nombre is null or v_pat is null or public.texto_limpio(p->>'matricula') is null then
    raise exception 'Matrícula, nombre y apellido paterno son obligatorios' using errcode = '23502';
  end if;

  if public.texto_limpio(p->>'calle') is not null then
    v_dir := public.crear_direccion(p->>'calle', p->>'numero', p->>'numero_interior',
                                    p->>'colonia', p->>'municipio', p->>'estado', p->>'cp');
  end if;

  if nullif(p->>'aspirante_id', '') is not null then
    select * into v_asp from public.aspirantes where id = (p->>'aspirante_id')::uuid for update;
    if not found then
      raise exception 'No se encontró el aspirante' using errcode = 'P0002';
    end if;
    v_persona := v_asp.persona_id;
    update public.personas
       set nombre = v_nombre, apellido_paterno = v_pat,
           apellido_materno = public.texto_limpio(p->>'apellido_materno'),
           curp = coalesce(nullif(upper(p->>'curp'), ''), curp),
           fecha_nacimiento = coalesce(nullif(p->>'fecha_nacimiento', '')::date, fecha_nacimiento),
           correo = coalesce(lower(public.texto_limpio(p->>'correo')), correo),
           direccion_id = coalesce(v_dir, direccion_id)
     where id = v_persona;
  else
    insert into public.personas (nombre, apellido_paterno, apellido_materno, curp, fecha_nacimiento, correo, direccion_id)
    values (v_nombre, v_pat, public.texto_limpio(p->>'apellido_materno'), nullif(upper(p->>'curp'), ''),
            nullif(p->>'fecha_nacimiento', '')::date, lower(public.texto_limpio(p->>'correo')), v_dir)
    returning id into v_persona;
  end if;

  if v_tel <> '' then
    insert into public.telefonos (persona_id, tipo_telefono_id, numero, es_principal)
    values (v_persona, v_celular, v_tel,
            not exists (select 1 from public.telefonos t where t.persona_id = v_persona and t.es_principal))
    on conflict (persona_id, numero) do nothing;
  end if;

  insert into public.alumnos (persona_id, matricula, fecha_ingreso, escuela_secundaria_id)
  values (v_persona, upper(public.texto_limpio(p->>'matricula')), current_date, v_asp.escuela_secundaria_id);

  if nullif(p->>'perfil_id', '') is not null then
    insert into public.perfiles (id, persona_id, rol, debe_cambiar_password)
    values ((p->>'perfil_id')::uuid, v_persona, 'alumno', true);
  end if;

  if v_grupo is not null then
    select ciclo_id into v_ciclo from public.grupos where id = v_grupo;
    if v_ciclo is null then
      raise exception 'No se encontró el grupo elegido' using errcode = 'P0002';
    end if;
    insert into public.alumno_grupo (alumno_id, grupo_id) values (v_persona, v_grupo);
  end if;

  insert into public.movimientos_alumno (alumno_id, ciclo_id, tipo, grupo_nuevo_id, registrado_por)
  values (v_persona, v_ciclo, 'alta', v_grupo, nullif(p->>'registrado_por', '')::uuid);

  -- Tutor: el que se capturó en el formulario o, si no, el que traía el aspirante.
  if public.texto_limpio(p->>'tutor_nombre') is not null and public.texto_limpio(p->>'tutor_apellido_paterno') is not null then
    insert into public.personas (nombre, apellido_paterno, apellido_materno)
    values (public.texto_limpio(p->>'tutor_nombre'), public.texto_limpio(p->>'tutor_apellido_paterno'),
            public.texto_limpio(p->>'tutor_apellido_materno'))
    returning id into v_tutor;
    insert into public.tutores (persona_id) values (v_tutor);
    if v_ttel <> '' then
      insert into public.telefonos (persona_id, tipo_telefono_id, numero, es_principal)
      values (v_tutor, v_celular, v_ttel, true);
    end if;
  else
    v_tutor := v_asp.tutor_id;
  end if;

  if v_tutor is not null then
    insert into public.alumno_tutor (alumno_id, tutor_id, parentesco_id, contacto_principal)
    values (v_persona, v_tutor,
            (select id from public.parentescos where public.clave_texto(nombre) = public.clave_texto(p->>'parentesco')),
            true);
  end if;

  if v_asp.id is not null then
    update public.aspirantes set estado = 'inscrito', convertido_en = now() where id = v_asp.id;
  end if;

  return v_persona;
end $$;

create or replace function public.registrar_docente(p jsonb)
returns uuid
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_persona uuid;
begin
  if public.texto_limpio(p->>'nombre') is null or public.texto_limpio(p->>'apellido_paterno') is null then
    raise exception 'Nombre y apellido paterno son obligatorios' using errcode = '23502';
  end if;
  insert into public.personas (nombre, apellido_paterno, apellido_materno, correo)
  values (public.texto_limpio(p->>'nombre'), public.texto_limpio(p->>'apellido_paterno'),
          public.texto_limpio(p->>'apellido_materno'), lower(public.texto_limpio(p->>'correo')))
  returning id into v_persona;

  insert into public.docentes (persona_id, cedula, area_id)
  values (v_persona, public.texto_limpio(p->>'cedula'),
          (select id from public.areas where public.clave_texto(nombre) = public.clave_texto(p->>'area')));

  if nullif(p->>'perfil_id', '') is not null then
    insert into public.perfiles (id, persona_id, rol, debe_cambiar_password)
    values ((p->>'perfil_id')::uuid, v_persona, 'docente', true);
  end if;
  return v_persona;
end $$;

-- ----------------------------------------------------------------------------
-- 13. TRIGGERS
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

create or replace function public.asignar_folio_aspirante()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  -- El folio siempre lo genera la base: el sitio público no puede elegirlo.
  new.folio := 'ASP-' || to_char(coalesce(new.creado_en, now()), 'YYYY') || '-' ||
               lpad(nextval('public.aspirantes_folio_seq')::text, 5, '0');
  return new;
end;
$$;

create or replace function public.marcar_privacidad_aspirante()
returns trigger
language plpgsql
as $$
begin
  if new.acepta_privacidad then
    if tg_op = 'INSERT' or new.acepta_privacidad_en is null then
      new.acepta_privacidad_en := now();
    end if;
  end if;
  return new;
end;
$$;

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

create or replace function public.validar_alumno_grupo()
returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if new.activo and exists (
    select 1
      from public.alumno_grupo ag
      join public.grupos g  on g.id  = ag.grupo_id
      join public.grupos gn on gn.id = new.grupo_id
     where ag.alumno_id = new.alumno_id
       and ag.activo
       and ag.id <> new.id
       and g.ciclo_id = gn.ciclo_id
  ) then
    raise exception 'El alumno ya tiene un grupo activo en ese ciclo' using errcode = '23505';
  end if;
  return new;
end $$;


-- actualizado_en se pone solo al editar
do $$
declare t text;
begin
  foreach t in array array['direcciones','personas','perfiles','alumnos','docentes','tutores',
                           'ciclos_escolares','planes_estudio','materias','grupos','calificaciones',
                           'aspirantes','documentos'] loop
    execute format('create trigger tr_%1$s_actualizado before update on public.%1$I
                    for each row execute function public.tocar_actualizado();', t);
  end loop;
end $$;

-- Nadie cambia su propio rol, estado ni persona (solo administración).
create trigger tr_perfiles_proteger before update on public.perfiles
for each row execute function public.proteger_perfil();

-- Folio ASP-AAAA-00001 y fecha del aviso de privacidad: los pone la base.
create trigger tr_aspirantes_folio before insert on public.aspirantes
for each row execute function public.asignar_folio_aspirante();
create trigger tr_aspirantes_privacidad before insert or update of acepta_privacidad on public.aspirantes
for each row execute function public.marcar_privacidad_aspirante();

-- Reglas que las llaves foráneas no alcanzan a cubrir.
create trigger tr_horarios_validar                                -- sin choques de horario
before insert or update of asignacion_id, dia, hora_inicio, hora_fin on public.horarios
for each row execute function public.validar_horario();

create trigger tr_asignaciones_integridad                         -- materia del mismo semestre que el grupo
before insert or update of grupo_id, materia_id on public.asignaciones
for each row execute function public.validar_asignacion();

create trigger tr_calificaciones_validar                          -- periodo del ciclo del grupo
before insert or update of asignacion_id, periodo_id on public.calificaciones
for each row execute function public.validar_calificacion();

create trigger tr_calificaciones_integridad                       -- alumno del grupo; el docente no falsifica datos
before insert or update on public.calificaciones
for each row execute function public.validar_registro_academico();

create trigger tr_asistencias_integridad
before insert or update on public.asistencias
for each row execute function public.validar_registro_academico();

create trigger tr_alumno_grupo_un_activo                          -- un solo grupo activo por ciclo
before insert or update of alumno_id, grupo_id, activo on public.alumno_grupo
for each row execute function public.validar_alumno_grupo();


-- ----------------------------------------------------------------------------
-- 14. VISTAS DEL PORTAL
--    security_invoker: respetan la seguridad (RLS) de quien consulta.
-- ----------------------------------------------------------------------------

create or replace view public.vista_alumno_detalle
with (security_invoker = true) as
select
  al.persona_id as id,
  al.matricula,
  p.nombre,
  concat_ws(' ', p.apellido_paterno, p.apellido_materno) as apellidos,
  p.apellido_paterno,
  p.apellido_materno,
  p.curp,
  p.fecha_nacimiento,
  ge.nombre as genero,
  p.correo,
  tel.numero as telefono,
  case
    when d.id is null then null
    else concat_ws(', ',
           nullif(trim(concat_ws(' ', d.calle, d.numero_exterior, d.numero_interior)), ''),
           nullif(co.nombre, '(Sin colonia)'), nullif(mu.nombre, '(Sin municipio)'), nullif(es.nombre, '(Sin estado)'),
           case when co.codigo_postal is not null then 'C.P. ' || co.codigo_postal end)
  end as direccion,
  al.foto_path,
  al.estado,
  c.nombre  as ciclo,
  g.semestre,
  g.nombre  as grupo,
  g.turno,
  au.nombre as aula,
  tper.nombre    as tutor_nombre,
  tper.apellidos as tutor_apellidos,
  tper.numero    as tutor_telefono
from public.alumnos al
join public.personas p on p.id = al.persona_id
left join public.generos ge on ge.id = p.genero_id
left join public.direcciones d on d.id = p.direccion_id
left join public.colonias co on co.id = d.colonia_id
left join public.municipios mu on mu.id = co.municipio_id
left join public.estados es on es.id = mu.estado_id
left join lateral (
  select t.numero
    from public.telefonos t
   where t.persona_id = p.id
   order by t.es_principal desc, t.creado_en
   limit 1
) tel on true
left join lateral (
  -- Grupo del ciclo activo; si no hay ninguno activo, el más reciente.
  select ag.grupo_id
    from public.alumno_grupo ag
    join public.grupos g2 on g2.id = ag.grupo_id
    join public.ciclos_escolares c2 on c2.id = g2.ciclo_id
   where ag.alumno_id = al.persona_id
     and ag.activo
   order by c2.activo desc, c2.fecha_inicio desc
   limit 1
) ag on true
left join public.grupos g on g.id = ag.grupo_id
left join public.ciclos_escolares c on c.id = g.ciclo_id
left join public.aulas au on au.id = g.aula_id
left join lateral (
  select tp.nombre, concat_ws(' ', tp.apellido_paterno, tp.apellido_materno) as apellidos, tt.numero
    from public.alumno_tutor at
    join public.personas tp on tp.id = at.tutor_id
    left join lateral (
      select t2.numero
        from public.telefonos t2
       where t2.persona_id = tp.id
       order by t2.es_principal desc, t2.creado_en
       limit 1
    ) tt on true
   where at.alumno_id = al.persona_id
   order by at.contacto_principal desc
   limit 1
) tper on true;

create or replace view public.vista_horario_alumno
with (security_invoker = true) as
select
  ag.alumno_id,
  g.ciclo_id,
  h.dia,
  h.hora_inicio,
  h.hora_fin,
  m.clave,
  m.nombre as materia,
  dp.nombre || ' ' || dp.apellidos as docente,
  coalesce(ah.nombre, ag_aula.nombre) as aula
from public.alumno_grupo ag
join public.grupos g on g.id = ag.grupo_id
join public.asignaciones a on a.grupo_id = ag.grupo_id
join public.materias m on m.id = a.materia_id
left join public.directorio_docentes() dp on dp.persona_id = a.docente_id
join public.horarios h on h.asignacion_id = a.id
left join public.aulas ah on ah.id = h.aula_id
left join public.aulas ag_aula on ag_aula.id = g.aula_id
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

create or replace view public.vista_asistencia_resumen
with (security_invoker = true) as
select
  asis.alumno_id,
  asis.asignacion_id,
  m.nombre as materia,
  count(*) filter (where asis.estado = 'presente')   as presentes,
  count(*) filter (where asis.estado = 'falta')      as faltas,
  count(*) filter (where asis.estado = 'retardo')    as retardos,
  count(*) filter (where asis.estado = 'justificada') as justificadas,
  count(*) as total_clases
from public.asistencias asis
join public.asignaciones a on a.id = asis.asignacion_id
join public.materias m on m.id = a.materia_id
group by asis.alumno_id, asis.asignacion_id, m.nombre;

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

create or replace view public.vista_aspirantes
with (security_invoker = true) as
select
  a.id,
  a.folio,
  a.persona_id,
  p.nombre,
  p.apellido_paterno,
  p.apellido_materno,
  concat_ws(' ', p.apellido_paterno, p.apellido_materno) as apellidos,
  tel.numero as telefono,
  p.correo,
  p.fecha_nacimiento,
  a.ciclo_id,
  ce.nombre as ciclo_interes,
  a.grado_interes,
  a.turno_interes,
  a.escuela_secundaria_id,
  es.nombre as colegio,
  a.tutor_id,
  nullif(concat_ws(' ', tp.nombre, tp.apellido_paterno, tp.apellido_materno), '') as tutor_nombre,
  ttel.numero as tutor_telefono,
  tp.correo as tutor_correo,
  a.origen,
  a.estado,
  a.asignado_a,
  a.como_se_entero,
  a.mensaje,
  a.notas,
  a.acepta_privacidad,
  a.acepta_privacidad_en,
  a.aviso_privacidad_version,
  al.persona_id as alumno_id,
  a.convertido_en,
  a.ultimo_contacto_en,
  a.proximo_contacto_en,
  a.creado_en,
  a.actualizado_en
from public.aspirantes a
join public.personas p on p.id = a.persona_id
left join lateral (
  select t.numero from public.telefonos t where t.persona_id = p.id order by t.es_principal desc, t.creado_en limit 1
) tel on true
left join public.ciclos_escolares ce on ce.id = a.ciclo_id
left join public.escuelas_secundaria es on es.id = a.escuela_secundaria_id
left join public.personas tp on tp.id = a.tutor_id
left join lateral (
  select t.numero from public.telefonos t where t.persona_id = tp.id order by t.es_principal desc, t.creado_en limit 1
) ttel on true
left join public.alumnos al on al.persona_id = a.persona_id;

-- ----------------------------------------------------------------------------
-- 15. SEGURIDAD POR FILAS (RLS)
--    Regla general: nadie ve nada si no hay una política que lo permita.
-- ----------------------------------------------------------------------------

do $$
declare t text;
begin
  -- RLS activo en TODAS las tablas
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security;', t);
  end loop;

  -- Catálogos y estructura académica: cualquier cuenta activa lee; administración escribe.
  foreach t in array array['generos','tipos_telefono','parentescos','areas','ocupaciones','aulas',
                           'canales_contacto','estados','municipios','colonias','escuelas_secundaria',
                           'ciclos_escolares','planes_estudio','materias','grupos','asignaciones',
                           'horarios','periodos_evaluacion'] loop
    execute format('create policy %1$s_ver on public.%1$I for select to authenticated using (true);', t);
  end loop;

  -- Administración puede todo en estas tablas.
  foreach t in array array['generos','tipos_telefono','parentescos','areas','ocupaciones','aulas',
                           'canales_contacto','estados','municipios','colonias','escuelas_secundaria',
                           'ciclos_escolares','planes_estudio','materias','grupos','asignaciones',
                           'horarios','periodos_evaluacion','perfiles','personas','direcciones',
                           'telefonos','alumnos','docentes','tutores','alumno_tutor','alumno_grupo',
                           'seguimiento_aspirante','documentos'] loop
    execute format('create policy %1$s_admin on public.%1$I for all to authenticated
                      using (public.es_administrativo()) with check (public.es_administrativo());', t);
  end loop;
end $$;

-- Cuentas: cada quien ve y edita la suya (el trigger protege rol y estado).
create policy perfiles_ver on public.perfiles for select to authenticated
  using (id = auth.uid() or public.es_administrativo());
create policy perfiles_editar_propio on public.perfiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Personas y contacto: uno mismo, su alumno o su tutor (ver puede_ver_persona).
create policy personas_ver on public.personas for select to authenticated
  using (public.puede_ver_persona(id));
create policy telefonos_ver on public.telefonos for select to authenticated
  using (public.puede_ver_persona(persona_id));
create policy direcciones_ver on public.direcciones for select to authenticated
  using (public.es_administrativo()
         or exists (select 1 from public.personas p
                     where p.direccion_id = direcciones.id and public.puede_ver_persona(p.id)));

-- Papeles
create policy alumnos_ver on public.alumnos for select to authenticated
  using (public.puede_ver_alumno(persona_id));
create policy docentes_ver on public.docentes for select to authenticated     -- el resto usa directorio_docentes()
  using (public.es_administrativo() or persona_id = public.persona_actual());
create policy tutores_ver on public.tutores for select to authenticated
  using (public.es_administrativo()
         or persona_id = public.persona_actual()
         or exists (select 1 from public.alumno_tutor at
                     where at.tutor_id = tutores.persona_id and public.puede_ver_alumno(at.alumno_id)));
create policy alumno_tutor_ver on public.alumno_tutor for select to authenticated
  using (public.es_administrativo() or public.puede_ver_alumno(alumno_id));
create policy alumno_grupo_ver on public.alumno_grupo for select to authenticated
  using (public.puede_ver_alumno(alumno_id));

-- Calificaciones y asistencias: el alumno, su tutor, sus docentes y administración.
create policy calificaciones_ver on public.calificaciones for select to authenticated
  using (public.puede_ver_alumno(alumno_id) or public.docente_imparte(asignacion_id));
create policy calificaciones_capturar on public.calificaciones for insert to authenticated
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());
create policy calificaciones_editar on public.calificaciones for update to authenticated
  using (public.docente_imparte(asignacion_id) or public.es_administrativo())
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());
create policy calificaciones_borrar on public.calificaciones for delete to authenticated
  using (public.es_administrativo());

create policy asistencias_ver on public.asistencias for select to authenticated
  using (public.puede_ver_alumno(alumno_id) or public.docente_imparte(asignacion_id));
create policy asistencias_capturar on public.asistencias for insert to authenticated
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());
create policy asistencias_editar on public.asistencias for update to authenticated
  using (public.docente_imparte(asignacion_id) or public.es_administrativo())
  with check (public.docente_imparte(asignacion_id) or public.es_administrativo());
create policy asistencias_borrar on public.asistencias for delete to authenticated
  using (public.es_administrativo());

-- Aspirantes: solo administración. El sitio público entra por registrar_aspirante().
create policy aspirantes_ver on public.aspirantes for select to authenticated
  using (public.es_administrativo());
create policy aspirantes_editar on public.aspirantes for update to authenticated
  using (public.es_administrativo()) with check (public.es_administrativo());
create policy aspirantes_borrar on public.aspirantes for delete to authenticated
  using (public.es_administrativo());

-- Movimientos: se leen y se agregan; no se editan ni se borran.
create policy movimientos_alumno_ver on public.movimientos_alumno for select to authenticated
  using (public.es_administrativo());
create policy movimientos_alumno_crear on public.movimientos_alumno for insert to authenticated
  with check (public.es_administrativo());

-- Bitácora: administración lee; solo el servidor escribe.
create policy bitacora_ver on public.bitacora for select to authenticated
  using (public.es_administrativo());

-- intentos_login no tiene políticas: solo el servidor (service_role) la usa.


-- ----------------------------------------------------------------------------
-- 16. PERMISOS
--    RLS decide las filas; estos GRANT solo abren la puerta a las tablas.
--    anon (sitio sin sesión) no tiene permiso sobre ninguna tabla.
-- ----------------------------------------------------------------------------

grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

-- Las vistas son de solo lectura.
do $$
declare v record;
begin
  for v in select viewname from pg_views where schemaname = 'public' loop
    execute format('revoke insert, update, delete on public.%I from authenticated', v.viewname);
  end loop;
end $$;

-- Movimientos y bitácora no se editan desde el portal.
revoke update, delete on public.movimientos_alumno from authenticated;
revoke insert, update, delete on public.bitacora, public.intentos_login from authenticated;
revoke select on public.intentos_login from authenticated;

-- Funciones: por defecto solo cuentas con sesión y el servidor.
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated, service_role;

-- Funciones internas de alta: solo el servidor (si un alumno con sesión pudiera
-- llamarlas, podría crear personas o cuentas).
revoke execute on function
  public.registrar_alumno(jsonb), public.registrar_docente(jsonb),
  public.correo_acceso_de_matricula(text),
  public.crear_direccion(text, text, text, text, text, text, text, text),
  public.obtener_estado(text), public.obtener_municipio(text, smallint),
  public.obtener_colonia(text, text, integer), public.obtener_catalogo(text, text),
  public.obtener_municipio_por_nombre(text, text), public.obtener_escuela(text),
  public.obtener_ciclo(text)
  from authenticated;

-- El formulario público «Apartar lugar» (lo único que puede hacer anon).
grant execute on function public.registrar_aspirante(jsonb) to anon;

-- Lo mismo para lo que se cree después.
alter default privileges in schema public revoke all on tables    from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from public, anon;
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;
alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;

-- ----------------------------------------------------------------------------
-- COMPROBACIÓN: todas las filas deben decir ok = true
-- ----------------------------------------------------------------------------
select 'tablas creadas (35)' as prueba,
       (select count(*) from pg_tables where schemaname = 'public') = 35 as ok
union all
select 'todas con RLS',
       not exists (select 1 from pg_tables where schemaname = 'public' and not rowsecurity)
union all
select 'vistas del portal (6)',
       (select count(*) from pg_views where schemaname = 'public') = 6
union all
select 'el sitio público no lee tablas',
       not exists (select 1 from information_schema.role_table_grants
                    where table_schema = 'public' and grantee = 'anon');
