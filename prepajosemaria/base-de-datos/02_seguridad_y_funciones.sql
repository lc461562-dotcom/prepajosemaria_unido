-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  02 · SEGURIDAD Y FUNCIONES (lo que pide Supabase para el portal)
--
--  Ejecutar DESPUÉS de 01_tablas.sql. Agrega lo que no es "tabla" pero que el
--  portal necesita para funcionar de forma segura:
--
--    · Funciones: reglas que se ejecutan dentro de la base, por ejemplo dar de
--      alta a un alumno completo en un solo paso (si algo falla, no se guarda nada).
--    · Triggers: reglas automáticas al insertar o editar (sin choques de horario,
--      el folio del aspirante, la fecha de actualización…).
--    · Vistas: consultas guardadas que lee el portal (boleta, horario, kardex…).
--    · RLS (seguridad por filas): cada cuenta solo ve las filas que le tocan.
--    · Permisos (grant / revoke): qué puede hacer cada tipo de usuario.
--
--  Dentro de las funciones se escribe public.tabla a propósito: las funciones
--  «security definer» corren con más permisos, y nombrar el esquema evita que
--  se use una tabla falsa con el mismo nombre en otro esquema.
--
--  Orden del archivo:
--     1. Funciones de texto       5. Triggers
--     2. Índices de nombres       6. Vistas
--     3. Funciones de seguridad   7. Seguridad por filas (RLS)
--     4. Funciones de alta        8. Permisos
-- ============================================================================

grant usage on schema public to anon, authenticated, service_role;
grant all   on schema public to postgres, service_role;


-- ----------------------------------------------------------------------------
-- 1. FUNCIONES DE TEXTO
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
-- 2. ÍNDICES DE NOMBRES
--    Impiden repetir un nombre aunque cambien mayúsculas, acentos o espacios
--    («Centro» y «centro »). Usan clave_texto(), por eso van después de ella.
-- ----------------------------------------------------------------------------

create unique index ux_ocupaciones_nombre on public.ocupaciones (public.clave_texto(nombre));
create unique index ux_aulas_nombre on public.aulas (public.clave_texto(nombre));
create unique index ux_canales_contacto_nombre on public.canales_contacto (public.clave_texto(nombre));
create unique index ux_estados_nombre on public.estados (public.clave_texto(nombre));
create unique index ux_municipios_nombre on public.municipios (id_estado, public.clave_texto(nombre));
create unique index ux_colonias_nombre
  on public.colonias (id_municipio, public.clave_texto(nombre), coalesce(codigo_postal, ''));


-- ----------------------------------------------------------------------------
-- 3. FUNCIONES DE SEGURIDAD
--    security definer: consultan perfiles aunque quien pregunta no pueda leerlos.
--    search_path fijo para evitar ataques de esquema.
-- ----------------------------------------------------------------------------

create or replace function public.rol_actual()
returns public.rol_usuario
language sql stable security definer set search_path = public, pg_temp
as $$
  select rol from public.perfiles where id_perfil = auth.uid() and activo;
$$;

create or replace function public.es_administrativo()
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select coalesce(
    (select rol in ('admin','control_escolar')
       from public.perfiles where id_perfil = auth.uid() and activo),
    false
  );
$$;

create or replace function public.persona_actual()
returns uuid
language sql stable security definer set search_path = public, pg_temp
as $$
  select id_persona from public.perfiles where id_perfil = auth.uid() and activo;
$$;

create or replace function public.alumno_actual()
returns uuid
language sql stable security definer set search_path = public, pg_temp
as $$
  select p.id_persona
    from public.perfiles p
    join public.alumnos a on a.id_alumno = p.id_persona
   where p.id_perfil = auth.uid()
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
            where at.id_alumno = p_alumno
              and at.id_tutor = public.persona_actual()
              and at.puede_ver_calificaciones
         )
      or exists (
           select 1
             from public.alumno_grupo ag
             join public.grupos g on g.id_grupo = ag.id_grupo
             join public.ciclos_escolares ce on ce.id_ciclo_escolar = g.id_ciclo_escolar and ce.activo
             join public.asignaciones a on a.id_grupo = ag.id_grupo
            where ag.id_alumno = p_alumno
              and ag.activo
              and a.id_docente = public.persona_actual()
         );
$$;

create or replace function public.puede_ver_persona(p_persona uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select public.es_administrativo()
      or p_persona = public.persona_actual()
      or (exists (select 1 from public.alumnos a where a.id_alumno = p_persona)
          and public.puede_ver_alumno(p_persona))
      or exists (
           select 1
             from public.alumno_tutor at
            where at.id_tutor = p_persona
              and public.puede_ver_alumno(at.id_alumno)
         );
$$;

create or replace function public.docente_imparte(p_asignacion uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.asignaciones a
     where a.id_asignacion = p_asignacion
       and a.id_docente = public.persona_actual()
  );
$$;

create or replace function public.directorio_docentes()
returns table (id_docente uuid, nombre text, apellidos text, area text, correo text)
language sql stable security definer set search_path = public, pg_temp
as $$
  select d.id_docente, p.nombre, concat_ws(' ', p.apellido_paterno, p.apellido_materno), ar.nombre, p.correo
    from public.docentes d
    join public.personas p on p.id_persona = d.id_docente
    left join public.areas ar on ar.id_area = d.id_area
   where auth.uid() is null
      or exists (select 1 from public.perfiles pf where pf.id_perfil = auth.uid() and pf.activo);
$$;

create or replace function public.correo_acceso_de_matricula(p_matricula text)
returns text
language sql stable security definer set search_path = public, auth, pg_temp
as $$
  select u.email::text
    from public.alumnos a
    join public.perfiles pf on pf.id_persona = a.id_alumno and pf.activo
    join auth.users u on u.id = pf.id_perfil
   where upper(a.matricula) = upper(btrim(p_matricula))
   limit 1;
$$;


-- ----------------------------------------------------------------------------
-- 4. FUNCIONES DE ALTA Y CATÁLOGOS
--    obtener_*: buscan un valor del catálogo y, si no existe, lo crean.
--    registrar_*: dan de alta en un solo paso (si algo falla, no queda nada a medias).
-- ----------------------------------------------------------------------------

create or replace function public.obtener_estado(p_nombre text)
returns smallint language plpgsql as $$
declare v smallint;
begin
  if public.texto_limpio(p_nombre) is null then return null; end if;
  select id_estado into v from public.estados where public.clave_texto(nombre) = public.clave_texto(p_nombre);
  if v is null then
    insert into public.estados (nombre) values (public.nombre_propio(p_nombre)) returning id_estado into v;
  end if;
  return v;
end $$;

create or replace function public.obtener_municipio(p_nombre text, p_estado smallint)
returns integer language plpgsql as $$
declare v integer;
begin
  if public.texto_limpio(p_nombre) is null or p_estado is null then return null; end if;
  select id_municipio into v from public.municipios
   where id_estado = p_estado and public.clave_texto(nombre) = public.clave_texto(p_nombre);
  if v is null then
    insert into public.municipios (id_estado, nombre) values (p_estado, public.nombre_propio(p_nombre)) returning id_municipio into v;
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
  select id_colonia into v from public.colonias
   where id_municipio = p_municipio
     and public.clave_texto(nombre) = public.clave_texto(p_nombre)
     and coalesce(codigo_postal, '') = coalesce(cp, '');
  if v is null then
    insert into public.colonias (id_municipio, nombre, codigo_postal)
    values (p_municipio, public.nombre_propio(p_nombre), cp) returning id_colonia into v;
  end if;
  return v;
end $$;

create or replace function public.obtener_catalogo(p_tabla text, p_nombre text)
returns smallint language plpgsql as $$
declare
  v      smallint;
  llave  text := case p_tabla
                   when 'aulas'            then 'id_aula'
                   when 'ocupaciones'      then 'id_ocupacion'
                   when 'canales_contacto' then 'id_canal_contacto'
                 end;
begin
  if llave is null then
    raise exception 'Catálogo no permitido: %', p_tabla;
  end if;
  if public.texto_limpio(p_nombre) is null then return null; end if;
  execute format('select %I from public.%I where public.clave_texto(nombre) = public.clave_texto($1)', llave, p_tabla)
    into v using p_nombre;
  if v is null then
    execute format('insert into public.%I (nombre) values (public.nombre_propio($1)) returning %I', p_tabla, llave)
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
  select count(*), min(id_municipio) into n, v from public.municipios where public.clave_texto(nombre) = public.clave_texto(p_nombre);
  if n = 1 then return v; end if;
  return public.obtener_municipio(p_nombre, public.obtener_estado(p_estado_defecto));
end $$;

create or replace function public.obtener_escuela(p_nombre text)
returns smallint language plpgsql as $$
declare v smallint;
begin
  if public.texto_limpio(p_nombre) is null then return null; end if;
  select id_escuela_secundaria into v from public.escuelas_secundaria
   where public.clave_texto(nombre) = public.clave_texto(p_nombre)
   order by id_escuela_secundaria limit 1;
  if v is null then
    insert into public.escuelas_secundaria (nombre) values (public.texto_limpio(p_nombre)) returning id_escuela_secundaria into v;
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
  select id_ciclo_escolar into v from public.ciclos_escolares where nombre = p_nombre;
  if v is null then
    a1 := split_part(p_nombre, '-', 1)::int;
    if split_part(p_nombre, '-', 2)::int <> a1 + 1 then return null; end if;
    insert into public.ciclos_escolares (nombre, fecha_inicio, fecha_fin, activo)
    values (p_nombre, make_date(a1, 8, 1), make_date(a1 + 1, 7, 31), false)
    returning id_ciclo_escolar into v;
  end if;
  return v;
end $$;

create or replace function public.crear_direccion(
  p_calle text, p_numero_exterior text, p_numero_interior text,
  p_colonia text, p_municipio text, p_estado text, p_cp text, p_referencias text default null)
returns uuid language plpgsql as $$
declare
  v_col integer;
  v_direccion  uuid;
begin
  if public.texto_limpio(p_calle) is null then return null; end if;
  if public.texto_limpio(p_colonia) is not null or public.texto_limpio(p_municipio) is not null
     or public.texto_limpio(p_estado) is not null or public.texto_limpio(p_cp) is not null then
    v_col := public.obtener_colonia(
      coalesce(public.texto_limpio(p_colonia), '(Sin colonia)'), p_cp,
      public.obtener_municipio(coalesce(public.texto_limpio(p_municipio), '(Sin municipio)'),
        public.obtener_estado(coalesce(public.texto_limpio(p_estado), 'Puebla'))));
  end if;
  insert into public.direcciones (calle, numero_exterior, numero_interior, id_colonia, referencias)
  values (public.texto_limpio(p_calle), public.texto_limpio(p_numero_exterior),
          public.texto_limpio(p_numero_interior), v_col, public.texto_limpio(p_referencias))
  returning id_direccion into v_direccion;
  return v_direccion;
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
  v_origen  public.origen_aspirante;
  v_ip      inet;
  v_persona uuid;
  v_folio   text;
begin
  begin
    v_nac := nullif(p->>'fecha_nacimiento', '')::date;
    v_grado := nullif(p->>'grado_interes', '')::smallint;
    v_ip := nullif(p->>'ip', '')::inet;
    v_origen := coalesce(nullif(p->>'origen', ''), 'formulario_contacto')::public.origen_aspirante;
  exception when others then
    raise exception 'Datos no válidos' using errcode = '22023';
  end;

  if coalesce((p->>'acepta_privacidad')::boolean, false) is not true
     or v_nombre is null or v_pat is null
     or v_tel !~ '^[0-9]{10,15}$'
     or (v_correo is not null and v_correo !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')
     or (v_grado is not null and v_grado not between 1 and 3)
     or v_origen not in ('formulario_contacto', 'pagina_aspirantes', 'redes')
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
  returning id_persona into v_persona;

  insert into public.telefonos (id_persona, id_tipo_telefono, numero, es_principal)
  values (v_persona, (select id_tipo_telefono from public.tipos_telefono where nombre = 'Celular'), v_tel, true);

  insert into public.aspirantes (id_persona, id_ciclo_escolar, grado_interes, id_escuela_secundaria, mensaje, origen, estado,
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
  v_grupo    uuid := nullif(p->>'id_grupo', '')::uuid;
  v_ciclo    uuid;
  v_celular  smallint := (select id_tipo_telefono from public.tipos_telefono where nombre = 'Celular');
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

  if nullif(p->>'id_aspirante', '') is not null then
    select * into v_asp from public.aspirantes where id_aspirante = (p->>'id_aspirante')::uuid for update;
    if not found then
      raise exception 'No se encontró el aspirante' using errcode = 'P0002';
    end if;
    v_persona := v_asp.id_persona;
    update public.personas
       set nombre = v_nombre, apellido_paterno = v_pat,
           apellido_materno = public.texto_limpio(p->>'apellido_materno'),
           curp = coalesce(nullif(upper(p->>'curp'), ''), curp),
           fecha_nacimiento = coalesce(nullif(p->>'fecha_nacimiento', '')::date, fecha_nacimiento),
           correo = coalesce(lower(public.texto_limpio(p->>'correo')), correo),
           id_direccion = coalesce(v_dir, id_direccion)
     where id_persona = v_persona;
  else
    insert into public.personas (nombre, apellido_paterno, apellido_materno, curp, fecha_nacimiento, correo, id_direccion)
    values (v_nombre, v_pat, public.texto_limpio(p->>'apellido_materno'), nullif(upper(p->>'curp'), ''),
            nullif(p->>'fecha_nacimiento', '')::date, lower(public.texto_limpio(p->>'correo')), v_dir)
    returning id_persona into v_persona;
  end if;

  if v_tel <> '' then
    insert into public.telefonos (id_persona, id_tipo_telefono, numero, es_principal)
    values (v_persona, v_celular, v_tel,
            not exists (select 1 from public.telefonos t where t.id_persona = v_persona and t.es_principal))
    on conflict (id_persona, numero) do nothing;
  end if;

  insert into public.alumnos (id_alumno, matricula, fecha_ingreso, id_escuela_secundaria)
  values (v_persona, upper(public.texto_limpio(p->>'matricula')), current_date, v_asp.id_escuela_secundaria);

  if nullif(p->>'id_perfil', '') is not null then
    insert into public.perfiles (id_perfil, id_persona, rol, debe_cambiar_contrasena)
    values ((p->>'id_perfil')::uuid, v_persona, 'alumno', true);
  end if;

  if v_grupo is not null then
    select id_ciclo_escolar into v_ciclo from public.grupos where id_grupo = v_grupo;
    if v_ciclo is null then
      raise exception 'No se encontró el grupo elegido' using errcode = 'P0002';
    end if;
    insert into public.alumno_grupo (id_alumno, id_grupo) values (v_persona, v_grupo);
  end if;

  insert into public.movimientos_alumno (id_alumno, id_ciclo_escolar, tipo, id_grupo_nuevo, id_registrado_por)
  values (v_persona, v_ciclo, 'alta', v_grupo, nullif(p->>'id_registrado_por', '')::uuid);

  -- Tutor: el que se capturó en el formulario o, si no, el que traía el aspirante.
  if public.texto_limpio(p->>'tutor_nombre') is not null and public.texto_limpio(p->>'tutor_apellido_paterno') is not null then
    insert into public.personas (nombre, apellido_paterno, apellido_materno)
    values (public.texto_limpio(p->>'tutor_nombre'), public.texto_limpio(p->>'tutor_apellido_paterno'),
            public.texto_limpio(p->>'tutor_apellido_materno'))
    returning id_persona into v_tutor;
    insert into public.tutores (id_tutor) values (v_tutor);
    if v_ttel <> '' then
      insert into public.telefonos (id_persona, id_tipo_telefono, numero, es_principal)
      values (v_tutor, v_celular, v_ttel, true);
    end if;
  else
    v_tutor := v_asp.id_tutor;
  end if;

  if v_tutor is not null then
    insert into public.alumno_tutor (id_alumno, id_tutor, id_parentesco, contacto_principal)
    values (v_persona, v_tutor,
            (select id_parentesco from public.parentescos where public.clave_texto(nombre) = public.clave_texto(p->>'parentesco')),
            true);
  end if;

  if v_asp.id_aspirante is not null then
    update public.aspirantes set estado = 'inscrito', convertido_en = now() where id_aspirante = v_asp.id_aspirante;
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
  returning id_persona into v_persona;

  insert into public.docentes (id_docente, cedula_profesional, id_area)
  values (v_persona, public.texto_limpio(p->>'cedula_profesional'),
          (select id_area from public.areas where public.clave_texto(nombre) = public.clave_texto(p->>'area')));

  if nullif(p->>'id_perfil', '') is not null then
    insert into public.perfiles (id_perfil, id_persona, rol, debe_cambiar_contrasena)
    values ((p->>'id_perfil')::uuid, v_persona, 'docente', true);
  end if;
  return v_persona;
end $$;


-- ----------------------------------------------------------------------------
-- 5. TRIGGERS
-- ----------------------------------------------------------------------------

create or replace function public.proteger_perfil()
returns trigger
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and not public.es_administrativo() then
    new.rol        := old.rol;
    new.activo     := old.activo;
    new.id_persona := old.id_persona;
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
  select a.id_grupo, a.id_docente
    into v_grupo, v_docente
    from public.asignaciones a
   where a.id_asignacion = new.id_asignacion;

  if v_grupo is null then
    return new;  -- la llave foránea dará el error correspondiente
  end if;

  if exists (
    select 1
      from public.horarios h
      join public.asignaciones a on a.id_asignacion = h.id_asignacion
     where h.id_horario <> new.id_horario
       and h.dia_semana = new.dia_semana
       and h.hora_inicio < new.hora_fin
       and h.hora_fin > new.hora_inicio
       and (
         a.id_grupo = v_grupo
         or (v_docente is not null and a.id_docente = v_docente)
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
  select g.id_ciclo_escolar
    into v_ciclo_asignacion
    from public.asignaciones a
    join public.grupos g on g.id_grupo = a.id_grupo
   where a.id_asignacion = new.id_asignacion;

  select pe.id_ciclo_escolar
    into v_ciclo_periodo
    from public.periodos_evaluacion pe
   where pe.id_periodo_evaluacion = new.id_periodo_evaluacion;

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
  select semestre into v_sem_grupo   from public.grupos   where id_grupo = new.id_grupo;
  select semestre into v_sem_materia from public.materias where id_materia = new.id_materia;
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
      new.id_alumno     := old.id_alumno;
      new.id_asignacion := old.id_asignacion;
      if tg_table_name = 'calificaciones' then
        new.id_periodo_evaluacion := old.id_periodo_evaluacion;
      end if;
    end if;
    new.id_registrado_por := auth.uid();
  end if;

  select id_grupo into v_grupo from public.asignaciones where id_asignacion = new.id_asignacion;
  if not exists (
    select 1 from public.alumno_grupo ag
     where ag.id_alumno = new.id_alumno and ag.id_grupo = v_grupo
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
      join public.grupos g  on g.id_grupo  = ag.id_grupo
      join public.grupos gn on gn.id_grupo = new.id_grupo
     where ag.id_alumno = new.id_alumno
       and ag.activo
       and ag.id_alumno_grupo <> new.id_alumno_grupo
       and g.id_ciclo_escolar = gn.id_ciclo_escolar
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
before insert or update of id_asignacion, dia_semana, hora_inicio, hora_fin on public.horarios
for each row execute function public.validar_horario();

create trigger tr_asignaciones_integridad                         -- materia del mismo semestre que el grupo
before insert or update of id_grupo, id_materia on public.asignaciones
for each row execute function public.validar_asignacion();

create trigger tr_calificaciones_validar                          -- periodo del ciclo del grupo
before insert or update of id_asignacion, id_periodo_evaluacion on public.calificaciones
for each row execute function public.validar_calificacion();

create trigger tr_calificaciones_integridad                       -- alumno del grupo; el docente no falsifica datos
before insert or update on public.calificaciones
for each row execute function public.validar_registro_academico();

create trigger tr_asistencias_integridad
before insert or update on public.asistencias
for each row execute function public.validar_registro_academico();

create trigger tr_alumno_grupo_un_activo                          -- un solo grupo activo por ciclo
before insert or update of id_alumno, id_grupo, activo on public.alumno_grupo
for each row execute function public.validar_alumno_grupo();


-- ----------------------------------------------------------------------------
-- 6. VISTAS DEL PORTAL
--    security_invoker: respetan la seguridad (RLS) de quien consulta.
-- ----------------------------------------------------------------------------

create or replace view public.vista_alumno_detalle
with (security_invoker = true) as
select
  al.id_alumno,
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
    when d.id_direccion is null then null
    else concat_ws(', ',
           nullif(trim(concat_ws(' ', d.calle, d.numero_exterior, d.numero_interior)), ''),
           nullif(co.nombre, '(Sin colonia)'), nullif(mu.nombre, '(Sin municipio)'), nullif(es.nombre, '(Sin estado)'),
           case when co.codigo_postal is not null then 'C.P. ' || co.codigo_postal end)
  end as direccion,
  al.foto_ruta,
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
join public.personas p on p.id_persona = al.id_alumno
left join public.generos ge on ge.id_genero = p.id_genero
left join public.direcciones d on d.id_direccion = p.id_direccion
left join public.colonias co on co.id_colonia = d.id_colonia
left join public.municipios mu on mu.id_municipio = co.id_municipio
left join public.estados es on es.id_estado = mu.id_estado
left join lateral (
  select t.numero
    from public.telefonos t
   where t.id_persona = p.id_persona
   order by t.es_principal desc, t.creado_en
   limit 1
) tel on true
left join lateral (
  -- Grupo del ciclo activo; si no hay ninguno activo, el más reciente.
  select ag.id_grupo
    from public.alumno_grupo ag
    join public.grupos g2 on g2.id_grupo = ag.id_grupo
    join public.ciclos_escolares c2 on c2.id_ciclo_escolar = g2.id_ciclo_escolar
   where ag.id_alumno = al.id_alumno
     and ag.activo
   order by c2.activo desc, c2.fecha_inicio desc
   limit 1
) ag on true
left join public.grupos g on g.id_grupo = ag.id_grupo
left join public.ciclos_escolares c on c.id_ciclo_escolar = g.id_ciclo_escolar
left join public.aulas au on au.id_aula = g.id_aula
left join lateral (
  select tp.nombre, concat_ws(' ', tp.apellido_paterno, tp.apellido_materno) as apellidos, tt.numero
    from public.alumno_tutor at
    join public.personas tp on tp.id_persona = at.id_tutor
    left join lateral (
      select t2.numero
        from public.telefonos t2
       where t2.id_persona = tp.id_persona
       order by t2.es_principal desc, t2.creado_en
       limit 1
    ) tt on true
   where at.id_alumno = al.id_alumno
   order by at.contacto_principal desc
   limit 1
) tper on true;

create or replace view public.vista_horario_alumno
with (security_invoker = true) as
select
  ag.id_alumno,
  g.id_ciclo_escolar,
  h.dia_semana,
  h.hora_inicio,
  h.hora_fin,
  m.clave,
  m.nombre as materia,
  dp.nombre || ' ' || dp.apellidos as docente,
  coalesce(ah.nombre, ag_aula.nombre) as aula
from public.alumno_grupo ag
join public.grupos g on g.id_grupo = ag.id_grupo
join public.asignaciones a on a.id_grupo = ag.id_grupo
join public.materias m on m.id_materia = a.id_materia
left join public.directorio_docentes() dp on dp.id_docente = a.id_docente
join public.horarios h on h.id_asignacion = a.id_asignacion
left join public.aulas ah on ah.id_aula = h.id_aula
left join public.aulas ag_aula on ag_aula.id_aula = g.id_aula
where ag.activo;

create or replace view public.vista_boleta
with (security_invoker = true) as
select
  cal.id_alumno,
  cal.id_periodo_evaluacion,
  pe.nombre as periodo,
  pe.orden,
  g.semestre,
  g.nombre as grupo,
  m.clave,
  m.nombre as materia,
  dp.nombre || ' ' || dp.apellidos as docente,
  cal.calificacion
from public.calificaciones cal
join public.asignaciones a on a.id_asignacion = cal.id_asignacion
join public.materias m on m.id_materia = a.id_materia
join public.grupos g on g.id_grupo = a.id_grupo
left join public.directorio_docentes() dp on dp.id_docente = a.id_docente
join public.periodos_evaluacion pe on pe.id_periodo_evaluacion = cal.id_periodo_evaluacion;

create or replace view public.vista_asistencia_resumen
with (security_invoker = true) as
select
  asis.id_alumno,
  asis.id_asignacion,
  m.nombre as materia,
  count(*) filter (where asis.estado = 'presente')   as presentes,
  count(*) filter (where asis.estado = 'falta')      as faltas,
  count(*) filter (where asis.estado = 'retardo')    as retardos,
  count(*) filter (where asis.estado = 'justificada') as justificadas,
  count(*) as total_clases
from public.asistencias asis
join public.asignaciones a on a.id_asignacion = asis.id_asignacion
join public.materias m on m.id_materia = a.id_materia
group by asis.id_alumno, asis.id_asignacion, m.nombre;

create or replace view public.vista_kardex
with (security_invoker = true) as
select
  cal.id_alumno,
  ce.id_ciclo_escolar,
  ce.nombre    as ciclo,
  g.semestre,
  g.nombre     as grupo,
  m.clave,
  m.nombre     as materia,
  round(avg(cal.calificacion), 1) as promedio,
  count(*)     as evaluaciones
from public.calificaciones cal
join public.asignaciones a on a.id_asignacion = cal.id_asignacion
join public.grupos g on g.id_grupo = a.id_grupo
join public.ciclos_escolares ce on ce.id_ciclo_escolar = g.id_ciclo_escolar
join public.materias m on m.id_materia = a.id_materia
group by cal.id_alumno, ce.id_ciclo_escolar, ce.nombre, g.semestre, g.nombre, m.clave, m.nombre;

create or replace view public.vista_aspirantes
with (security_invoker = true) as
select
  a.id_aspirante,
  a.folio,
  a.id_persona,
  p.nombre,
  p.apellido_paterno,
  p.apellido_materno,
  concat_ws(' ', p.apellido_paterno, p.apellido_materno) as apellidos,
  tel.numero as telefono,
  p.correo,
  p.fecha_nacimiento,
  a.id_ciclo_escolar,
  ce.nombre as ciclo_interes,
  a.grado_interes,
  a.turno_interes,
  a.id_escuela_secundaria,
  es.nombre as colegio,
  a.id_tutor,
  nullif(concat_ws(' ', tp.nombre, tp.apellido_paterno, tp.apellido_materno), '') as tutor_nombre,
  ttel.numero as tutor_telefono,
  tp.correo as tutor_correo,
  a.origen,
  a.estado,
  a.id_asignado_a,
  a.como_se_entero,
  a.mensaje,
  a.notas,
  a.acepta_privacidad,
  a.acepta_privacidad_en,
  a.aviso_privacidad_version,
  al.id_alumno,
  a.convertido_en,
  seg.fecha_ultimo_contacto,
  seg.fecha_proximo_contacto,
  a.creado_en,
  a.actualizado_en
from public.aspirantes a
join public.personas p on p.id_persona = a.id_persona
left join lateral (
  -- Último contacto y próxima cita: salen del historial, no se guardan dos veces.
  select max(s.fecha)::date as fecha_ultimo_contacto,
         (array_agg(s.fecha_proximo_contacto order by s.fecha desc))[1] as fecha_proximo_contacto
    from public.seguimientos_aspirante s
   where s.id_aspirante = a.id_aspirante
) seg on true
left join lateral (
  select t.numero from public.telefonos t where t.id_persona = p.id_persona order by t.es_principal desc, t.creado_en limit 1
) tel on true
left join public.ciclos_escolares ce on ce.id_ciclo_escolar = a.id_ciclo_escolar
left join public.escuelas_secundaria es on es.id_escuela_secundaria = a.id_escuela_secundaria
left join public.personas tp on tp.id_persona = a.id_tutor
left join lateral (
  select t.numero from public.telefonos t where t.id_persona = tp.id_persona order by t.es_principal desc, t.creado_en limit 1
) ttel on true
left join public.alumnos al on al.id_alumno = a.id_persona;


-- ----------------------------------------------------------------------------
-- 7. SEGURIDAD POR FILAS (RLS)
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
                           'seguimientos_aspirante','documentos'] loop
    execute format('create policy %1$s_admin on public.%1$I for all to authenticated
                      using (public.es_administrativo()) with check (public.es_administrativo());', t);
  end loop;
end $$;

-- Cuentas: cada quien ve y edita la suya (el trigger protege rol y estado).
create policy perfiles_ver on public.perfiles for select to authenticated
  using (id_perfil = auth.uid() or public.es_administrativo());
create policy perfiles_editar_propio on public.perfiles for update to authenticated
  using (id_perfil = auth.uid()) with check (id_perfil = auth.uid());

-- Personas y contacto: uno mismo, su alumno o su tutor (ver puede_ver_persona).
create policy personas_ver on public.personas for select to authenticated
  using (public.puede_ver_persona(id_persona));
create policy telefonos_ver on public.telefonos for select to authenticated
  using (public.puede_ver_persona(id_persona));
create policy direcciones_ver on public.direcciones for select to authenticated
  using (public.es_administrativo()
         or exists (select 1 from public.personas p
                     where p.id_direccion = direcciones.id_direccion and public.puede_ver_persona(p.id_persona)));

-- Papeles
create policy alumnos_ver on public.alumnos for select to authenticated
  using (public.puede_ver_alumno(id_alumno));
create policy docentes_ver on public.docentes for select to authenticated     -- el resto usa directorio_docentes()
  using (public.es_administrativo() or id_docente = public.persona_actual());
create policy tutores_ver on public.tutores for select to authenticated
  using (public.es_administrativo()
         or id_tutor = public.persona_actual()
         or exists (select 1 from public.alumno_tutor at
                     where at.id_tutor = tutores.id_tutor and public.puede_ver_alumno(at.id_alumno)));
create policy alumno_tutor_ver on public.alumno_tutor for select to authenticated
  using (public.es_administrativo() or public.puede_ver_alumno(id_alumno));
create policy alumno_grupo_ver on public.alumno_grupo for select to authenticated
  using (public.puede_ver_alumno(id_alumno));

-- Calificaciones y asistencias: el alumno, su tutor, sus docentes y administración.
create policy calificaciones_ver on public.calificaciones for select to authenticated
  using (public.puede_ver_alumno(id_alumno) or public.docente_imparte(id_asignacion));
create policy calificaciones_capturar on public.calificaciones for insert to authenticated
  with check (public.docente_imparte(id_asignacion) or public.es_administrativo());
create policy calificaciones_editar on public.calificaciones for update to authenticated
  using (public.docente_imparte(id_asignacion) or public.es_administrativo())
  with check (public.docente_imparte(id_asignacion) or public.es_administrativo());
create policy calificaciones_borrar on public.calificaciones for delete to authenticated
  using (public.es_administrativo());

create policy asistencias_ver on public.asistencias for select to authenticated
  using (public.puede_ver_alumno(id_alumno) or public.docente_imparte(id_asignacion));
create policy asistencias_capturar on public.asistencias for insert to authenticated
  with check (public.docente_imparte(id_asignacion) or public.es_administrativo());
create policy asistencias_editar on public.asistencias for update to authenticated
  using (public.docente_imparte(id_asignacion) or public.es_administrativo())
  with check (public.docente_imparte(id_asignacion) or public.es_administrativo());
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

-- intentos_inicio_sesion no tiene políticas: solo el servidor (service_role) la usa.


-- ----------------------------------------------------------------------------
-- 8. PERMISOS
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
revoke insert, update, delete on public.bitacora, public.intentos_inicio_sesion from authenticated;
revoke select on public.intentos_inicio_sesion from authenticated;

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
