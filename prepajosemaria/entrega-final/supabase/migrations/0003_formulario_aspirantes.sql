-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  0003 (opcional) · Buzón del formulario "Apartar lugar"
--
--  Este archivo NO es necesario para consultar la información del alumno.
--  Solo sirve para guardar los envíos del formulario de contacto.html.
--  Si no lo ejecutas, el sitio público sigue funcionando igual.
--
--  Ejecutar después de 0001 y 0002.
-- ============================================================================

do $$ begin
  create type public.estado_aspirante as enum ('nuevo','contactado','documentos','inscrito','descartado');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.origen_aspirante as enum ('contacto','aspirantes','telefono','presencial','redes');
exception when duplicate_object then null; end $$;

create table if not exists public.aspirantes (
  id                uuid primary key default gen_random_uuid(),
  nombre            text not null,
  apellidos         text not null,
  telefono          text not null,
  correo            text,
  fecha_nacimiento  date,
  ciclo_interes     text,                    -- '2026-2027'
  grado_interes     smallint check (grado_interes between 1 and 3),
  colegio           text,
  mensaje           text,
  origen            public.origen_aspirante not null default 'contacto',
  estado            public.estado_aspirante not null default 'nuevo',
  asignado_a        uuid references public.perfiles(id) on delete set null,
  acepta_privacidad boolean not null default false,
  creado_en         timestamptz not null default now(),
  actualizado_en    timestamptz not null default now()
);

create index if not exists ix_aspirantes_creado   on public.aspirantes (creado_en desc);
create index if not exists ix_aspirantes_estado   on public.aspirantes (estado);
create index if not exists ix_aspirantes_telefono on public.aspirantes (telefono);

drop trigger if exists tr_aspirantes_actualizado on public.aspirantes;
create trigger tr_aspirantes_actualizado
before update on public.aspirantes
for each row execute function public.tocar_actualizado();

alter table public.aspirantes enable row level security;

-- El sitio público solo inserta; nunca lee.
drop policy if exists aspirantes_registro_publico on public.aspirantes;
create policy aspirantes_registro_publico on public.aspirantes
  for insert to anon, authenticated
  with check (
    acepta_privacidad
    and length(trim(nombre)) > 0
    and length(trim(telefono)) >= 10
  );

drop policy if exists aspirantes_ver on public.aspirantes;
create policy aspirantes_ver on public.aspirantes
  for select to authenticated
  using (public.es_administrativo());

drop policy if exists aspirantes_editar on public.aspirantes;
create policy aspirantes_editar on public.aspirantes
  for update to authenticated
  using (public.es_administrativo())
  with check (public.es_administrativo());

drop policy if exists aspirantes_borrar on public.aspirantes;
create policy aspirantes_borrar on public.aspirantes
  for delete to authenticated
  using (public.es_administrativo());

grant insert on public.aspirantes to anon;
grant select, insert, update, delete on public.aspirantes to authenticated;
