-- ============================================================================
--  VERIFICACIÓN DEL ESQUEMA
--
--  Pega este archivo completo en Supabase → SQL Editor y ejecútalo.
--
--  No modifica nada: solo revisa si la base tiene todos los objetos de la
--  versión actual (la que crean 01_tablas.sql y 02_seguridad_y_funciones.sql).
--
--  Al final:
--    · Lista los objetos que faltan.
--    · Muestra un resumen con "ESQUEMA COMPLETO" o "ESQUEMA INCOMPLETO".
-- ============================================================================

drop table if exists verificacion_esquema;

create temp table verificacion_esquema (
  tipo   text not null,
  objeto text not null,
  existe boolean not null
);

-- ----------------------------------------------------------------------------
-- 1. TABLAS
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'tabla', t.nombre,
       exists (
         select 1
           from information_schema.tables i
          where i.table_schema = 'public'
            and i.table_name = t.nombre
            and i.table_type = 'BASE TABLE'
       )
  from (values
    ('alumno_grupo'),
    ('alumno_tutor'),
    ('alumnos'),
    ('areas'),
    ('asignaciones'),
    ('asistencias'),
    ('aspirantes'),
    ('aulas'),
    ('bitacora'),
    ('calificaciones'),
    ('canales_contacto'),
    ('ciclos_escolares'),
    ('colonias'),
    ('direcciones'),
    ('docentes'),
    ('documentos'),
    ('escuelas_secundaria'),
    ('estados'),
    ('generos'),
    ('grupos'),
    ('horarios'),
    ('intentos_inicio_sesion'),
    ('materias'),
    ('movimientos_alumno'),
    ('municipios'),
    ('ocupaciones'),
    ('parentescos'),
    ('perfiles'),
    ('periodos_evaluacion'),
    ('personas'),
    ('planes_estudio'),
    ('seguimientos_aspirante'),
    ('telefonos'),
    ('tipos_telefono'),
    ('tutores')
  ) as t(nombre);

-- ----------------------------------------------------------------------------
-- 2. COLUMNAS (todas, con su nombre actual)
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'columna', c.tabla || '.' || c.columna,
       exists (
         select 1
           from information_schema.columns i
          where i.table_schema = 'public'
            and i.table_name = c.tabla
            and i.column_name = c.columna
       )
  from (values
    ('alumno_grupo', 'id_alumno_grupo'),
    ('alumno_grupo', 'id_alumno'),
    ('alumno_grupo', 'id_grupo'),
    ('alumno_grupo', 'fecha_alta'),
    ('alumno_grupo', 'activo'),
    ('alumno_grupo', 'creado_en'),
    ('alumno_tutor', 'id_alumno'),
    ('alumno_tutor', 'id_tutor'),
    ('alumno_tutor', 'id_parentesco'),
    ('alumno_tutor', 'contacto_principal'),
    ('alumno_tutor', 'puede_ver_calificaciones'),
    ('alumno_tutor', 'creado_en'),
    ('alumnos', 'id_alumno'),
    ('alumnos', 'matricula'),
    ('alumnos', 'id_escuela_secundaria'),
    ('alumnos', 'foto_ruta'),
    ('alumnos', 'fecha_ingreso'),
    ('alumnos', 'estado'),
    ('alumnos', 'creado_en'),
    ('alumnos', 'actualizado_en'),
    ('areas', 'id_area'),
    ('areas', 'nombre'),
    ('asignaciones', 'id_asignacion'),
    ('asignaciones', 'id_grupo'),
    ('asignaciones', 'id_materia'),
    ('asignaciones', 'id_docente'),
    ('asignaciones', 'creado_en'),
    ('asistencias', 'id_asistencia'),
    ('asistencias', 'id_alumno'),
    ('asistencias', 'id_asignacion'),
    ('asistencias', 'fecha'),
    ('asistencias', 'estado'),
    ('asistencias', 'observaciones'),
    ('asistencias', 'id_registrado_por'),
    ('asistencias', 'creado_en'),
    ('aspirantes', 'id_aspirante'),
    ('aspirantes', 'folio'),
    ('aspirantes', 'id_persona'),
    ('aspirantes', 'id_tutor'),
    ('aspirantes', 'id_ciclo_escolar'),
    ('aspirantes', 'grado_interes'),
    ('aspirantes', 'turno_interes'),
    ('aspirantes', 'id_escuela_secundaria'),
    ('aspirantes', 'origen'),
    ('aspirantes', 'estado'),
    ('aspirantes', 'id_asignado_a'),
    ('aspirantes', 'como_se_entero'),
    ('aspirantes', 'mensaje'),
    ('aspirantes', 'notas'),
    ('aspirantes', 'acepta_privacidad'),
    ('aspirantes', 'acepta_privacidad_en'),
    ('aspirantes', 'aviso_privacidad_version'),
    ('aspirantes', 'ip'),
    ('aspirantes', 'user_agent'),
    ('aspirantes', 'convertido_en'),
    ('aspirantes', 'creado_en'),
    ('aspirantes', 'actualizado_en'),
    ('aulas', 'id_aula'),
    ('aulas', 'nombre'),
    ('bitacora', 'id_bitacora'),
    ('bitacora', 'id_perfil'),
    ('bitacora', 'correo_perfil'),
    ('bitacora', 'accion'),
    ('bitacora', 'tabla_afectada'),
    ('bitacora', 'id_registro_afectado'),
    ('bitacora', 'datos'),
    ('bitacora', 'ip'),
    ('bitacora', 'creado_en'),
    ('calificaciones', 'id_calificacion'),
    ('calificaciones', 'id_alumno'),
    ('calificaciones', 'id_asignacion'),
    ('calificaciones', 'id_periodo_evaluacion'),
    ('calificaciones', 'calificacion'),
    ('calificaciones', 'comentario'),
    ('calificaciones', 'id_registrado_por'),
    ('calificaciones', 'creado_en'),
    ('calificaciones', 'actualizado_en'),
    ('canales_contacto', 'id_canal_contacto'),
    ('canales_contacto', 'nombre'),
    ('ciclos_escolares', 'id_ciclo_escolar'),
    ('ciclos_escolares', 'nombre'),
    ('ciclos_escolares', 'fecha_inicio'),
    ('ciclos_escolares', 'fecha_fin'),
    ('ciclos_escolares', 'activo'),
    ('ciclos_escolares', 'creado_en'),
    ('ciclos_escolares', 'actualizado_en'),
    ('colonias', 'id_colonia'),
    ('colonias', 'id_municipio'),
    ('colonias', 'nombre'),
    ('colonias', 'codigo_postal'),
    ('direcciones', 'id_direccion'),
    ('direcciones', 'calle'),
    ('direcciones', 'numero_exterior'),
    ('direcciones', 'numero_interior'),
    ('direcciones', 'id_colonia'),
    ('direcciones', 'referencias'),
    ('direcciones', 'creado_en'),
    ('direcciones', 'actualizado_en'),
    ('docentes', 'id_docente'),
    ('docentes', 'cedula_profesional'),
    ('docentes', 'id_area'),
    ('docentes', 'activo'),
    ('docentes', 'creado_en'),
    ('docentes', 'actualizado_en'),
    ('documentos', 'id_documento'),
    ('documentos', 'id_persona'),
    ('documentos', 'tipo'),
    ('documentos', 'estado'),
    ('documentos', 'archivo_ruta'),
    ('documentos', 'nombre_original'),
    ('documentos', 'tipo_archivo'),
    ('documentos', 'tamano_bytes'),
    ('documentos', 'observaciones'),
    ('documentos', 'id_validado_por'),
    ('documentos', 'validado_en'),
    ('documentos', 'creado_en'),
    ('documentos', 'actualizado_en'),
    ('escuelas_secundaria', 'id_escuela_secundaria'),
    ('escuelas_secundaria', 'nombre'),
    ('escuelas_secundaria', 'id_municipio'),
    ('estados', 'id_estado'),
    ('estados', 'nombre'),
    ('generos', 'id_genero'),
    ('generos', 'nombre'),
    ('grupos', 'id_grupo'),
    ('grupos', 'id_ciclo_escolar'),
    ('grupos', 'semestre'),
    ('grupos', 'nombre'),
    ('grupos', 'turno'),
    ('grupos', 'id_aula'),
    ('grupos', 'capacidad'),
    ('grupos', 'id_docente_asesor'),
    ('grupos', 'activo'),
    ('grupos', 'creado_en'),
    ('grupos', 'actualizado_en'),
    ('horarios', 'id_horario'),
    ('horarios', 'id_asignacion'),
    ('horarios', 'dia_semana'),
    ('horarios', 'hora_inicio'),
    ('horarios', 'hora_fin'),
    ('horarios', 'id_aula'),
    ('intentos_inicio_sesion', 'id_intento'),
    ('intentos_inicio_sesion', 'identificador'),
    ('intentos_inicio_sesion', 'ip'),
    ('intentos_inicio_sesion', 'fue_exitoso'),
    ('intentos_inicio_sesion', 'creado_en'),
    ('materias', 'id_materia'),
    ('materias', 'id_plan_estudio'),
    ('materias', 'id_area'),
    ('materias', 'clave'),
    ('materias', 'nombre'),
    ('materias', 'semestre'),
    ('materias', 'horas_semana'),
    ('materias', 'creditos'),
    ('materias', 'tipo'),
    ('materias', 'activa'),
    ('materias', 'creado_en'),
    ('materias', 'actualizado_en'),
    ('movimientos_alumno', 'id_movimiento'),
    ('movimientos_alumno', 'id_alumno'),
    ('movimientos_alumno', 'id_ciclo_escolar'),
    ('movimientos_alumno', 'tipo'),
    ('movimientos_alumno', 'fecha'),
    ('movimientos_alumno', 'motivo'),
    ('movimientos_alumno', 'id_grupo_anterior'),
    ('movimientos_alumno', 'id_grupo_nuevo'),
    ('movimientos_alumno', 'id_registrado_por'),
    ('movimientos_alumno', 'creado_en'),
    ('municipios', 'id_municipio'),
    ('municipios', 'id_estado'),
    ('municipios', 'nombre'),
    ('ocupaciones', 'id_ocupacion'),
    ('ocupaciones', 'nombre'),
    ('parentescos', 'id_parentesco'),
    ('parentescos', 'nombre'),
    ('perfiles', 'id_perfil'),
    ('perfiles', 'id_persona'),
    ('perfiles', 'rol'),
    ('perfiles', 'activo'),
    ('perfiles', 'debe_cambiar_contrasena'),
    ('perfiles', 'ultimo_acceso_en'),
    ('perfiles', 'creado_en'),
    ('perfiles', 'actualizado_en'),
    ('periodos_evaluacion', 'id_periodo_evaluacion'),
    ('periodos_evaluacion', 'id_ciclo_escolar'),
    ('periodos_evaluacion', 'nombre'),
    ('periodos_evaluacion', 'tipo'),
    ('periodos_evaluacion', 'orden'),
    ('periodos_evaluacion', 'fecha_inicio'),
    ('periodos_evaluacion', 'fecha_fin'),
    ('personas', 'id_persona'),
    ('personas', 'nombre'),
    ('personas', 'apellido_paterno'),
    ('personas', 'apellido_materno'),
    ('personas', 'curp'),
    ('personas', 'fecha_nacimiento'),
    ('personas', 'id_genero'),
    ('personas', 'correo'),
    ('personas', 'id_direccion'),
    ('personas', 'creado_en'),
    ('personas', 'actualizado_en'),
    ('planes_estudio', 'id_plan_estudio'),
    ('planes_estudio', 'nombre'),
    ('planes_estudio', 'clave'),
    ('planes_estudio', 'anio'),
    ('planes_estudio', 'vigente'),
    ('planes_estudio', 'creado_en'),
    ('planes_estudio', 'actualizado_en'),
    ('seguimientos_aspirante', 'id_seguimiento'),
    ('seguimientos_aspirante', 'id_aspirante'),
    ('seguimientos_aspirante', 'id_canal_contacto'),
    ('seguimientos_aspirante', 'fecha'),
    ('seguimientos_aspirante', 'notas'),
    ('seguimientos_aspirante', 'estado_anterior'),
    ('seguimientos_aspirante', 'estado_nuevo'),
    ('seguimientos_aspirante', 'fecha_proximo_contacto'),
    ('seguimientos_aspirante', 'id_registrado_por'),
    ('seguimientos_aspirante', 'creado_en'),
    ('telefonos', 'id_telefono'),
    ('telefonos', 'id_persona'),
    ('telefonos', 'id_tipo_telefono'),
    ('telefonos', 'numero'),
    ('telefonos', 'es_principal'),
    ('telefonos', 'creado_en'),
    ('tipos_telefono', 'id_tipo_telefono'),
    ('tipos_telefono', 'nombre'),
    ('tutores', 'id_tutor'),
    ('tutores', 'id_ocupacion'),
    ('tutores', 'creado_en'),
    ('tutores', 'actualizado_en')
  ) as c(tabla, columna);

-- ----------------------------------------------------------------------------
-- 3. FUNCIONES
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'funcion', f.nombre,
       exists (
         select 1
           from pg_proc p
           join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public'
            and p.proname = f.nombre
       )
  from (values
    ('alumno_actual'),
    ('asignar_folio_aspirante'),
    ('clave_texto'),
    ('correo_acceso_de_matricula'),
    ('crear_direccion'),
    ('directorio_docentes'),
    ('docente_imparte'),
    ('es_administrativo'),
    ('grupos_apellido'),
    ('marcar_privacidad_aspirante'),
    ('nombre_propio'),
    ('obtener_catalogo'),
    ('obtener_ciclo'),
    ('obtener_colonia'),
    ('obtener_escuela'),
    ('obtener_estado'),
    ('obtener_municipio'),
    ('obtener_municipio_por_nombre'),
    ('persona_actual'),
    ('proteger_perfil'),
    ('puede_ver_alumno'),
    ('puede_ver_persona'),
    ('registrar_alumno'),
    ('registrar_aspirante'),
    ('registrar_docente'),
    ('rol_actual'),
    ('separar_apellidos'),
    ('separar_nombre_completo'),
    ('texto_limpio'),
    ('tocar_actualizado'),
    ('validar_alumno_grupo'),
    ('validar_asignacion'),
    ('validar_calificacion'),
    ('validar_horario'),
    ('validar_registro_academico')
  ) as f(nombre);

-- ----------------------------------------------------------------------------
-- 4. VISTAS
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'vista', v.nombre,
       exists (
         select 1
           from pg_views
          where schemaname = 'public'
            and viewname = v.nombre
       )
  from (values
    ('vista_alumno_detalle'),
    ('vista_asistencia_resumen'),
    ('vista_aspirantes'),
    ('vista_boleta'),
    ('vista_horario_alumno'),
    ('vista_kardex')
  ) as v(nombre);

-- ----------------------------------------------------------------------------
-- 5. TRIGGERS
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'trigger', t.nombre,
       exists (
         select 1
           from pg_trigger tg
           join pg_class c on c.oid = tg.tgrelid
           join pg_namespace n on n.oid = c.relnamespace
          where n.nspname = 'public'
            and tg.tgname = t.nombre
            and not tg.tgisinternal
       )
  from (values
    ('tr_alumno_grupo_un_activo'),
    ('tr_alumnos_actualizado'),
    ('tr_asignaciones_integridad'),
    ('tr_asistencias_integridad'),
    ('tr_aspirantes_actualizado'),
    ('tr_aspirantes_folio'),
    ('tr_aspirantes_privacidad'),
    ('tr_calificaciones_actualizado'),
    ('tr_calificaciones_integridad'),
    ('tr_calificaciones_validar'),
    ('tr_ciclos_escolares_actualizado'),
    ('tr_direcciones_actualizado'),
    ('tr_docentes_actualizado'),
    ('tr_documentos_actualizado'),
    ('tr_grupos_actualizado'),
    ('tr_horarios_validar'),
    ('tr_materias_actualizado'),
    ('tr_perfiles_actualizado'),
    ('tr_perfiles_proteger'),
    ('tr_personas_actualizado'),
    ('tr_planes_estudio_actualizado'),
    ('tr_tutores_actualizado')
  ) as t(nombre);

-- ----------------------------------------------------------------------------
-- 6. ÍNDICES
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'indice', i.nombre,
       exists (
         select 1
           from pg_indexes
          where schemaname = 'public'
            and indexname = i.nombre
       )
  from (values
    ('ix_alumno_grupo_grupo'),
    ('ix_alumnos_estado'),
    ('ix_asignaciones_docente'),
    ('ix_asistencias_fecha'),
    ('ix_aspirantes_creado'),
    ('ix_aspirantes_estado'),
    ('ix_aspirantes_ip'),
    ('ix_aspirantes_persona'),
    ('ix_bitacora_fecha'),
    ('ix_bitacora_perfil'),
    ('ix_bitacora_tabla'),
    ('ix_calificaciones_alumno'),
    ('ix_calificaciones_periodo'),
    ('ix_colonias_cp'),
    ('ix_direcciones_colonia'),
    ('ix_documentos_persona'),
    ('ix_grupos_ciclo'),
    ('ix_horarios_asignacion'),
    ('ix_intentos_inicio_sesion_fecha'),
    ('ix_intentos_inicio_sesion_identificador'),
    ('ix_materias_semestre'),
    ('ix_movimientos_alumno'),
    ('ix_perfiles_rol'),
    ('ix_personas_correo'),
    ('ix_personas_nombre'),
    ('ix_seguimientos_aspirante'),
    ('ix_telefonos_numero'),
    ('ix_telefonos_persona'),
    ('ux_alumno_tutor_principal'),
    ('ux_aspirantes_folio'),
    ('ux_aulas_nombre'),
    ('ux_canales_contacto_nombre'),
    ('ux_ciclo_activo'),
    ('ux_colonias_nombre'),
    ('ux_estados_nombre'),
    ('ux_horarios_asignacion_dia_inicio'),
    ('ux_municipios_nombre'),
    ('ux_ocupaciones_nombre'),
    ('ux_periodos_ciclo_orden'),
    ('ux_telefono_principal'),
    ('ux_telefonos_persona_numero')
  ) as i(nombre);

-- ----------------------------------------------------------------------------
-- 7. POLÍTICAS RLS
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'politica', p.nombre,
       exists (
         select 1
           from pg_policies
          where schemaname = 'public'
            and policyname = p.nombre
       )
  from (values
    ('alumno_grupo_admin'),
    ('alumno_grupo_ver'),
    ('alumno_tutor_admin'),
    ('alumno_tutor_ver'),
    ('alumnos_admin'),
    ('alumnos_ver'),
    ('areas_admin'),
    ('areas_ver'),
    ('asignaciones_admin'),
    ('asignaciones_ver'),
    ('asistencias_borrar'),
    ('asistencias_capturar'),
    ('asistencias_editar'),
    ('asistencias_ver'),
    ('aspirantes_borrar'),
    ('aspirantes_editar'),
    ('aspirantes_ver'),
    ('aulas_admin'),
    ('aulas_ver'),
    ('bitacora_ver'),
    ('calificaciones_borrar'),
    ('calificaciones_capturar'),
    ('calificaciones_editar'),
    ('calificaciones_ver'),
    ('canales_contacto_admin'),
    ('canales_contacto_ver'),
    ('ciclos_escolares_admin'),
    ('ciclos_escolares_ver'),
    ('colonias_admin'),
    ('colonias_ver'),
    ('direcciones_admin'),
    ('direcciones_ver'),
    ('docentes_admin'),
    ('docentes_ver'),
    ('documentos_admin'),
    ('escuelas_secundaria_admin'),
    ('escuelas_secundaria_ver'),
    ('estados_admin'),
    ('estados_ver'),
    ('generos_admin'),
    ('generos_ver'),
    ('grupos_admin'),
    ('grupos_ver'),
    ('horarios_admin'),
    ('horarios_ver'),
    ('materias_admin'),
    ('materias_ver'),
    ('movimientos_alumno_crear'),
    ('movimientos_alumno_ver'),
    ('municipios_admin'),
    ('municipios_ver'),
    ('ocupaciones_admin'),
    ('ocupaciones_ver'),
    ('parentescos_admin'),
    ('parentescos_ver'),
    ('perfiles_admin'),
    ('perfiles_editar_propio'),
    ('perfiles_ver'),
    ('periodos_evaluacion_admin'),
    ('periodos_evaluacion_ver'),
    ('personas_admin'),
    ('personas_ver'),
    ('planes_estudio_admin'),
    ('planes_estudio_ver'),
    ('seguimientos_aspirante_admin'),
    ('telefonos_admin'),
    ('telefonos_ver'),
    ('tipos_telefono_admin'),
    ('tipos_telefono_ver'),
    ('tutores_admin'),
    ('tutores_ver')
  ) as p(nombre);

-- ----------------------------------------------------------------------------
-- 8. RLS ACTIVO EN LAS TABLAS ESPERADAS
-- ----------------------------------------------------------------------------
insert into verificacion_esquema (tipo, objeto, existe)
select 'rls', c.relname, c.relrowsecurity
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public'
   and c.relkind = 'r'
   and c.relname in (
     'alumno_grupo', 'alumno_tutor', 'alumnos', 'areas', 'asignaciones',
     'asistencias', 'aspirantes', 'aulas', 'bitacora', 'calificaciones',
     'canales_contacto', 'ciclos_escolares', 'colonias', 'direcciones',
     'docentes', 'documentos', 'escuelas_secundaria', 'estados', 'generos',
     'grupos', 'horarios', 'intentos_inicio_sesion', 'materias',
     'movimientos_alumno', 'municipios', 'ocupaciones', 'parentescos',
     'perfiles', 'periodos_evaluacion', 'personas', 'planes_estudio',
     'seguimientos_aspirante', 'telefonos', 'tipos_telefono', 'tutores'
   );

-- ----------------------------------------------------------------------------
-- 9. RESULTADO
-- ----------------------------------------------------------------------------
-- El sitio público no inserta directo en `aspirantes`: usa la función
-- registrar_aspirante(). Debe salir vacío (anon sin permisos de tabla).
select table_name, privilege_type
  from information_schema.role_table_grants
 where table_schema = 'public'
   and grantee = 'anon';

select tipo, objeto
  from verificacion_esquema
 where not existe
 order by tipo, objeto;

-- Este debe ser el último resultado que muestre el SQL Editor:
-- 0 faltantes y "ESQUEMA COMPLETO".
select count(*) filter (where not existe) as objetos_faltantes,
       count(*)                         as objetos_revisados,
       case
         when count(*) filter (where not existe) = 0 then 'ESQUEMA COMPLETO'
         else 'ESQUEMA INCOMPLETO'
       end as resultado
  from verificacion_esquema;
