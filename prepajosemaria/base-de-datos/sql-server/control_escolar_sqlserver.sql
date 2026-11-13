-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  ESQUEMA EN SQL SERVER (versión para clase / examen)
--
--  Es la MISMA base que crea 01_esquema.sql para Supabase, traducida a
--  SQL Server: tablas, llaves primarias, llaves foráneas, reglas (check),
--  valores únicos e índices. Generado a partir de la base real.
--
--  Lo que NO trae, porque es propio de Supabase/PostgreSQL:
--    · seguridad por filas (RLS), funciones, triggers y vistas
--    · tipos enum: aquí son varchar con un check de los valores permitidos
--    · perfiles.id no apunta a auth.users (esa tabla es de Supabase)
--    · las llaves foráneas no borran en cascada: SQL Server marca error si
--      hay dos caminos de cascada hacia la misma tabla
--
--  Uso: ábrelo en SQL Server Management Studio y ejecútalo completo (F5).
--  Orden: 1) tablas  2) llaves foráneas  3) índices
-- ============================================================================

create database controlescolar;
go
use controlescolar;
go
-- necesarias para los índices filtrados (where ...)
set ansi_nulls on;
set quoted_identifier on;
go

-- ############################################################################
-- 1. tablas
-- ############################################################################

create table generos (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_generos primary key (id),
    constraint generos_nombre_key unique (nombre)
);

create table tipos_telefono (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_tipos_telefono primary key (id),
    constraint tipos_telefono_nombre_key unique (nombre)
);

create table parentescos (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_parentescos primary key (id),
    constraint parentescos_nombre_key unique (nombre)
);

create table areas (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_areas primary key (id),
    constraint areas_nombre_key unique (nombre)
);

create table ocupaciones (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_ocupaciones primary key (id)
);

create table aulas (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_aulas primary key (id)
);

create table canales_contacto (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_canales_contacto primary key (id)
);

create table estados (
    id     smallint not null identity(1,1),
    nombre varchar(120) not null,
    constraint pk_estados primary key (id)
);

create table municipios (
    id        int not null identity(1,1),
    estado_id smallint not null,
    nombre    varchar(120) not null,
    constraint pk_municipios primary key (id)
);

create table colonias (
    id            int not null identity(1,1),
    municipio_id  int not null,
    nombre        varchar(120) not null,
    codigo_postal char(5),
    constraint pk_colonias primary key (id),
    constraint colonias_codigo_postal_check check (codigo_postal like '[0-9][0-9][0-9][0-9][0-9]')
);

create table escuelas_secundaria (
    id           smallint not null identity(1,1),
    nombre       varchar(120) not null,
    municipio_id int,
    constraint pk_escuelas_secundaria primary key (id),
    constraint escuelas_secundaria_nombre_key unique (nombre)
);

create table direcciones (
    id              uniqueidentifier not null default newsequentialid(),
    calle           varchar(120) not null,
    numero_exterior varchar(10),
    numero_interior varchar(10),
    colonia_id      int,
    referencias     varchar(255),
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_direcciones primary key (id)
);

create table personas (
    id               uniqueidentifier not null default newsequentialid(),
    nombre           varchar(120) not null,
    apellido_paterno varchar(60) not null,
    apellido_materno varchar(60),
    curp             varchar(18),
    fecha_nacimiento date,
    genero_id        smallint,
    correo           varchar(120),
    direccion_id     uniqueidentifier,
    creado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en   datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_personas primary key (id)
);

create table telefonos (
    id               uniqueidentifier not null default newsequentialid(),
    persona_id       uniqueidentifier not null,
    tipo_telefono_id smallint not null,
    numero           varchar(15) not null,
    es_principal     bit not null default 0,
    creado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_telefonos primary key (id),
    constraint ux_telefonos_persona_numero unique (persona_id, numero),
    constraint ck_telefono_numero check (numero not like '%[^0-9]%' and len(numero) between 7 and 15)
);

create table perfiles (
    id                    uniqueidentifier not null,
    persona_id            uniqueidentifier not null,
    rol                   varchar(15) not null default 'alumno',
    activo                bit not null default 1,
    debe_cambiar_password bit not null default 0,
    ultimo_acceso         datetimeoffset(0),
    creado_en             datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_perfiles primary key (id),
    constraint perfiles_persona_id_key unique (persona_id),
    constraint ck_perfiles_rol check (rol in ('admin', 'control_escolar', 'docente', 'alumno', 'tutor'))
);

create table alumnos (
    persona_id            uniqueidentifier not null,
    matricula             varchar(20) not null,
    escuela_secundaria_id smallint,
    foto_path             varchar(255),
    fecha_ingreso         date,
    estado                varchar(15) not null default 'activo',
    creado_en             datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_alumnos primary key (persona_id),
    constraint alumnos_matricula_key unique (matricula),
    constraint ck_alumnos_estado check (estado in ('activo', 'egresado', 'baja_temporal', 'baja_definitiva'))
);

create table docentes (
    persona_id     uniqueidentifier not null,
    cedula         varchar(20),
    area_id        smallint,
    activo         bit not null default 1,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_docentes primary key (persona_id)
);

create table tutores (
    persona_id     uniqueidentifier not null,
    ocupacion_id   smallint,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_tutores primary key (persona_id)
);

create table alumno_tutor (
    alumno_id                uniqueidentifier not null,
    tutor_id                 uniqueidentifier not null,
    parentesco_id            smallint,
    contacto_principal       bit not null default 0,
    puede_ver_calificaciones bit not null default 1,
    creado_en                datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_alumno_tutor primary key (alumno_id, tutor_id)
);

create table ciclos_escolares (
    id             uniqueidentifier not null default newsequentialid(),
    nombre         varchar(120) not null,
    fecha_inicio   date not null,
    fecha_fin      date not null,
    activo         bit not null default 0,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_ciclos_escolares primary key (id),
    constraint ciclos_escolares_nombre_key unique (nombre),
    constraint ck_ciclo_fechas check ((fecha_fin > fecha_inicio))
);

create table planes_estudio (
    id             uniqueidentifier not null default newsequentialid(),
    nombre         varchar(120) not null,
    clave          varchar(20),
    anio           smallint,
    vigente        bit not null default 1,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_planes_estudio primary key (id)
);

create table materias (
    id             uniqueidentifier not null default newsequentialid(),
    plan_id        uniqueidentifier not null,
    area_id        smallint,
    clave          varchar(20),
    nombre         varchar(120) not null,
    semestre       smallint not null,
    horas_semana   smallint,
    creditos       smallint,
    tipo           varchar(11) not null default 'obligatoria',
    activa         bit not null default 1,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_materias primary key (id),
    constraint materias_plan_id_semestre_nombre_key unique (plan_id, semestre, nombre),
    constraint materias_semestre_check check (((semestre >= 1) and (semestre <= 6))),
    constraint materias_horas_semana_check check ((horas_semana > 0)),
    constraint ck_materias_tipo check (tipo in ('obligatoria', 'optativa'))
);

create table grupos (
    id             uniqueidentifier not null default newsequentialid(),
    ciclo_id       uniqueidentifier not null,
    semestre       smallint not null,
    nombre         varchar(120) not null,
    turno          varchar(10) not null default 'matutino',
    aula_id        smallint,
    capacidad      smallint,
    tutor_id       uniqueidentifier,
    activo         bit not null default 1,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_grupos primary key (id),
    constraint grupos_ciclo_id_semestre_nombre_turno_key unique (ciclo_id, semestre, nombre, turno),
    constraint grupos_semestre_check check (((semestre >= 1) and (semestre <= 6))),
    constraint grupos_capacidad_check check ((capacidad > 0)),
    constraint ck_grupos_turno check (turno in ('matutino', 'vespertino'))
);

create table alumno_grupo (
    id         uniqueidentifier not null default newsequentialid(),
    alumno_id  uniqueidentifier not null,
    grupo_id   uniqueidentifier not null,
    fecha_alta date not null default cast(getdate() as date),
    activo     bit not null default 1,
    creado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_alumno_grupo primary key (id)
);

create table asignaciones (
    id         uniqueidentifier not null default newsequentialid(),
    grupo_id   uniqueidentifier not null,
    materia_id uniqueidentifier not null,
    docente_id uniqueidentifier,
    creado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_asignaciones primary key (id),
    constraint asignaciones_grupo_id_materia_id_key unique (grupo_id, materia_id)
);

create table horarios (
    id            uniqueidentifier not null default newsequentialid(),
    asignacion_id uniqueidentifier not null,
    dia           smallint not null,
    hora_inicio   time(0) not null,
    hora_fin      time(0) not null,
    aula_id       smallint,
    constraint pk_horarios primary key (id),
    constraint horarios_dia_check check (((dia >= 1) and (dia <= 5))),
    constraint ck_horario_horas check ((hora_fin > hora_inicio))
);

create table periodos_evaluacion (
    id           uniqueidentifier not null default newsequentialid(),
    ciclo_id     uniqueidentifier not null,
    nombre       varchar(120) not null,
    tipo         varchar(14) not null default 'parcial',
    orden        smallint not null default 1,
    fecha_inicio date,
    fecha_fin    date,
    constraint pk_periodos_evaluacion primary key (id),
    constraint periodos_evaluacion_ciclo_id_nombre_key unique (ciclo_id, nombre),
    constraint ck_periodos_evaluacion_tipo check (tipo in ('diagnostica', 'parcial', 'ordinario', 'extraordinario'))
);

create table calificaciones (
    id             uniqueidentifier not null default newsequentialid(),
    alumno_id      uniqueidentifier not null,
    asignacion_id  uniqueidentifier not null,
    periodo_id     uniqueidentifier not null,
    valor          decimal(4,2) not null,
    comentario     varchar(255),
    registrado_por uniqueidentifier,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_calificaciones primary key (id),
    constraint calificaciones_alumno_id_asignacion_id_periodo_id_key unique (alumno_id, asignacion_id, periodo_id),
    constraint calificaciones_valor_check check (((valor >= (0)) and (valor <= (10))))
);

create table asistencias (
    id             uniqueidentifier not null default newsequentialid(),
    alumno_id      uniqueidentifier not null,
    asignacion_id  uniqueidentifier not null,
    fecha          date not null,
    estado         varchar(11) not null default 'presente',
    observacion    varchar(255),
    registrado_por uniqueidentifier,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_asistencias primary key (id),
    constraint asistencias_alumno_id_asignacion_id_fecha_key unique (alumno_id, asignacion_id, fecha),
    constraint ck_asistencias_estado check (estado in ('presente', 'falta', 'retardo', 'justificada'))
);

create table aspirantes (
    id                       uniqueidentifier not null default newsequentialid(),
    folio                    varchar(20),
    persona_id               uniqueidentifier not null,
    tutor_id                 uniqueidentifier,
    ciclo_id                 uniqueidentifier,
    grado_interes            smallint,
    turno_interes            varchar(10),
    escuela_secundaria_id    smallint,
    origen                   varchar(10) not null default 'contacto',
    estado                   varchar(10) not null default 'nuevo',
    asignado_a               uniqueidentifier,
    como_se_entero           varchar(120),
    mensaje                  varchar(max),
    notas                    varchar(max),
    acepta_privacidad        bit not null default 0,
    acepta_privacidad_en     datetimeoffset(0),
    aviso_privacidad_version varchar(20),
    ip                       varchar(45),
    user_agent               varchar(255),
    convertido_en            datetimeoffset(0),
    ultimo_contacto_en       date,
    proximo_contacto_en      date,
    creado_en                datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en           datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_aspirantes primary key (id),
    constraint ck_aspirante_convertido check (((convertido_en is null) or (estado = 'inscrito'))),
    constraint aspirantes_grado_interes_check check (((grado_interes >= 1) and (grado_interes <= 3))),
    constraint ck_aspirantes_turno_interes check (turno_interes in ('matutino', 'vespertino')),
    constraint ck_aspirantes_origen check (origen in ('contacto', 'aspirantes', 'telefono', 'presencial', 'redes')),
    constraint ck_aspirantes_estado check (estado in ('nuevo', 'contactado', 'documentos', 'inscrito', 'descartado'))
);

create table seguimiento_aspirante (
    id               uniqueidentifier not null default newsequentialid(),
    aspirante_id     uniqueidentifier not null,
    canal_id         smallint not null,
    fecha            datetimeoffset(0) not null default sysdatetimeoffset(),
    nota             varchar(max) not null,
    estado_anterior  varchar(10),
    estado_nuevo     varchar(10),
    proximo_contacto date,
    registrado_por   uniqueidentifier,
    creado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_seguimiento_aspirante primary key (id),
    constraint ck_seguimiento_aspirante_estado_anterior check (estado_anterior in ('nuevo', 'contactado', 'documentos', 'inscrito', 'descartado')),
    constraint ck_seguimiento_aspirante_estado_nuevo check (estado_nuevo in ('nuevo', 'contactado', 'documentos', 'inscrito', 'descartado'))
);

create table documentos (
    id              uniqueidentifier not null default newsequentialid(),
    persona_id      uniqueidentifier not null,
    tipo            varchar(22) not null,
    estado          varchar(9) not null default 'pendiente',
    archivo_path    varchar(255),
    nombre_original varchar(255),
    mime_type       varchar(100),
    tamano_bytes    bigint,
    observaciones   varchar(255),
    validado_por    uniqueidentifier,
    validado_en     datetimeoffset(0),
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_documentos primary key (id),
    constraint ck_documento_tamano check (((tamano_bytes is null) or (tamano_bytes > 0))),
    constraint ck_documento_validado check (((estado <> 'validado') or (validado_en is not null))),
    constraint ck_documentos_tipo check (tipo in ('acta_nacimiento', 'curp', 'certificado_secundaria', 'fotografia', 'comprobante_domicilio', 'identificacion_tutor', 'otro')),
    constraint ck_documentos_estado check (estado in ('pendiente', 'recibido', 'validado', 'rechazado'))
);

create table movimientos_alumno (
    id                uniqueidentifier not null default newsequentialid(),
    alumno_id         uniqueidentifier not null,
    ciclo_id          uniqueidentifier,
    tipo              varchar(15) not null,
    fecha             date not null default cast(getdate() as date),
    motivo            varchar(255),
    grupo_anterior_id uniqueidentifier,
    grupo_nuevo_id    uniqueidentifier,
    registrado_por    uniqueidentifier,
    creado_en         datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_movimientos_alumno primary key (id),
    constraint ck_movimientos_alumno_tipo check (tipo in ('alta', 'cambio_grupo', 'baja_temporal', 'baja_definitiva', 'egreso', 'reinscripcion'))
);

create table bitacora (
    id           bigint not null identity(1,1),
    actor_id     uniqueidentifier,
    actor_correo varchar(120),
    accion       varchar(40) not null,
    tabla        varchar(60),
    registro_id  varchar(60),
    datos        varchar(max),
    ip           varchar(45),
    creado_en    datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_bitacora primary key (id),
    constraint ck_bitacora_datos_json check (datos is null or isjson(datos) = 1)
);

create table intentos_login (
    id            bigint not null identity(1,1),
    identificador varchar(120) not null,
    ip            varchar(45),
    exito         bit not null default 0,
    creado_en     datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_intentos_login primary key (id)
);

-- ############################################################################
-- 2. llaves foráneas
-- ############################################################################

-- municipios
alter table municipios add constraint municipios_estado_id_fkey foreign key (estado_id) references estados(id);

-- colonias
alter table colonias add constraint colonias_municipio_id_fkey foreign key (municipio_id) references municipios(id);

-- escuelas_secundaria
alter table escuelas_secundaria add constraint escuelas_secundaria_municipio_id_fkey foreign key (municipio_id) references municipios(id);

-- direcciones
alter table direcciones add constraint direcciones_colonia_id_fkey foreign key (colonia_id) references colonias(id);

-- personas
alter table personas add constraint personas_genero_id_fkey foreign key (genero_id) references generos(id);
alter table personas add constraint personas_direccion_id_fkey foreign key (direccion_id) references direcciones(id);

-- telefonos
alter table telefonos add constraint telefonos_persona_id_fkey foreign key (persona_id) references personas(id);
alter table telefonos add constraint telefonos_tipo_telefono_id_fkey foreign key (tipo_telefono_id) references tipos_telefono(id);

-- perfiles
alter table perfiles add constraint perfiles_persona_id_fkey foreign key (persona_id) references personas(id);

-- alumnos
alter table alumnos add constraint alumnos_persona_id_fkey foreign key (persona_id) references personas(id);
alter table alumnos add constraint alumnos_escuela_secundaria_id_fkey foreign key (escuela_secundaria_id) references escuelas_secundaria(id);

-- docentes
alter table docentes add constraint docentes_persona_id_fkey foreign key (persona_id) references personas(id);
alter table docentes add constraint docentes_area_id_fkey foreign key (area_id) references areas(id);

-- tutores
alter table tutores add constraint tutores_persona_id_fkey foreign key (persona_id) references personas(id);
alter table tutores add constraint tutores_ocupacion_id_fkey foreign key (ocupacion_id) references ocupaciones(id);

-- alumno_tutor
alter table alumno_tutor add constraint alumno_tutor_alumno_id_fkey foreign key (alumno_id) references alumnos(persona_id);
alter table alumno_tutor add constraint alumno_tutor_tutor_id_fkey foreign key (tutor_id) references tutores(persona_id);
alter table alumno_tutor add constraint alumno_tutor_parentesco_id_fkey foreign key (parentesco_id) references parentescos(id);

-- materias
alter table materias add constraint materias_plan_id_fkey foreign key (plan_id) references planes_estudio(id);
alter table materias add constraint materias_area_id_fkey foreign key (area_id) references areas(id);

-- grupos
alter table grupos add constraint grupos_ciclo_id_fkey foreign key (ciclo_id) references ciclos_escolares(id);
alter table grupos add constraint grupos_aula_id_fkey foreign key (aula_id) references aulas(id);
alter table grupos add constraint grupos_tutor_id_fkey foreign key (tutor_id) references docentes(persona_id);

-- alumno_grupo
alter table alumno_grupo add constraint alumno_grupo_alumno_id_fkey foreign key (alumno_id) references alumnos(persona_id);
alter table alumno_grupo add constraint alumno_grupo_grupo_id_fkey foreign key (grupo_id) references grupos(id);

-- asignaciones
alter table asignaciones add constraint asignaciones_grupo_id_fkey foreign key (grupo_id) references grupos(id);
alter table asignaciones add constraint asignaciones_materia_id_fkey foreign key (materia_id) references materias(id);
alter table asignaciones add constraint asignaciones_docente_id_fkey foreign key (docente_id) references docentes(persona_id);

-- horarios
alter table horarios add constraint horarios_asignacion_id_fkey foreign key (asignacion_id) references asignaciones(id);
alter table horarios add constraint horarios_aula_id_fkey foreign key (aula_id) references aulas(id);

-- periodos_evaluacion
alter table periodos_evaluacion add constraint periodos_evaluacion_ciclo_id_fkey foreign key (ciclo_id) references ciclos_escolares(id);

-- calificaciones
alter table calificaciones add constraint calificaciones_alumno_id_fkey foreign key (alumno_id) references alumnos(persona_id);
alter table calificaciones add constraint calificaciones_asignacion_id_fkey foreign key (asignacion_id) references asignaciones(id);
alter table calificaciones add constraint calificaciones_periodo_id_fkey foreign key (periodo_id) references periodos_evaluacion(id);
alter table calificaciones add constraint calificaciones_registrado_por_fkey foreign key (registrado_por) references perfiles(id);

-- asistencias
alter table asistencias add constraint asistencias_alumno_id_fkey foreign key (alumno_id) references alumnos(persona_id);
alter table asistencias add constraint asistencias_asignacion_id_fkey foreign key (asignacion_id) references asignaciones(id);
alter table asistencias add constraint asistencias_registrado_por_fkey foreign key (registrado_por) references perfiles(id);

-- aspirantes
alter table aspirantes add constraint aspirantes_persona_id_fkey foreign key (persona_id) references personas(id);
alter table aspirantes add constraint aspirantes_tutor_id_fkey foreign key (tutor_id) references tutores(persona_id);
alter table aspirantes add constraint aspirantes_ciclo_id_fkey foreign key (ciclo_id) references ciclos_escolares(id);
alter table aspirantes add constraint aspirantes_escuela_secundaria_id_fkey foreign key (escuela_secundaria_id) references escuelas_secundaria(id);
alter table aspirantes add constraint aspirantes_asignado_a_fkey foreign key (asignado_a) references perfiles(id);

-- seguimiento_aspirante
alter table seguimiento_aspirante add constraint seguimiento_aspirante_aspirante_id_fkey foreign key (aspirante_id) references aspirantes(id);
alter table seguimiento_aspirante add constraint seguimiento_aspirante_canal_id_fkey foreign key (canal_id) references canales_contacto(id);
alter table seguimiento_aspirante add constraint seguimiento_aspirante_registrado_por_fkey foreign key (registrado_por) references perfiles(id);

-- documentos
alter table documentos add constraint documentos_persona_id_fkey foreign key (persona_id) references personas(id);
alter table documentos add constraint documentos_validado_por_fkey foreign key (validado_por) references perfiles(id);

-- movimientos_alumno
alter table movimientos_alumno add constraint movimientos_alumno_alumno_id_fkey foreign key (alumno_id) references alumnos(persona_id);
alter table movimientos_alumno add constraint movimientos_alumno_ciclo_id_fkey foreign key (ciclo_id) references ciclos_escolares(id);
alter table movimientos_alumno add constraint movimientos_alumno_grupo_anterior_id_fkey foreign key (grupo_anterior_id) references grupos(id);
alter table movimientos_alumno add constraint movimientos_alumno_grupo_nuevo_id_fkey foreign key (grupo_nuevo_id) references grupos(id);
alter table movimientos_alumno add constraint movimientos_alumno_registrado_por_fkey foreign key (registrado_por) references perfiles(id);

-- bitacora
alter table bitacora add constraint bitacora_actor_id_fkey foreign key (actor_id) references perfiles(id);

-- ############################################################################
-- 3. índices
--    los únicos con where solo exigen no repetir cuando el dato existe
-- ############################################################################

create unique index personas_curp_key on personas (curp) where curp is not null;
create unique index docentes_cedula_key on docentes (cedula) where cedula is not null;
create unique index planes_estudio_clave_key on planes_estudio (clave) where clave is not null;
create unique index materias_plan_id_clave_key on materias (plan_id, clave) where clave is not null;
create unique index ux_ocupaciones_nombre on ocupaciones (nombre);
create unique index ux_aulas_nombre on aulas (nombre);
create unique index ux_canales_contacto_nombre on canales_contacto (nombre);
create unique index ux_estados_nombre on estados (nombre);
create unique index ux_municipios_nombre on municipios (estado_id, nombre);
create index ix_colonias_cp on colonias (codigo_postal);
create unique index ux_colonias_nombre on colonias (municipio_id, nombre, codigo_postal);
create index ix_direcciones_colonia on direcciones (colonia_id);
create index ix_personas_correo on personas (correo) where correo is not null;
create index ix_personas_nombre on personas (apellido_paterno, apellido_materno, nombre);
create index ix_telefonos_numero on telefonos (numero);
create index ix_telefonos_persona on telefonos (persona_id);
create unique index ux_telefono_principal on telefonos (persona_id) where es_principal = 1;
create index ix_perfiles_rol on perfiles (rol);
create index ix_alumnos_estado on alumnos (estado);
create unique index ux_alumno_tutor_principal on alumno_tutor (alumno_id) where contacto_principal = 1;
create unique index ux_ciclo_activo on ciclos_escolares (activo) where activo = 1;
create index ix_materias_semestre on materias (semestre);
create index ix_grupos_ciclo on grupos (ciclo_id);
create index ix_alumno_grupo_grupo on alumno_grupo (grupo_id);
create index ix_asignaciones_docente on asignaciones (docente_id);
create index ix_horarios_asignacion on horarios (asignacion_id);
create unique index ux_horarios_asignacion_dia_inicio on horarios (asignacion_id, dia, hora_inicio);
create unique index ux_periodos_ciclo_orden on periodos_evaluacion (ciclo_id, orden);
create index ix_calificaciones_alumno on calificaciones (alumno_id);
create index ix_calificaciones_periodo on calificaciones (periodo_id);
create index ix_asistencias_fecha on asistencias (fecha);
create index ix_aspirantes_creado on aspirantes (creado_en desc);
create index ix_aspirantes_estado on aspirantes (estado);
create index ix_aspirantes_ip on aspirantes (ip, creado_en);
create index ix_aspirantes_persona on aspirantes (persona_id);
create unique index ux_aspirantes_folio on aspirantes (folio) where folio is not null;
create index ix_seguimiento_aspirante on seguimiento_aspirante (aspirante_id, fecha desc);
create index ix_documentos_persona on documentos (persona_id);
create index ix_movimientos_alumno on movimientos_alumno (alumno_id, fecha desc);
create index ix_bitacora_actor on bitacora (actor_id);
create index ix_bitacora_fecha on bitacora (creado_en desc);
create index ix_bitacora_tabla on bitacora (tabla, registro_id);
create index ix_intentos_login_fecha on intentos_login (creado_en desc);
create index ix_intentos_login_identificador on intentos_login (identificador);

go
