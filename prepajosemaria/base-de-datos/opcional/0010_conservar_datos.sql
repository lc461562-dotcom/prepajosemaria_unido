-- ============================================================================
--  OPCIONAL · Solo para una base que ya existe con datos (versión anterior del
--  proyecto, migraciones 0001 a 0009). Para una instalación nueva usa
--  01_esquema.sql y 02_catalogos.sql. Ver docs/instalacion.md, sección 6.
-- ============================================================================

-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  0010 · Normalización de la base
--
--  Ejecutar DESPUÉS de 0001 … 0009, UNA sola vez. Conserva todos los datos:
--  los transforma a la estructura nueva y anota en `revision_normalizacion`
--  los casos que conviene revisar a mano.
--
--  ANTES DE EJECUTARLA EN EL PROYECTO REAL: Database → Backups (o un
--  `pg_dump`). Todo corre en una transacción: si algo falla, no cambia nada.
--
--  Qué normaliza:
--    1FN  · personas.apellidos       → apellido_paterno + apellido_materno
--    3FN  · direcciones (colonia, municipio, estado, CP en texto)
--           → catálogos estados → municipios → colonias (con su CP)
--    3FN  · escuelas_secundaria.municipio (texto) → municipio_id
--    Cat. · grupos.aula y horarios.aula → aulas
--         · tutores.ocupacion → ocupaciones
--         · seguimiento_aspirante.canal → canales_contacto
--    ¿De quién es el dato?
--         · aspirantes: nombre, teléfono, correo… → personas y telefonos
--           el tutor del aspirante → personas + tutores
--           ciclo_interes (texto) → ciclo_id;  colegio (texto) → escuela_secundaria_id
--         · alumnos.correo_acceso → se lee de la cuenta (auth.users)
--         · alumnos.fecha_baja / motivo_baja → movimientos_alumno
--         · documentos.aspirante_id / alumno_id → persona_id
--    Redundancia
--         · alumno_grupo.ciclo_id (se sabe por el grupo)
--         · aspirantes.alumno_id (se sabe por la persona)
--         · telefonos.numero_digitos y aspirantes.telefono_digitos (copias calculadas)
--
--  También agrega las funciones que usa el portal para dar de alta en un solo
--  paso (si algo falla no queda nada a medias): registrar_aspirante,
--  registrar_alumno, registrar_docente y correo_acceso_de_matricula.
--
--  Los tipos enum (rol, turno, estados…) se conservan: en PostgreSQL ya son un
--  catálogo cerrado que la base valida.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 0. COMPROBACIONES
-- ----------------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'personas' and column_name = 'apellidos') then
    raise exception 'La migración 0010 ya se aplicó en esta base (personas.apellidos ya no existe).';
  end if;
  if not exists (select 1 from pg_views where schemaname = 'public' and viewname = 'vista_kardex') then
    raise exception 'Falta aplicar 0009_kardex.sql antes de 0010.';
  end if;
end $$;

-- Estado que se asume para municipios que llegan sin estado (escuelas de procedencia).
create temporary table _config on commit drop as select 'Puebla'::text as estado_por_defecto;

-- Las vistas que leen columnas que van a cambiar se vuelven a crear al final.
drop view if exists public.vista_alumno_detalle;
drop view if exists public.vista_horario_alumno;

-- ----------------------------------------------------------------------------
-- 1. FUNCIONES DE TEXTO
-- ----------------------------------------------------------------------------

-- Quita espacios sobrantes; cadena vacía → null.
create or replace function public.texto_limpio(p text)
returns text language sql immutable as $$
  select nullif(btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g')), '');
$$;

-- Clave para comparar sin mayúsculas, acentos ni espacios dobles: «  Centro » = «centro».
create or replace function public.clave_texto(p text)
returns text language sql immutable as $$
  select translate(lower(public.texto_limpio(p)), 'áéíóúüñàèìòù', 'aeiouunaeiou');
$$;

-- «PUEBLA» o «puebla» → «Puebla»; si ya trae mayúsculas y minúsculas se respeta.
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

-- Agrupa partículas con la palabra que sigue: «De la Cruz Pérez» → {De la Cruz, Pérez}.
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

-- «Ramírez Hernández» → (Ramírez, Hernández). dudoso = conviene revisarlo a mano.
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

-- Nombre completo en un solo texto («Rosa María Santos Gil») → nombre y apellidos.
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
-- 2. LISTA DE REVISIÓN
--    Lo que la migración no pudo decidir con seguridad. Revísala y bórrala
--    cuando termines:  drop table public.revision_normalizacion;
-- ----------------------------------------------------------------------------
create table if not exists public.revision_normalizacion (
  id             bigint generated by default as identity primary key,
  tabla          text not null,
  registro_id    text,
  campo          text not null,
  valor_original text,
  valor_nuevo    text,
  motivo         text not null,
  creado_en      timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 3. CATÁLOGOS NUEVOS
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

create table public.aulas (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_aulas_nombre on public.aulas (public.clave_texto(nombre));

create table public.ocupaciones (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_ocupaciones_nombre on public.ocupaciones (public.clave_texto(nombre));

create table public.canales_contacto (
  id     smallint generated by default as identity primary key,
  nombre text not null
);
create unique index ux_canales_contacto_nombre on public.canales_contacto (public.clave_texto(nombre));

insert into public.canales_contacto (nombre) values ('Llamada'), ('WhatsApp'), ('Correo'), ('Visita')
on conflict do nothing;

-- Buscar o crear. Se usan en la migración y en las funciones de alta.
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

-- Municipio que llega solo con su nombre: si existe uno con ese nombre en un solo
-- estado se usa ese; si no, se crea en el estado por defecto.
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

-- Ciclo por su nombre «2027-2028». Si aún no existe se crea inactivo, de agosto a julio.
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

-- ----------------------------------------------------------------------------
-- 4. DOMICILIO
-- ----------------------------------------------------------------------------
alter table public.direcciones add column colonia_id integer references public.colonias(id);

do $$
declare
  d record;
  e smallint;
  m integer;
  c integer;
begin
  for d in select * from public.direcciones loop
    if public.texto_limpio(d.colonia) is null and public.texto_limpio(d.municipio) is null
       and public.texto_limpio(d.estado) is null and public.texto_limpio(d.codigo_postal) is null then
      insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, motivo)
      values ('direcciones', d.id, 'colonia_id', d.calle, 'Domicilio sin colonia, municipio, estado ni CP: queda solo la calle.');
      continue;
    end if;
    e := public.obtener_estado(coalesce(public.texto_limpio(d.estado), '(Sin estado)'));
    m := public.obtener_municipio(coalesce(public.texto_limpio(d.municipio), '(Sin municipio)'), e);
    c := public.obtener_colonia(coalesce(public.texto_limpio(d.colonia), '(Sin colonia)'), d.codigo_postal, m);
    update public.direcciones set colonia_id = c where id = d.id;
    if public.texto_limpio(d.estado) is null or public.texto_limpio(d.municipio) is null or public.texto_limpio(d.colonia) is null then
      insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, valor_nuevo, motivo)
      values ('direcciones', d.id, 'colonia_id',
              concat_ws(' | ', d.colonia, d.municipio, d.estado, d.codigo_postal),
              (select concat_ws(' | ', co.nombre, mu.nombre, es.nombre, co.codigo_postal)
                 from public.colonias co join public.municipios mu on mu.id = co.municipio_id
                 join public.estados es on es.id = mu.estado_id where co.id = c),
              'Domicilio incompleto: se completó con «(Sin …)». Corrígelo cuando tengas el dato.');
    end if;
  end loop;
end $$;

alter table public.direcciones
  drop column colonia,
  drop column municipio,
  drop column estado,
  drop column codigo_postal;

create index ix_direcciones_colonia on public.direcciones (colonia_id);

-- ----------------------------------------------------------------------------
-- 5. PERSONAS: APELLIDOS
-- ----------------------------------------------------------------------------
alter table public.personas
  add column apellido_paterno text,
  add column apellido_materno text;

insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, valor_nuevo, motivo)
select 'personas', p.id, 'apellidos', p.apellidos,
       concat_ws(' / ', s.paterno, coalesce(s.materno, '(sin materno)')),
       'Apellido compuesto o con más de dos partes: revisa cuál es el paterno y cuál el materno.'
  from public.personas p, lateral public.separar_apellidos(p.apellidos) s
 where s.dudoso;

update public.personas
   set apellido_paterno = (public.separar_apellidos(apellidos)).paterno,
       apellido_materno = (public.separar_apellidos(apellidos)).materno;

alter table public.personas
  alter column apellido_paterno set not null,
  drop column apellidos;

create index ix_personas_nombre on public.personas (apellido_paterno, apellido_materno, nombre);

-- ----------------------------------------------------------------------------
-- 6. TELÉFONOS: solo dígitos y sin repetidos
-- ----------------------------------------------------------------------------
alter table public.telefonos drop column if exists numero_digitos;
alter table public.telefonos drop constraint if exists ck_telefono_numero;

update public.telefonos set numero = regexp_replace(numero, '\D', '', 'g') where numero ~ '\D';

with repetidos as (
  select id, row_number() over (partition by persona_id, numero
                                order by es_principal desc, creado_en, id) as n
    from public.telefonos
)
insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, motivo)
select 'telefonos', t.persona_id, 'numero', t.numero, 'Teléfono repetido de la misma persona: se dejó uno.'
  from public.telefonos t join repetidos r on r.id = t.id where r.n > 1;

delete from public.telefonos t
 using (select id, row_number() over (partition by persona_id, numero
                                      order by es_principal desc, creado_en, id) as n
          from public.telefonos) r
 where r.id = t.id and r.n > 1;

alter table public.telefonos
  add constraint ck_telefono_numero check (numero ~ '^[0-9]{7,15}$'),
  add constraint ux_telefonos_persona_numero unique (persona_id, numero);

create index if not exists ix_telefonos_numero on public.telefonos (numero);

-- ----------------------------------------------------------------------------
-- 7. AULAS, OCUPACIONES, CANALES Y ESCUELAS
-- ----------------------------------------------------------------------------
alter table public.grupos   add column aula_id smallint references public.aulas(id);
alter table public.horarios add column aula_id smallint references public.aulas(id);
update public.grupos   set aula_id = public.obtener_catalogo('aulas', aula) where public.texto_limpio(aula) is not null;
update public.horarios set aula_id = public.obtener_catalogo('aulas', aula) where public.texto_limpio(aula) is not null;
alter table public.grupos   drop column aula;
alter table public.horarios drop column aula;

alter table public.tutores add column ocupacion_id smallint references public.ocupaciones(id);
update public.tutores set ocupacion_id = public.obtener_catalogo('ocupaciones', ocupacion) where public.texto_limpio(ocupacion) is not null;
alter table public.tutores drop column ocupacion;

alter table public.seguimiento_aspirante add column canal_id smallint references public.canales_contacto(id);
update public.seguimiento_aspirante set canal_id = public.obtener_catalogo('canales_contacto', coalesce(public.texto_limpio(canal), 'Llamada'));
alter table public.seguimiento_aspirante alter column canal_id set not null, drop column canal;

alter table public.escuelas_secundaria add column municipio_id integer references public.municipios(id);
update public.escuelas_secundaria
   set municipio_id = public.obtener_municipio_por_nombre(municipio, (select estado_por_defecto from _config))
 where public.texto_limpio(municipio) is not null;
alter table public.escuelas_secundaria drop column municipio;

-- ----------------------------------------------------------------------------
-- 8. ALUMNOS: correo de acceso y bajas
-- ----------------------------------------------------------------------------
-- El correo con el que entra el alumno ya está en su cuenta (auth.users).
insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, valor_nuevo, motivo)
select 'alumnos', a.persona_id, 'correo_acceso', a.correo_acceso, u.email,
       case when u.id is null then 'El alumno tenía correo de acceso pero no tiene cuenta: créala desde el portal.'
            else 'El correo de acceso no coincide con el de su cuenta: se usará el de la cuenta.' end
  from public.alumnos a
  left join public.perfiles pf on pf.persona_id = a.persona_id
  left join auth.users u on u.id = pf.id
 where a.correo_acceso is not null
   and (u.id is null or lower(u.email) <> lower(a.correo_acceso));

alter table public.alumnos drop column correo_acceso;

-- La fecha y el motivo de la baja viven en movimientos_alumno.
insert into public.movimientos_alumno (alumno_id, tipo, fecha, motivo)
select a.persona_id,
       case a.estado when 'egresado' then 'egreso'::public.tipo_movimiento
                     when 'baja_definitiva' then 'baja_definitiva'::public.tipo_movimiento
                     else 'baja_temporal'::public.tipo_movimiento end,
       a.fecha_baja, a.motivo_baja
  from public.alumnos a
 where (a.fecha_baja is not null or a.motivo_baja is not null)
   and not exists (select 1 from public.movimientos_alumno m
                    where m.alumno_id = a.persona_id
                      and m.tipo in ('baja_temporal', 'baja_definitiva', 'egreso')
                      and m.fecha = coalesce(a.fecha_baja, m.fecha));

alter table public.alumnos drop column fecha_baja, drop column motivo_baja;

-- ----------------------------------------------------------------------------
-- 9. ALUMNO_GRUPO: el ciclo se sabe por el grupo
-- ----------------------------------------------------------------------------
alter table public.alumno_grupo drop column ciclo_id;          -- también quita la llave (grupo_id, ciclo_id)
alter table public.grupos drop constraint if exists grupos_id_ciclo_id_key;
alter table public.alumno_grupo
  add constraint alumno_grupo_grupo_id_fkey foreign key (grupo_id) references public.grupos(id) on delete restrict;

-- Un alumno solo puede estar activo en un grupo por ciclo.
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

drop trigger if exists tr_alumno_grupo_un_activo on public.alumno_grupo;
create trigger tr_alumno_grupo_un_activo
before insert or update of alumno_id, grupo_id, activo on public.alumno_grupo
for each row execute function public.validar_alumno_grupo();

-- ----------------------------------------------------------------------------
-- 10. ASPIRANTES: sus datos personales viven en personas
-- ----------------------------------------------------------------------------
drop policy if exists aspirantes_registro_publico on public.aspirantes;
revoke insert on public.aspirantes from anon;

alter table public.aspirantes
  add column tutor_id uuid references public.tutores(persona_id) on delete set null,
  add column ciclo_id uuid references public.ciclos_escolares(id) on delete set null;

do $$
declare
  a        record;
  s        record;
  v_pers   uuid;
  v_tutor  uuid;
  v_celular smallint := (select id from public.tipos_telefono where nombre = 'Celular');
  v_tel    text;
begin
  for a in select * from public.aspirantes loop
    v_pers := a.persona_id;

    -- 10.1 El aspirante como persona
    if v_pers is null then
      s := public.separar_apellidos(a.apellidos);
      insert into public.personas (nombre, apellido_paterno, apellido_materno, correo, fecha_nacimiento)
      values (coalesce(public.texto_limpio(a.nombre), '(sin nombre)'), s.paterno, s.materno,
              lower(public.texto_limpio(a.correo)), a.fecha_nacimiento)
      returning id into v_pers;
      if s.dudoso then
        insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, valor_nuevo, motivo)
        values ('personas', v_pers, 'apellidos', a.apellidos, concat_ws(' / ', s.paterno, coalesce(s.materno, '(sin materno)')),
                'Aspirante ' || coalesce(a.folio, '') || ': apellido compuesto, revisa paterno y materno.');
      end if;
    end if;

    v_tel := regexp_replace(coalesce(a.telefono, ''), '\D', '', 'g');
    if v_tel ~ '^[0-9]{7,15}$' then
      insert into public.telefonos (persona_id, tipo_telefono_id, numero, es_principal)
      values (v_pers, v_celular, v_tel,
              not exists (select 1 from public.telefonos t where t.persona_id = v_pers and t.es_principal))
      on conflict (persona_id, numero) do nothing;
    end if;

    -- 10.2 Su tutor
    v_tutor := null;
    if public.texto_limpio(a.tutor_nombre) is not null then
      s := public.separar_nombre_completo(a.tutor_nombre);
      insert into public.personas (nombre, apellido_paterno, apellido_materno, correo)
      values (s.nombre, s.paterno, s.materno, lower(public.texto_limpio(a.tutor_correo)))
      returning id into v_tutor;
      insert into public.tutores (persona_id) values (v_tutor);
      v_tel := regexp_replace(coalesce(a.tutor_telefono, ''), '\D', '', 'g');
      if v_tel ~ '^[0-9]{7,15}$' then
        insert into public.telefonos (persona_id, tipo_telefono_id, numero, es_principal)
        values (v_tutor, v_celular, v_tel, true);
      end if;
      insert into public.revision_normalizacion (tabla, registro_id, campo, valor_original, valor_nuevo, motivo)
      values ('personas', v_tutor, 'nombre', a.tutor_nombre, concat_ws(' / ', s.nombre, s.paterno, s.materno),
              'Tutor del aspirante ' || coalesce(a.folio, '') || ': el nombre venía en un solo texto, revisa nombre y apellidos.');
    end if;

    update public.aspirantes
       set persona_id = v_pers,
           tutor_id   = v_tutor,
           ciclo_id   = public.obtener_ciclo(a.ciclo_interes),
           escuela_secundaria_id = coalesce(a.escuela_secundaria_id, public.obtener_escuela(a.colegio))
     where id = a.id;
  end loop;
end $$;

alter table public.aspirantes
  drop column nombre,
  drop column apellidos,
  drop column telefono_digitos,
  drop column telefono,
  drop column correo,
  drop column fecha_nacimiento,
  drop column ciclo_interes,
  drop column colegio,
  drop column tutor_nombre,
  drop column tutor_telefono,
  drop column tutor_correo,
  drop column alumno_id;

alter table public.aspirantes drop constraint if exists aspirantes_persona_id_fkey;
alter table public.aspirantes
  alter column persona_id set not null,
  add constraint aspirantes_persona_id_fkey foreign key (persona_id) references public.personas(id) on delete cascade,
  add constraint ck_aspirante_convertido check (convertido_en is null or estado = 'inscrito');

create index if not exists ix_aspirantes_persona on public.aspirantes (persona_id);
create index if not exists ix_aspirantes_ip on public.aspirantes (ip, creado_en);

-- ----------------------------------------------------------------------------
-- 11. DOCUMENTOS: pertenecen a una persona (aspirante o alumno)
-- ----------------------------------------------------------------------------
alter table public.documentos add column persona_id uuid references public.personas(id) on delete cascade;
update public.documentos d
   set persona_id = coalesce(d.alumno_id, (select a.persona_id from public.aspirantes a where a.id = d.aspirante_id));
alter table public.documentos
  alter column persona_id set not null,
  drop column aspirante_id,
  drop column alumno_id;
create index ix_documentos_persona on public.documentos (persona_id);

-- ----------------------------------------------------------------------------
-- 12. FUNCIONES DE SEGURIDAD QUE LEÍAN COLUMNAS QUE CAMBIARON
-- ----------------------------------------------------------------------------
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

-- Correo con el que inicia sesión el alumno (lo usa el portal para entrar con matrícula).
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
-- 13. DOMICILIO EN UN SOLO PASO
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 14. ALTAS EN UN SOLO PASO (todo o nada)
-- ----------------------------------------------------------------------------

-- Formulario público «Apartar lugar». Lo puede llamar el sitio sin sesión (anon).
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

-- Alta de alumno: persona, domicilio, teléfono, alumno, cuenta, grupo y tutor.
-- La cuenta de Supabase Auth la crea el portal antes y manda su id en «perfil_id».
-- Si viene «aspirante_id», se reutiliza la persona del aspirante (no se duplica).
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

-- Alta de docente: persona, docente y (si ya se creó la cuenta) su perfil.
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
-- 15. VISTAS
-- ----------------------------------------------------------------------------
create view public.vista_alumno_detalle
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

create view public.vista_horario_alumno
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

-- Aspirantes con sus datos personales (solo administración: RLS de aspirantes).
create view public.vista_aspirantes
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
-- 16. SEGURIDAD Y PERMISOS
-- ----------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['estados','municipios','colonias','aulas','ocupaciones','canales_contacto'] loop
    execute format('alter table public.%I enable row level security;', t);
    execute format('drop policy if exists %1$s_ver on public.%1$I;', t);
    execute format('create policy %1$s_ver on public.%1$I for select to authenticated using (true);', t);
    execute format('drop policy if exists %1$s_admin on public.%1$I;', t);
    execute format('create policy %1$s_admin on public.%1$I for all to authenticated
                      using (public.es_administrativo()) with check (public.es_administrativo());', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated;', t);
    execute format('grant all on public.%I to service_role;', t);
  end loop;
end $$;

alter table public.revision_normalizacion enable row level security;
drop policy if exists revision_normalizacion_admin on public.revision_normalizacion;
create policy revision_normalizacion_admin on public.revision_normalizacion
  for all to authenticated using (public.es_administrativo()) with check (public.es_administrativo());
grant select, delete on public.revision_normalizacion to authenticated;
grant all on public.revision_normalizacion to service_role;

grant usage, select on all sequences in schema public to authenticated, service_role;

-- La llave de servidor (service_role) necesita todas las tablas. Antes de 0010
-- no tenía permiso sobre `aspirantes`, y el límite de registros por hora de
-- contacto.php fallaba sin avisar.
grant all on all tables in schema public to service_role;

grant select on public.vista_alumno_detalle, public.vista_horario_alumno, public.vista_aspirantes to authenticated;
grant select on public.vista_alumno_detalle, public.vista_horario_alumno, public.vista_aspirantes to service_role;

-- Funciones internas: nadie las llama directo desde el sitio.
revoke all on function public.obtener_estado(text), public.obtener_municipio(text, smallint),
  public.obtener_colonia(text, text, integer), public.obtener_catalogo(text, text),
  public.obtener_municipio_por_nombre(text, text), public.obtener_escuela(text), public.obtener_ciclo(text),
  public.crear_direccion(text, text, text, text, text, text, text, text),
  public.registrar_alumno(jsonb), public.registrar_docente(jsonb), public.correo_acceso_de_matricula(text)
  from public, anon, authenticated;

grant execute on function public.obtener_estado(text), public.obtener_municipio(text, smallint),
  public.obtener_colonia(text, text, integer), public.obtener_catalogo(text, text),
  public.obtener_municipio_por_nombre(text, text), public.obtener_escuela(text), public.obtener_ciclo(text),
  public.crear_direccion(text, text, text, text, text, text, text, text),
  public.registrar_alumno(jsonb), public.registrar_docente(jsonb), public.correo_acceso_de_matricula(text)
  to service_role;

-- El formulario público solo puede registrar aspirantes por medio de esta función.
revoke all on function public.registrar_aspirante(jsonb) from public;
grant execute on function public.registrar_aspirante(jsonb) to anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 17. COMPROBACIÓN (todas las filas deben decir ok = true)
-- ----------------------------------------------------------------------------
select 'personas tiene apellido_paterno y apellido_materno' as prueba,
       (select count(*) from information_schema.columns
         where table_schema = 'public' and table_name = 'personas'
           and column_name in ('apellido_paterno', 'apellido_materno')) = 2 as ok
union all
select 'direcciones apunta a colonias',
       exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'direcciones' and column_name = 'colonia_id')
union all
select 'todos los aspirantes son personas',
       not exists (select 1 from public.aspirantes where persona_id is null)
union all
select 'catálogos nuevos (6)',
       (select count(*) from information_schema.tables where table_schema = 'public'
         and table_name in ('estados','municipios','colonias','aulas','ocupaciones','canales_contacto')) = 6
union all
select 'vistas del portal (6)',
       (select count(*) from pg_views where schemaname = 'public'
         and viewname in ('vista_alumno_detalle','vista_horario_alumno','vista_boleta',
                          'vista_asistencia_resumen','vista_kardex','vista_aspirantes')) = 6
union all
select 'casos para revisar a mano: ' || (select count(*) from public.revision_normalizacion), true;

commit;
