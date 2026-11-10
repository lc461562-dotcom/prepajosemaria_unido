-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  0006 · Formulario de aspirantes alineado con el sitio
--
--  Ejecutar DESPUÉS de 0005.
--
--  Qué resuelve:
--    · El formulario del sitio pide ciclo, grado, colegio, fecha y teléfono.
--    · La tabla guarda esos datos, un folio de seguimiento y el tutor.
--    · El aviso de privacidad queda registrado con fecha y versión.
--    · El sitio público (anon) solo puede crear registros nuevos y limpios.
--    · Control escolar puede anotar seguimiento y convertir al aspirante.
--
--  No crea tablas para formularios que todavía no existen. Si más adelante
--  se agrega un buzón general o una suscripción, se hace en otra migración.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. COLUMNAS NUEVAS
--    `persona_id` y `alumno_id` se llenan hasta que el aspirante se convierte
--    en alumno. Así el buzón conserva el dato original y no duplica personas.
-- ----------------------------------------------------------------------------
alter table public.aspirantes
  add column if not exists folio                  text,
  add column if not exists tutor_nombre           text,
  add column if not exists tutor_telefono         text,
  add column if not exists tutor_correo           text,
  add column if not exists turno_interes          public.turno_grupo,
  add column if not exists escuela_secundaria_id  smallint references public.escuelas_secundaria(id) on delete set null,
  add column if not exists como_se_entero         text,
  add column if not exists notas                  text,
  add column if not exists acepta_privacidad_en   timestamptz,
  add column if not exists aviso_privacidad_version text,
  add column if not exists ip                     inet,
  add column if not exists user_agent             text,
  add column if not exists persona_id             uuid references public.personas(id) on delete set null,
  add column if not exists alumno_id              uuid references public.alumnos(persona_id) on delete set null,
  add column if not exists convertido_en          timestamptz,
  add column if not exists ultimo_contacto_en     date,
  add column if not exists proximo_contacto_en    date;

-- Teléfono solo con dígitos, para buscar y comparar sin importar el formato.
alter table public.aspirantes
  add column if not exists telefono_digitos text
  generated always as (regexp_replace(telefono, '\D', '', 'g')) stored;

comment on column public.aspirantes.folio is
  'Folio legible para seguimiento: ASP-2026-00001.';
comment on column public.aspirantes.persona_id is
  'Se llena al convertir el aspirante en persona/alumno.';
comment on column public.aspirantes.alumno_id is
  'Se llena junto con convertido_en cuando termina la conversión.';

-- ----------------------------------------------------------------------------
-- 2. FOLIO AUTOMÁTICO
--    security definer para que el sitio anónimo pueda insertar aunque no
--    tenga permisos sobre la secuencia.
-- ----------------------------------------------------------------------------
create sequence if not exists public.aspirantes_folio_seq;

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

drop trigger if exists tr_aspirantes_folio on public.aspirantes;
create trigger tr_aspirantes_folio
before insert on public.aspirantes
for each row execute function public.asignar_folio_aspirante();

-- ----------------------------------------------------------------------------
-- 3. FECHA DEL CONSENTIMIENTO
--    No se confía en que el formulario mande la fecha: la pone la base.
-- ----------------------------------------------------------------------------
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

drop trigger if exists tr_aspirantes_privacidad on public.aspirantes;
create trigger tr_aspirantes_privacidad
before insert or update of acepta_privacidad on public.aspirantes
for each row execute function public.marcar_privacidad_aspirante();

-- ----------------------------------------------------------------------------
-- 4. VALIDACIONES
--    La base es la última barrera, aunque el formulario también valide.
-- ----------------------------------------------------------------------------
alter table public.aspirantes drop constraint if exists ck_aspirante_telefono;
alter table public.aspirantes add constraint ck_aspirante_telefono
  check (length(regexp_replace(telefono, '\D', '', 'g')) between 10 and 15);

alter table public.aspirantes drop constraint if exists ck_aspirante_tutor_telefono;
alter table public.aspirantes add constraint ck_aspirante_tutor_telefono
  check (tutor_telefono is null
         or length(regexp_replace(tutor_telefono, '\D', '', 'g')) between 10 and 15);

alter table public.aspirantes drop constraint if exists ck_aspirante_correo;
alter table public.aspirantes add constraint ck_aspirante_correo
  check (correo is null or correo ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$');

alter table public.aspirantes drop constraint if exists ck_aspirante_ciclo;
alter table public.aspirantes add constraint ck_aspirante_ciclo
  check (ciclo_interes is null or ciclo_interes ~ '^\d{4}-\d{4}$');

alter table public.aspirantes drop constraint if exists ck_aspirante_conversion;
alter table public.aspirantes add constraint ck_aspirante_conversion
  check (
    (alumno_id is null and convertido_en is null)
    or
    (alumno_id is not null and convertido_en is not null)
  );

alter table public.aspirantes drop constraint if exists ck_aspirante_inscrito;
alter table public.aspirantes add constraint ck_aspirante_inscrito
  check (alumno_id is null or estado = 'inscrito');

-- ----------------------------------------------------------------------------
-- 5. ÍNDICES DE BÚSQUEDA Y DEDUPLICACIÓN
-- ----------------------------------------------------------------------------
create unique index if not exists ux_aspirantes_folio
  on public.aspirantes (folio) where folio is not null;

create index if not exists ix_aspirantes_correo
  on public.aspirantes (lower(correo)) where correo is not null;

create index if not exists ix_aspirantes_telefono_digitos
  on public.aspirantes (telefono_digitos);

create index if not exists ix_aspirantes_persona
  on public.aspirantes (persona_id) where persona_id is not null;

create index if not exists ix_aspirantes_alumno
  on public.aspirantes (alumno_id) where alumno_id is not null;

-- ----------------------------------------------------------------------------
-- 6. PERMISO DE ENTRADA DEL SITIO
--    anon: solo registros nuevos, con privacidad aceptada y datos mínimos.
--    administración: puede capturar un lead telefónico o presencial.
--    El resto de roles no inserta.
-- ----------------------------------------------------------------------------
drop policy if exists aspirantes_registro_publico on public.aspirantes;
create policy aspirantes_registro_publico on public.aspirantes
  for insert to anon, authenticated
  with check (
    public.es_administrativo()
    or (
      acepta_privacidad
      and estado = 'nuevo'
      and asignado_a is null
      and persona_id is null
      and alumno_id is null
      and convertido_en is null
      and notas is null
      and ultimo_contacto_en is null
      and proximo_contacto_en is null
      and origen in ('contacto', 'aspirantes', 'redes')
      and length(btrim(nombre)) > 0
      and length(btrim(apellidos)) > 0
      and length(regexp_replace(telefono, '\D', '', 'g')) between 10 and 15
      and (correo is null or correo ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')
      and (grado_interes is null or grado_interes between 1 and 3)
    )
  );

-- ----------------------------------------------------------------------------
-- 7. SEGUIMIENTO DEL ASPIRANTE
--    Bitácora de llamadas, mensajes y visitas. No sustituye al estado:
--    lo complementa para saber qué se hizo y cuándo.
-- ----------------------------------------------------------------------------
create table if not exists public.seguimiento_aspirante (
  id                uuid primary key default gen_random_uuid(),
  aspirante_id      uuid not null references public.aspirantes(id) on delete cascade,
  fecha             timestamptz not null default now(),
  canal             text not null,          -- llamada, whatsapp, correo, visita…
  nota              text not null,
  estado_anterior   public.estado_aspirante,
  estado_nuevo      public.estado_aspirante,
  proximo_contacto  date,
  registrado_por    uuid references public.perfiles(id) on delete set null,
  creado_en         timestamptz not null default now()
);

create index if not exists ix_seguimiento_aspirante
  on public.seguimiento_aspirante (aspirante_id, fecha desc);

alter table public.seguimiento_aspirante enable row level security;

drop policy if exists seguimiento_aspirante_admin on public.seguimiento_aspirante;
create policy seguimiento_aspirante_admin on public.seguimiento_aspirante
  for all to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

grant select, insert, update, delete on public.seguimiento_aspirante to authenticated;
grant all on public.seguimiento_aspirante to service_role;

-- ----------------------------------------------------------------------------
-- 8. COMPROBACIÓN
-- ----------------------------------------------------------------------------
select column_name, data_type
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'aspirantes'
   and column_name in ('folio', 'tutor_nombre', 'persona_id', 'alumno_id',
                       'acepta_privacidad_en', 'telefono_digitos')
 order by column_name;

select policyname
  from pg_policies
 where schemaname = 'public' and tablename = 'aspirantes'
 order by policyname;
