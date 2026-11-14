-- ============================================================================
--  Consultas listas para el portal
--
--  Cada consulta trae marcado el parámetro que hay que cambiar.
--  Desde el frontend se hacen sobre las vistas; RLS filtra solo.
--  id_alumno vale lo mismo que el id_persona del alumno.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Ficha del alumno (por matrícula)
-- ----------------------------------------------------------------------------
select *
from public.vista_alumno_detalle
where matricula = '26-0001';

-- ----------------------------------------------------------------------------
-- 2. Horario semanal del alumno
-- ----------------------------------------------------------------------------
select dia_semana, hora_inicio, hora_fin, materia, docente, aula
from public.vista_horario_alumno
where id_alumno = (select id_alumno from public.alumnos where matricula = '26-0001')
order by dia_semana, hora_inicio;

-- ----------------------------------------------------------------------------
-- 3. Boleta completa
-- ----------------------------------------------------------------------------
select periodo, orden, materia, docente, calificacion
from public.vista_boleta
where id_alumno = (select id_alumno from public.alumnos where matricula = '26-0001')
order by orden, materia;

-- ----------------------------------------------------------------------------
-- 4. Promedio por periodo
-- ----------------------------------------------------------------------------
select periodo, orden, round(avg(calificacion), 2) as promedio, count(*) as materias
from public.vista_boleta
where id_alumno = (select id_alumno from public.alumnos where matricula = '26-0001')
group by periodo, orden
order by orden;

-- ----------------------------------------------------------------------------
-- 5. Resumen de asistencia por materia
-- ----------------------------------------------------------------------------
select materia, presentes, faltas, retardos, justificadas, total_clases
from public.vista_asistencia_resumen
where id_alumno = (select id_alumno from public.alumnos where matricula = '26-0001')
order by materia;

-- ----------------------------------------------------------------------------
-- 6. Alumnos del grupo activo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo, g.turno,
       al.matricula,
       concat_ws(' ', p.apellido_paterno, p.apellido_materno) || ', ' || p.nombre as alumno
from public.grupos g
join public.ciclos_escolares c on c.id_ciclo_escolar = g.id_ciclo_escolar and c.activo
join public.alumno_grupo ag on ag.id_grupo = g.id_grupo and ag.activo
join public.alumnos al on al.id_alumno = ag.id_alumno
join public.personas p on p.id_persona = al.id_alumno
order by g.semestre, g.nombre, p.apellido_paterno, p.apellido_materno, p.nombre;

-- ----------------------------------------------------------------------------
-- 7. Materias y docentes de un grupo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo,
       m.nombre as materia,
       concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno) as docente
from public.asignaciones a
join public.grupos g on g.id_grupo = a.id_grupo
join public.ciclos_escolares c on c.id_ciclo_escolar = g.id_ciclo_escolar and c.activo
join public.materias m on m.id_materia = a.id_materia
left join public.docentes d on d.id_docente = a.id_docente
left join public.personas p on p.id_persona = d.id_docente
order by g.semestre, g.nombre, m.nombre;

-- ----------------------------------------------------------------------------
-- 8. Horario completo del grupo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo, h.dia_semana,
       h.hora_inicio, h.hora_fin,
       m.nombre as materia,
       concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno) as docente,
       coalesce(au.nombre, ag.nombre) as aula
from public.horarios h
left join public.aulas au on au.id_aula = h.id_aula
join public.asignaciones a on a.id_asignacion = h.id_asignacion
join public.grupos g on g.id_grupo = a.id_grupo
left join public.aulas ag on ag.id_aula = g.id_aula
join public.materias m on m.id_materia = a.id_materia
left join public.docentes d on d.id_docente = a.id_docente
left join public.personas p on p.id_persona = d.id_docente
order by g.semestre, g.nombre, h.dia_semana, h.hora_inicio;

-- ----------------------------------------------------------------------------
-- 9. Verificación del catálogo: materias por semestre
-- ----------------------------------------------------------------------------
select semestre, count(*) as materias
from public.materias
group by semestre
order by semestre;

-- ----------------------------------------------------------------------------
-- 10. Expediente completo de una persona (modelo nuevo)
--     Muestra cómo se arma con las tablas separadas.
-- ----------------------------------------------------------------------------
select p.nombre, p.apellido_paterno, p.apellido_materno, p.curp, p.correo,
       ge.nombre as genero,
       d.calle, d.numero_exterior, co.nombre as colonia, mu.nombre as municipio,
       es.nombre as estado, co.codigo_postal,
       string_agg(tt.nombre || ': ' || t.numero, ' · ' order by t.es_principal desc) as telefonos
from public.personas p
left join public.generos ge on ge.id_genero = p.id_genero
left join public.direcciones d on d.id_direccion = p.id_direccion
left join public.colonias co on co.id_colonia = d.id_colonia
left join public.municipios mu on mu.id_municipio = co.id_municipio
left join public.estados es on es.id_estado = mu.id_estado
left join public.telefonos t on t.id_persona = p.id_persona
left join public.tipos_telefono tt on tt.id_tipo_telefono = t.id_tipo_telefono
where p.correo = 'ana.ramirez@demo.local'
group by p.id_persona, ge.nombre, d.calle, d.numero_exterior, co.nombre, mu.nombre, es.nombre, co.codigo_postal;

-- ----------------------------------------------------------------------------
-- 11. Bandeja de aspirantes (control escolar)
--     Ordena primero lo que necesita atención: próximo contacto vencido.
--     vista_aspirantes junta al aspirante con sus datos de persona y tutor.
-- ----------------------------------------------------------------------------
select folio, estado, apellidos || ', ' || nombre as aspirante,
       telefono, correo, ciclo_interes, grado_interes,
       tutor_nombre, tutor_telefono,
       fecha_ultimo_contacto, fecha_proximo_contacto, creado_en
from public.vista_aspirantes
where estado <> 'descartado'
order by coalesce(fecha_proximo_contacto, creado_en::date), creado_en desc;

-- ----------------------------------------------------------------------------
-- 12. Seguimiento de un aspirante
-- ----------------------------------------------------------------------------
select s.fecha, c.nombre as canal, s.notas, s.estado_anterior, s.estado_nuevo,
       s.fecha_proximo_contacto, concat_ws(' ', p.nombre, p.apellido_paterno) as registrado_por
from public.seguimientos_aspirante s
join public.canales_contacto c on c.id_canal_contacto = s.id_canal_contacto
left join public.perfiles pf on pf.id_perfil = s.id_registrado_por
left join public.personas p on p.id_persona = pf.id_persona
where s.id_aspirante = (
  select id_aspirante from public.aspirantes where folio = 'ASP-2026-00001'
)
order by s.fecha desc;

-- ----------------------------------------------------------------------------
-- 13. Documentos pendientes o rechazados
-- ----------------------------------------------------------------------------
select d.id_documento, d.tipo, d.estado, d.observaciones, d.creado_en,
       coalesce(al.matricula, asp.folio) as expediente,
       concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno) as persona
from public.documentos d
join public.personas p on p.id_persona = d.id_persona
left join public.alumnos al on al.id_alumno = d.id_persona
left join public.aspirantes asp on asp.id_persona = d.id_persona
where d.estado in ('pendiente', 'rechazado')
order by d.creado_en;

-- ----------------------------------------------------------------------------
-- 14. Alumnos con su tutor principal
-- ----------------------------------------------------------------------------
select al.matricula,
       concat_ws(' ', p.apellido_paterno, p.apellido_materno) || ', ' || p.nombre as alumno,
       concat_ws(' ', tp.apellido_paterno, tp.apellido_materno) || ', ' || tp.nombre as tutor_principal,
       par.nombre as parentesco,
       tt.numero as telefono_tutor
from public.alumnos al
join public.personas p on p.id_persona = al.id_alumno
join public.alumno_tutor at on at.id_alumno = al.id_alumno and at.contacto_principal
join public.personas tp on tp.id_persona = at.id_tutor
left join public.parentescos par on par.id_parentesco = at.id_parentesco
left join public.telefonos tt on tt.id_persona = at.id_tutor and tt.es_principal
order by p.apellido_paterno, p.apellido_materno, p.nombre;

-- ----------------------------------------------------------------------------
-- 15. Movimientos recientes de alumnos
-- ----------------------------------------------------------------------------
select m.fecha, m.tipo, al.matricula,
       concat_ws(' ', p.apellido_paterno, p.apellido_materno) || ', ' || p.nombre as alumno,
       m.motivo,
       m.id_grupo_anterior, m.id_grupo_nuevo
from public.movimientos_alumno m
join public.alumnos al on al.id_alumno = m.id_alumno
join public.personas p on p.id_persona = al.id_alumno
order by m.fecha desc, m.creado_en desc
limit 50;
