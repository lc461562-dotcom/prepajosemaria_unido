-- ============================================================================
--  Preparatoria José María Morelos y Pavón · Control escolar
--  ESQUEMA EN SQL SERVER (versión para clase / examen)
--
--  Es la MISMA base que crea 01_tablas.sql para Supabase, traducida a
--  SQL Server: tablas, llaves primarias, llaves foráneas, reglas (check),
--  valores únicos e índices. Generado a partir de la base real.
--
--  Lo que NO trae, porque es propio de Supabase/PostgreSQL:
--    · seguridad por filas (RLS), funciones, triggers y vistas
--    · tipos enum: aquí son varchar con un check de los valores permitidos
--    · perfiles.id_perfil no apunta a auth.users (esa tabla es de Supabase)
--    · las llaves foráneas no borran en cascada: SQL Server marca error si
--      hay dos caminos de cascada hacia la misma tabla
--
--  Nombres: llave primaria id_<tabla en singular>; cada llave foránea se
--  llama igual que la llave a la que apunta (id_grupo → grupos.id_grupo).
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
    id_genero smallint not null identity(1,1),
    nombre    varchar(120) not null,
    constraint pk_generos primary key (id_genero),
    constraint generos_nombre_key unique (nombre)
);

create table tipos_telefono (
    id_tipo_telefono smallint not null identity(1,1),
    nombre           varchar(120) not null,
    constraint pk_tipos_telefono primary key (id_tipo_telefono),
    constraint tipos_telefono_nombre_key unique (nombre)
);

create table parentescos (
    id_parentesco smallint not null identity(1,1),
    nombre        varchar(120) not null,
    constraint pk_parentescos primary key (id_parentesco),
    constraint parentescos_nombre_key unique (nombre)
);

create table areas (
    id_area smallint not null identity(1,1),
    nombre  varchar(120) not null,
    constraint pk_areas primary key (id_area),
    constraint areas_nombre_key unique (nombre)
);

create table ocupaciones (
    id_ocupacion smallint not null identity(1,1),
    nombre       varchar(120) not null,
    constraint pk_ocupaciones primary key (id_ocupacion)
);

create table aulas (
    id_aula smallint not null identity(1,1),
    nombre  varchar(120) not null,
    constraint pk_aulas primary key (id_aula)
);

create table canales_contacto (
    id_canal_contacto smallint not null identity(1,1),
    nombre            varchar(120) not null,
    constraint pk_canales_contacto primary key (id_canal_contacto)
);

create table estados (
    id_estado smallint not null identity(1,1),
    nombre    varchar(120) not null,
    constraint pk_estados primary key (id_estado)
);

create table municipios (
    id_municipio int not null identity(1,1),
    id_estado    smallint not null,
    nombre       varchar(120) not null,
    constraint pk_municipios primary key (id_municipio)
);

create table colonias (
    id_colonia    int not null identity(1,1),
    id_municipio  int not null,
    nombre        varchar(120) not null,
    codigo_postal char(5),
    constraint pk_colonias primary key (id_colonia),
    constraint colonias_codigo_postal_check check (codigo_postal like '[0-9][0-9][0-9][0-9][0-9]')
);

create table escuelas_secundaria (
    id_escuela_secundaria smallint not null identity(1,1),
    nombre                varchar(120) not null,
    id_municipio          int,
    constraint pk_escuelas_secundaria primary key (id_escuela_secundaria),
    constraint escuelas_secundaria_nombre_key unique (nombre)
);

create table direcciones (
    id_direccion    uniqueidentifier not null default newsequentialid(),
    calle           varchar(120) not null,
    numero_exterior varchar(10),
    numero_interior varchar(10),
    id_colonia      int,
    referencias     varchar(255),
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_direcciones primary key (id_direccion)
);

create table personas (
    id_persona       uniqueidentifier not null default newsequentialid(),
    nombre           varchar(120) not null,
    apellido_paterno varchar(60) not null,
    apellido_materno varchar(60),
    curp             varchar(18),
    fecha_nacimiento date,
    id_genero        smallint,
    correo           varchar(120),
    id_direccion     uniqueidentifier,
    creado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en   datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_personas primary key (id_persona)
);

create table telefonos (
    id_telefono      uniqueidentifier not null default newsequentialid(),
    id_persona       uniqueidentifier not null,
    id_tipo_telefono smallint not null,
    numero           varchar(15) not null,
    es_principal     bit not null default 0,
    creado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_telefonos primary key (id_telefono),
    constraint ux_telefonos_persona_numero unique (id_persona, numero),
    constraint ck_telefono_numero check (numero not like '%[^0-9]%' and len(numero) between 7 and 15)
);

create table perfiles (
    id_perfil               uniqueidentifier not null,
    id_persona              uniqueidentifier not null,
    rol                     varchar(15) not null default 'alumno',
    activo                  bit not null default 1,
    debe_cambiar_contrasena bit not null default 0,
    ultimo_acceso_en        datetimeoffset(0),
    creado_en               datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en          datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_perfiles primary key (id_perfil),
    constraint perfiles_id_persona_key unique (id_persona),
    constraint ck_perfiles_rol check (rol in ('admin', 'control_escolar', 'docente', 'alumno', 'tutor'))
);

create table alumnos (
    id_alumno             uniqueidentifier not null,
    matricula             varchar(20) not null,
    id_escuela_secundaria smallint,
    foto_ruta             varchar(255),
    fecha_ingreso         date,
    estado                varchar(15) not null default 'activo',
    creado_en             datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_alumnos primary key (id_alumno),
    constraint alumnos_matricula_key unique (matricula),
    constraint ck_alumnos_estado check (estado in ('activo', 'egresado', 'baja_temporal', 'baja_definitiva'))
);

create table docentes (
    id_docente         uniqueidentifier not null,
    cedula_profesional varchar(20),
    id_area            smallint,
    activo             bit not null default 1,
    creado_en          datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en     datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_docentes primary key (id_docente)
);

create table tutores (
    id_tutor       uniqueidentifier not null,
    id_ocupacion   smallint,
    creado_en      datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_tutores primary key (id_tutor)
);

create table alumno_tutor (
    id_alumno                uniqueidentifier not null,
    id_tutor                 uniqueidentifier not null,
    id_parentesco            smallint,
    contacto_principal       bit not null default 0,
    puede_ver_calificaciones bit not null default 1,
    creado_en                datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_alumno_tutor primary key (id_alumno, id_tutor)
);

create table ciclos_escolares (
    id_ciclo_escolar uniqueidentifier not null default newsequentialid(),
    nombre           varchar(120) not null,
    fecha_inicio     date not null,
    fecha_fin        date not null,
    activo           bit not null default 0,
    creado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en   datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_ciclos_escolares primary key (id_ciclo_escolar),
    constraint ciclos_escolares_nombre_key unique (nombre),
    constraint ck_ciclo_fechas check ((fecha_fin > fecha_inicio))
);

create table planes_estudio (
    id_plan_estudio uniqueidentifier not null default newsequentialid(),
    nombre          varchar(120) not null,
    clave           varchar(20),
    anio            smallint,
    vigente         bit not null default 1,
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_planes_estudio primary key (id_plan_estudio)
);

create table materias (
    id_materia      uniqueidentifier not null default newsequentialid(),
    id_plan_estudio uniqueidentifier not null,
    id_area         smallint,
    clave           varchar(20),
    nombre          varchar(120) not null,
    semestre        smallint not null,
    horas_semana    smallint,
    creditos        smallint,
    tipo            varchar(11) not null default 'obligatoria',
    activa          bit not null default 1,
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_materias primary key (id_materia),
    constraint materias_id_plan_estudio_semestre_nombre_key unique (id_plan_estudio, semestre, nombre),
    constraint materias_horas_semana_check check ((horas_semana > 0)),
    constraint materias_semestre_check check (((semestre >= 1) and (semestre <= 6))),
    constraint ck_materias_tipo check (tipo in ('obligatoria', 'optativa'))
);

create table grupos (
    id_grupo          uniqueidentifier not null default newsequentialid(),
    id_ciclo_escolar  uniqueidentifier not null,
    semestre          smallint not null,
    nombre            varchar(120) not null,
    turno             varchar(10) not null default 'matutino',
    id_aula           smallint,
    capacidad         smallint,
    id_docente_asesor uniqueidentifier,
    activo            bit not null default 1,
    creado_en         datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en    datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_grupos primary key (id_grupo),
    constraint grupos_id_ciclo_escolar_semestre_nombre_turno_key unique (id_ciclo_escolar, semestre, nombre, turno),
    constraint grupos_capacidad_check check ((capacidad > 0)),
    constraint grupos_semestre_check check (((semestre >= 1) and (semestre <= 6))),
    constraint ck_grupos_turno check (turno in ('matutino', 'vespertino'))
);

create table alumno_grupo (
    id_alumno_grupo uniqueidentifier not null default newsequentialid(),
    id_alumno       uniqueidentifier not null,
    id_grupo        uniqueidentifier not null,
    fecha_alta      date not null default cast(getdate() as date),
    activo          bit not null default 1,
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_alumno_grupo primary key (id_alumno_grupo)
);

create table asignaciones (
    id_asignacion uniqueidentifier not null default newsequentialid(),
    id_grupo      uniqueidentifier not null,
    id_materia    uniqueidentifier not null,
    id_docente    uniqueidentifier,
    creado_en     datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_asignaciones primary key (id_asignacion),
    constraint asignaciones_id_grupo_id_materia_key unique (id_grupo, id_materia)
);

create table horarios (
    id_horario    uniqueidentifier not null default newsequentialid(),
    id_asignacion uniqueidentifier not null,
    dia_semana    smallint not null,
    hora_inicio   time(0) not null,
    hora_fin      time(0) not null,
    id_aula       smallint,
    constraint pk_horarios primary key (id_horario),
    constraint ck_horario_horas check ((hora_fin > hora_inicio)),
    constraint horarios_dia_semana_check check (((dia_semana >= 1) and (dia_semana <= 5)))
);

create table periodos_evaluacion (
    id_periodo_evaluacion uniqueidentifier not null default newsequentialid(),
    id_ciclo_escolar      uniqueidentifier not null,
    nombre                varchar(120) not null,
    tipo                  varchar(14) not null default 'parcial',
    orden                 smallint not null default 1,
    fecha_inicio          date,
    fecha_fin             date,
    constraint pk_periodos_evaluacion primary key (id_periodo_evaluacion),
    constraint periodos_evaluacion_id_ciclo_escolar_nombre_key unique (id_ciclo_escolar, nombre),
    constraint ck_periodos_evaluacion_tipo check (tipo in ('diagnostica', 'parcial', 'ordinario', 'extraordinario'))
);

create table calificaciones (
    id_calificacion       uniqueidentifier not null default newsequentialid(),
    id_alumno             uniqueidentifier not null,
    id_asignacion         uniqueidentifier not null,
    id_periodo_evaluacion uniqueidentifier not null,
    calificacion          decimal(4,2) not null,
    comentario            varchar(255),
    id_registrado_por     uniqueidentifier,
    creado_en             datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en        datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_calificaciones primary key (id_calificacion),
    constraint calificaciones_id_alumno_id_asignacion_id_periodo_evaluacio_key unique (id_alumno, id_asignacion, id_periodo_evaluacion),
    constraint calificaciones_calificacion_check check (((calificacion >= (0)) and (calificacion <= (10))))
);

create table asistencias (
    id_asistencia     uniqueidentifier not null default newsequentialid(),
    id_alumno         uniqueidentifier not null,
    id_asignacion     uniqueidentifier not null,
    fecha             date not null,
    estado            varchar(11) not null default 'presente',
    observaciones     varchar(max),
    id_registrado_por uniqueidentifier,
    creado_en         datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_asistencias primary key (id_asistencia),
    constraint asistencias_id_alumno_id_asignacion_fecha_key unique (id_alumno, id_asignacion, fecha),
    constraint ck_asistencias_estado check (estado in ('presente', 'falta', 'retardo', 'justificada'))
);

create table aspirantes (
    id_aspirante             uniqueidentifier not null default newsequentialid(),
    folio                    varchar(20),
    id_persona               uniqueidentifier not null,
    id_tutor                 uniqueidentifier,
    id_ciclo_escolar         uniqueidentifier,
    grado_interes            smallint,
    turno_interes            varchar(10),
    id_escuela_secundaria    smallint,
    origen                   varchar(19) not null default 'formulario_contacto',
    estado                   varchar(21) not null default 'nuevo',
    id_asignado_a            uniqueidentifier,
    como_se_entero           varchar(120),
    mensaje                  varchar(max),
    notas                    varchar(max),
    acepta_privacidad        bit not null default 0,
    acepta_privacidad_en     datetimeoffset(0),
    aviso_privacidad_version varchar(20),
    ip                       varchar(45),
    user_agent               varchar(255),
    convertido_en            datetimeoffset(0),
    creado_en                datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en           datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_aspirantes primary key (id_aspirante),
    constraint aspirantes_grado_interes_check check (((grado_interes >= 1) and (grado_interes <= 3))),
    constraint ck_aspirante_convertido check (((convertido_en is null) or (estado = 'inscrito'))),
    constraint ck_aspirantes_turno_interes check (turno_interes in ('matutino', 'vespertino')),
    constraint ck_aspirantes_origen check (origen in ('formulario_contacto', 'pagina_aspirantes', 'telefono', 'presencial', 'redes')),
    constraint ck_aspirantes_estado check (estado in ('nuevo', 'contactado', 'documentos_pendientes', 'inscrito', 'descartado'))
);

create table seguimientos_aspirante (
    id_seguimiento         uniqueidentifier not null default newsequentialid(),
    id_aspirante           uniqueidentifier not null,
    id_canal_contacto      smallint not null,
    fecha                  datetimeoffset(0) not null default sysdatetimeoffset(),
    notas                  varchar(max) not null,
    estado_anterior        varchar(21),
    estado_nuevo           varchar(21),
    fecha_proximo_contacto date,
    id_registrado_por      uniqueidentifier,
    creado_en              datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_seguimientos_aspirante primary key (id_seguimiento),
    constraint ck_seguimientos_aspirante_estado_anterior check (estado_anterior in ('nuevo', 'contactado', 'documentos_pendientes', 'inscrito', 'descartado')),
    constraint ck_seguimientos_aspirante_estado_nuevo check (estado_nuevo in ('nuevo', 'contactado', 'documentos_pendientes', 'inscrito', 'descartado'))
);

create table documentos (
    id_documento    uniqueidentifier not null default newsequentialid(),
    id_persona      uniqueidentifier not null,
    tipo            varchar(22) not null,
    estado          varchar(9) not null default 'pendiente',
    archivo_ruta    varchar(255),
    nombre_original varchar(255),
    tipo_archivo    varchar(100),
    tamano_bytes    bigint,
    observaciones   varchar(max),
    id_validado_por uniqueidentifier,
    validado_en     datetimeoffset(0),
    creado_en       datetimeoffset(0) not null default sysdatetimeoffset(),
    actualizado_en  datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_documentos primary key (id_documento),
    constraint ck_documento_tamano check (((tamano_bytes is null) or (tamano_bytes > 0))),
    constraint ck_documento_validado check (((estado <> 'validado') or (validado_en is not null))),
    constraint ck_documentos_tipo check (tipo in ('acta_nacimiento', 'curp', 'certificado_secundaria', 'fotografia', 'comprobante_domicilio', 'identificacion_tutor', 'otro')),
    constraint ck_documentos_estado check (estado in ('pendiente', 'recibido', 'validado', 'rechazado'))
);

create table movimientos_alumno (
    id_movimiento     uniqueidentifier not null default newsequentialid(),
    id_alumno         uniqueidentifier not null,
    id_ciclo_escolar  uniqueidentifier,
    tipo              varchar(15) not null,
    fecha             date not null default cast(getdate() as date),
    motivo            varchar(255),
    id_grupo_anterior uniqueidentifier,
    id_grupo_nuevo    uniqueidentifier,
    id_registrado_por uniqueidentifier,
    creado_en         datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_movimientos_alumno primary key (id_movimiento),
    constraint ck_movimientos_alumno_tipo check (tipo in ('alta', 'cambio_grupo', 'baja_temporal', 'baja_definitiva', 'egreso', 'reinscripcion'))
);

create table bitacora (
    id_bitacora          bigint not null identity(1,1),
    id_perfil            uniqueidentifier,
    correo_perfil        varchar(120),
    accion               varchar(40) not null,
    tabla_afectada       varchar(60),
    id_registro_afectado varchar(60),
    datos                varchar(max),
    ip                   varchar(45),
    creado_en            datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_bitacora primary key (id_bitacora),
    constraint ck_bitacora_datos_json check (datos is null or isjson(datos) = 1)
);

create table intentos_inicio_sesion (
    id_intento    bigint not null identity(1,1),
    identificador varchar(120) not null,
    ip            varchar(45),
    fue_exitoso   bit not null default 0,
    creado_en     datetimeoffset(0) not null default sysdatetimeoffset(),
    constraint pk_intentos_inicio_sesion primary key (id_intento)
);

-- ############################################################################
-- 2. llaves foráneas
-- ############################################################################

-- municipios
alter table municipios add constraint municipios_id_estado_fkey foreign key (id_estado) references estados(id_estado);

-- colonias
alter table colonias add constraint colonias_id_municipio_fkey foreign key (id_municipio) references municipios(id_municipio);

-- escuelas_secundaria
alter table escuelas_secundaria add constraint escuelas_secundaria_id_municipio_fkey foreign key (id_municipio) references municipios(id_municipio);

-- direcciones
alter table direcciones add constraint direcciones_id_colonia_fkey foreign key (id_colonia) references colonias(id_colonia);

-- personas
alter table personas add constraint personas_id_direccion_fkey foreign key (id_direccion) references direcciones(id_direccion);
alter table personas add constraint personas_id_genero_fkey foreign key (id_genero) references generos(id_genero);

-- telefonos
alter table telefonos add constraint telefonos_id_persona_fkey foreign key (id_persona) references personas(id_persona);
alter table telefonos add constraint telefonos_id_tipo_telefono_fkey foreign key (id_tipo_telefono) references tipos_telefono(id_tipo_telefono);

-- perfiles
alter table perfiles add constraint perfiles_id_persona_fkey foreign key (id_persona) references personas(id_persona);

-- alumnos
alter table alumnos add constraint alumnos_id_alumno_fkey foreign key (id_alumno) references personas(id_persona);
alter table alumnos add constraint alumnos_id_escuela_secundaria_fkey foreign key (id_escuela_secundaria) references escuelas_secundaria(id_escuela_secundaria);

-- docentes
alter table docentes add constraint docentes_id_area_fkey foreign key (id_area) references areas(id_area);
alter table docentes add constraint docentes_id_docente_fkey foreign key (id_docente) references personas(id_persona);

-- tutores
alter table tutores add constraint tutores_id_ocupacion_fkey foreign key (id_ocupacion) references ocupaciones(id_ocupacion);
alter table tutores add constraint tutores_id_tutor_fkey foreign key (id_tutor) references personas(id_persona);

-- alumno_tutor
alter table alumno_tutor add constraint alumno_tutor_id_alumno_fkey foreign key (id_alumno) references alumnos(id_alumno);
alter table alumno_tutor add constraint alumno_tutor_id_parentesco_fkey foreign key (id_parentesco) references parentescos(id_parentesco);
alter table alumno_tutor add constraint alumno_tutor_id_tutor_fkey foreign key (id_tutor) references tutores(id_tutor);

-- materias
alter table materias add constraint materias_id_area_fkey foreign key (id_area) references areas(id_area);
alter table materias add constraint materias_id_plan_estudio_fkey foreign key (id_plan_estudio) references planes_estudio(id_plan_estudio);

-- grupos
alter table grupos add constraint grupos_id_aula_fkey foreign key (id_aula) references aulas(id_aula);
alter table grupos add constraint grupos_id_ciclo_escolar_fkey foreign key (id_ciclo_escolar) references ciclos_escolares(id_ciclo_escolar);
alter table grupos add constraint grupos_id_docente_asesor_fkey foreign key (id_docente_asesor) references docentes(id_docente);

-- alumno_grupo
alter table alumno_grupo add constraint alumno_grupo_id_alumno_fkey foreign key (id_alumno) references alumnos(id_alumno);
alter table alumno_grupo add constraint alumno_grupo_id_grupo_fkey foreign key (id_grupo) references grupos(id_grupo);

-- asignaciones
alter table asignaciones add constraint asignaciones_id_docente_fkey foreign key (id_docente) references docentes(id_docente);
alter table asignaciones add constraint asignaciones_id_grupo_fkey foreign key (id_grupo) references grupos(id_grupo);
alter table asignaciones add constraint asignaciones_id_materia_fkey foreign key (id_materia) references materias(id_materia);

-- horarios
alter table horarios add constraint horarios_id_asignacion_fkey foreign key (id_asignacion) references asignaciones(id_asignacion);
alter table horarios add constraint horarios_id_aula_fkey foreign key (id_aula) references aulas(id_aula);

-- periodos_evaluacion
alter table periodos_evaluacion add constraint periodos_evaluacion_id_ciclo_escolar_fkey foreign key (id_ciclo_escolar) references ciclos_escolares(id_ciclo_escolar);

-- calificaciones
alter table calificaciones add constraint calificaciones_id_alumno_fkey foreign key (id_alumno) references alumnos(id_alumno);
alter table calificaciones add constraint calificaciones_id_asignacion_fkey foreign key (id_asignacion) references asignaciones(id_asignacion);
alter table calificaciones add constraint calificaciones_id_periodo_evaluacion_fkey foreign key (id_periodo_evaluacion) references periodos_evaluacion(id_periodo_evaluacion);
alter table calificaciones add constraint calificaciones_id_registrado_por_fkey foreign key (id_registrado_por) references perfiles(id_perfil);

-- asistencias
alter table asistencias add constraint asistencias_id_alumno_fkey foreign key (id_alumno) references alumnos(id_alumno);
alter table asistencias add constraint asistencias_id_asignacion_fkey foreign key (id_asignacion) references asignaciones(id_asignacion);
alter table asistencias add constraint asistencias_id_registrado_por_fkey foreign key (id_registrado_por) references perfiles(id_perfil);

-- aspirantes
alter table aspirantes add constraint aspirantes_id_asignado_a_fkey foreign key (id_asignado_a) references perfiles(id_perfil);
alter table aspirantes add constraint aspirantes_id_ciclo_escolar_fkey foreign key (id_ciclo_escolar) references ciclos_escolares(id_ciclo_escolar);
alter table aspirantes add constraint aspirantes_id_escuela_secundaria_fkey foreign key (id_escuela_secundaria) references escuelas_secundaria(id_escuela_secundaria);
alter table aspirantes add constraint aspirantes_id_persona_fkey foreign key (id_persona) references personas(id_persona);
alter table aspirantes add constraint aspirantes_id_tutor_fkey foreign key (id_tutor) references tutores(id_tutor);

-- seguimientos_aspirante
alter table seguimientos_aspirante add constraint seguimientos_aspirante_id_aspirante_fkey foreign key (id_aspirante) references aspirantes(id_aspirante);
alter table seguimientos_aspirante add constraint seguimientos_aspirante_id_canal_contacto_fkey foreign key (id_canal_contacto) references canales_contacto(id_canal_contacto);
alter table seguimientos_aspirante add constraint seguimientos_aspirante_id_registrado_por_fkey foreign key (id_registrado_por) references perfiles(id_perfil);

-- documentos
alter table documentos add constraint documentos_id_persona_fkey foreign key (id_persona) references personas(id_persona);
alter table documentos add constraint documentos_id_validado_por_fkey foreign key (id_validado_por) references perfiles(id_perfil);

-- movimientos_alumno
alter table movimientos_alumno add constraint movimientos_alumno_id_alumno_fkey foreign key (id_alumno) references alumnos(id_alumno);
alter table movimientos_alumno add constraint movimientos_alumno_id_ciclo_escolar_fkey foreign key (id_ciclo_escolar) references ciclos_escolares(id_ciclo_escolar);
alter table movimientos_alumno add constraint movimientos_alumno_id_grupo_anterior_fkey foreign key (id_grupo_anterior) references grupos(id_grupo);
alter table movimientos_alumno add constraint movimientos_alumno_id_grupo_nuevo_fkey foreign key (id_grupo_nuevo) references grupos(id_grupo);
alter table movimientos_alumno add constraint movimientos_alumno_id_registrado_por_fkey foreign key (id_registrado_por) references perfiles(id_perfil);

-- bitacora
alter table bitacora add constraint bitacora_id_perfil_fkey foreign key (id_perfil) references perfiles(id_perfil);

-- ############################################################################
-- 3. índices
--    los únicos con where solo exigen no repetir cuando el dato existe
-- ############################################################################

create unique index personas_curp_key on personas (curp) where curp is not null;
create unique index docentes_cedula_profesional_key on docentes (cedula_profesional) where cedula_profesional is not null;
create unique index planes_estudio_clave_key on planes_estudio (clave) where clave is not null;
create unique index materias_id_plan_estudio_clave_key on materias (id_plan_estudio, clave) where clave is not null;
create unique index ux_ocupaciones_nombre on ocupaciones (nombre);
create unique index ux_aulas_nombre on aulas (nombre);
create unique index ux_canales_contacto_nombre on canales_contacto (nombre);
create unique index ux_estados_nombre on estados (nombre);
create unique index ux_municipios_nombre on municipios (id_estado, nombre);
create index ix_colonias_cp on colonias (codigo_postal);
create unique index ux_colonias_nombre on colonias (id_municipio, nombre, codigo_postal);
create index ix_direcciones_colonia on direcciones (id_colonia);
create index ix_personas_correo on personas (correo) where correo is not null;
create index ix_personas_nombre on personas (apellido_paterno, apellido_materno, nombre);
create index ix_telefonos_numero on telefonos (numero);
create index ix_telefonos_persona on telefonos (id_persona);
create unique index ux_telefono_principal on telefonos (id_persona) where es_principal = 1;
create index ix_perfiles_rol on perfiles (rol);
create index ix_alumnos_estado on alumnos (estado);
create unique index ux_alumno_tutor_principal on alumno_tutor (id_alumno) where contacto_principal = 1;
create unique index ux_ciclo_activo on ciclos_escolares (activo) where activo = 1;
create index ix_materias_semestre on materias (semestre);
create index ix_grupos_ciclo on grupos (id_ciclo_escolar);
create index ix_alumno_grupo_grupo on alumno_grupo (id_grupo);
create index ix_asignaciones_docente on asignaciones (id_docente);
create index ix_horarios_asignacion on horarios (id_asignacion);
create unique index ux_horarios_asignacion_dia_inicio on horarios (id_asignacion, dia_semana, hora_inicio);
create unique index ux_periodos_ciclo_orden on periodos_evaluacion (id_ciclo_escolar, orden);
create index ix_calificaciones_alumno on calificaciones (id_alumno);
create index ix_calificaciones_periodo on calificaciones (id_periodo_evaluacion);
create index ix_asistencias_fecha on asistencias (fecha);
create index ix_aspirantes_creado on aspirantes (creado_en desc);
create index ix_aspirantes_estado on aspirantes (estado);
create index ix_aspirantes_ip on aspirantes (ip, creado_en);
create index ix_aspirantes_persona on aspirantes (id_persona);
create unique index ux_aspirantes_folio on aspirantes (folio) where folio is not null;
create index ix_seguimientos_aspirante on seguimientos_aspirante (id_aspirante, fecha desc);
create index ix_documentos_persona on documentos (id_persona);
create index ix_movimientos_alumno on movimientos_alumno (id_alumno, fecha desc);
create index ix_bitacora_fecha on bitacora (creado_en desc);
create index ix_bitacora_perfil on bitacora (id_perfil);
create index ix_bitacora_tabla on bitacora (tabla_afectada, id_registro_afectado);
create index ix_intentos_inicio_sesion_fecha on intentos_inicio_sesion (creado_en desc);
create index ix_intentos_inicio_sesion_identificador on intentos_inicio_sesion (identificador);

go
