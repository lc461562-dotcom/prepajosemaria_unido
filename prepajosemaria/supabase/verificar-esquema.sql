-- ============================================================================
--  VERIFICACIÓN DEL ESQUEMA
--
--  Pega este archivo completo en Supabase → SQL Editor y ejecútalo.
--
--  No modifica nada: solo revisa si la base tiene todos los objetos de la
--  versión actual (0001 a 0007).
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
    ('bitacora'),
    ('calificaciones'),
    ('ciclos_escolares'),
    ('direcciones'),
    ('docentes'),
    ('documentos'),
    ('escuelas_secundaria'),
    ('generos'),
    ('grupos'),
    ('horarios'),
    ('intentos_login'),
    ('materias'),
    ('movimientos_alumno'),
    ('parentescos'),
    ('perfiles'),
    ('periodos_evaluacion'),
    ('personas'),
    ('planes_estudio'),
    ('seguimiento_aspirante'),
    ('telefonos'),
    ('tipos_telefono'),
    ('tutores')
  ) as t(nombre);

-- ----------------------------------------------------------------------------
-- 2. COLUMNAS NUEVAS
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
    ('alumnos', 'correo_acceso'),
    ('alumnos', 'fecha_baja'),
    ('alumnos', 'motivo_baja'),
    ('perfiles', 'debe_cambiar_password'),
    ('telefonos', 'numero_digitos'),
    ('aspirantes', 'folio'),
    ('aspirantes', 'tutor_nombre'),
    ('aspirantes', 'tutor_telefono'),
    ('aspirantes', 'tutor_correo'),
    ('aspirantes', 'turno_interes'),
    ('aspirantes', 'escuela_secundaria_id'),
    ('aspirantes', 'como_se_entero'),
    ('aspirantes', 'notas'),
    ('aspirantes', 'acepta_privacidad_en'),
    ('aspirantes', 'aviso_privacidad_version'),
    ('aspirantes', 'ip'),
    ('aspirantes', 'user_agent'),
    ('aspirantes', 'persona_id'),
    ('aspirantes', 'alumno_id'),
    ('aspirantes', 'convertido_en'),
    ('aspirantes', 'ultimo_contacto_en'),
    ('aspirantes', 'proximo_contacto_en'),
    ('aspirantes', 'telefono_digitos'),
    ('documentos', 'nombre_original'),
    ('documentos', 'mime_type'),
    ('documentos', 'tamano_bytes')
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
    ('rol_actual'),
    ('es_administrativo'),
    ('persona_actual'),
    ('alumno_actual'),
    ('puede_ver_alumno'),
    ('puede_ver_persona'),
    ('docente_imparte'),
    ('proteger_perfil'),
    ('tocar_actualizado'),
    ('asignar_folio_aspirante'),
    ('marcar_privacidad_aspirante'),
    ('validar_horario'),
    ('validar_calificacion')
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
    ('vista_horario_alumno'),
    ('vista_boleta'),
    ('vista_asistencia_resumen')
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
    ('tr_perfiles_proteger'),
    ('tr_aspirantes_actualizado'),
    ('tr_aspirantes_folio'),
    ('tr_aspirantes_privacidad'),
    ('tr_documentos_actualizado'),
    ('tr_horarios_validar'),
    ('tr_calificaciones_validar')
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
    ('ux_alumnos_correo_acceso'),
    ('ux_aspirantes_folio'),
    ('ix_aspirantes_correo'),
    ('ix_aspirantes_telefono_digitos'),
    ('ix_seguimiento_aspirante'),
    ('ix_documentos_aspirante'),
    ('ix_documentos_alumno'),
    ('ix_movimientos_alumno'),
    ('ix_telefonos_digitos'),
    ('ux_alumno_tutor_principal'),
    ('ux_periodos_ciclo_orden'),
    ('ux_horarios_asignacion_dia_inicio')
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
    ('aspirantes_registro_publico'),
    ('aspirantes_ver'),
    ('aspirantes_editar'),
    ('aspirantes_borrar'),
    ('seguimiento_aspirante_admin'),
    ('documentos_admin'),
    ('movimientos_alumno_ver'),
    ('movimientos_alumno_crear'),
    ('bitacora_ver')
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
     'asistencias', 'aspirantes', 'bitacora', 'calificaciones',
     'ciclos_escolares', 'direcciones', 'docentes', 'documentos',
     'escuelas_secundaria', 'generos', 'grupos', 'horarios',
     'intentos_login', 'materias', 'movimientos_alumno', 'parentescos',
     'perfiles', 'periodos_evaluacion', 'personas', 'planes_estudio',
     'seguimiento_aspirante', 'telefonos', 'tipos_telefono', 'tutores'
   );

-- ----------------------------------------------------------------------------
-- 9. RESULTADO
-- ----------------------------------------------------------------------------
-- Revisión manual de la política pública del formulario.
select policyname, cmd, with_check
  from pg_policies
 where schemaname = 'public'
   and tablename = 'aspirantes'
   and policyname = 'aspirantes_registro_publico';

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
