-- ============================================================================
--  Consultas listas para el portal
--
--  Cada consulta trae marcado el parámetro que hay que cambiar.
--  Desde el frontend se hacen sobre las vistas; RLS filtra solo.
--  El id del alumno es el mismo id de su persona.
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
select dia, hora_inicio, hora_fin, materia, docente, aula
from public.vista_horario_alumno
where alumno_id = (select persona_id from public.alumnos where matricula = '26-0001')
order by dia, hora_inicio;

-- ----------------------------------------------------------------------------
-- 3. Boleta completa
-- ----------------------------------------------------------------------------
select periodo, orden, materia, docente, valor
from public.vista_boleta
where alumno_id = (select persona_id from public.alumnos where matricula = '26-0001')
order by orden, materia;

-- ----------------------------------------------------------------------------
-- 4. Promedio por periodo
-- ----------------------------------------------------------------------------
select periodo, orden, round(avg(valor), 2) as promedio, count(*) as materias
from public.vista_boleta
where alumno_id = (select persona_id from public.alumnos where matricula = '26-0001')
group by periodo, orden
order by orden;

-- ----------------------------------------------------------------------------
-- 5. Resumen de asistencia por materia
-- ----------------------------------------------------------------------------
select materia, presentes, faltas, retardos, justificadas, total_clases
from public.vista_asistencia_resumen
where alumno_id = (select persona_id from public.alumnos where matricula = '26-0001')
order by materia;

-- ----------------------------------------------------------------------------
-- 6. Alumnos del grupo activo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo, g.turno,
       al.matricula,
       concat_ws(' ', p.apellido_paterno, p.apellido_materno) || ', ' || p.nombre as alumno
from public.grupos g
join public.ciclos_escolares c on c.id = g.ciclo_id and c.activo
join public.alumno_grupo ag on ag.grupo_id = g.id and ag.activo
join public.alumnos al on al.persona_id = ag.alumno_id
join public.personas p on p.id = al.persona_id
order by g.semestre, g.nombre, p.apellido_paterno, p.apellido_materno, p.nombre;

-- ----------------------------------------------------------------------------
-- 7. Materias y docentes de un grupo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo,
       m.nombre as materia,
       concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno) as docente
from public.asignaciones a
join public.grupos g on g.id = a.grupo_id
join public.ciclos_escolares c on c.id = g.ciclo_id and c.activo
join public.materias m on m.id = a.materia_id
left join public.docentes d on d.persona_id = a.docente_id
left join public.personas p on p.id = d.persona_id
order by g.semestre, g.nombre, m.nombre;

-- ----------------------------------------------------------------------------
-- 8. Horario completo del grupo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo, h.dia,
       h.hora_inicio, h.hora_fin,
       m.nombre as materia,
       concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno) as docente,
       coalesce(au.nombre, ag.nombre) as aula
from public.horarios h
left join public.aulas au on au.id = h.aula_id
join public.asignaciones a on a.id = h.asignacion_id
join public.grupos g on g.id = a.grupo_id
left join public.aulas ag on ag.id = g.aula_id
join public.materias m on m.id = a.materia_id
left join public.docentes d on d.persona_id = a.docente_id
left join public.personas p on p.id = d.persona_id
order by g.semestre, g.nombre, h.dia, h.hora_inicio;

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
left join public.generos ge on ge.id = p.genero_id
left join public.direcciones d on d.id = p.direccion_id
left join public.colonias co on co.id = d.colonia_id
left join public.municipios mu on mu.id = co.municipio_id
left join public.estados es on es.id = mu.estado_id
left join public.telefonos t on t.persona_id = p.id
left join public.tipos_telefono tt on tt.id = t.tipo_telefono_id
where p.correo = 'ana.ramirez@demo.local'
group by p.id, ge.nombre, d.calle, d.numero_exterior, co.nombre, mu.nombre, es.nombre, co.codigo_postal;

-- ----------------------------------------------------------------------------
-- 11. Bandeja de aspirantes (control escolar)
--     Ordena primero lo que necesita atención: próximo contacto vencido.
--     vista_aspirantes junta al aspirante con sus datos de persona y tutor.
-- ----------------------------------------------------------------------------
select folio, estado, apellidos || ', ' || nombre as aspirante,
       telefono, correo, ciclo_interes, grado_interes,
       tutor_nombre, tutor_telefono,
       ultimo_contacto_en, proximo_contacto_en, creado_en
from public.vista_aspirantes
where estado <> 'descartado'
order by coalesce(proximo_contacto_en, creado_en::date), creado_en desc;

-- ----------------------------------------------------------------------------
-- 12. Seguimiento de un aspirante
-- ----------------------------------------------------------------------------
select s.fecha, c.nombre as canal, s.nota, s.estado_anterior, s.estado_nuevo,
       s.proximo_contacto, concat_ws(' ', p.nombre, p.apellido_paterno) as registrado_por
from public.seguimiento_aspirante s
join public.canales_contacto c on c.id = s.canal_id
left join public.perfiles pf on pf.id = s.registrado_por
left join public.personas p on p.id = pf.persona_id
where s.aspirante_id = (
  select id from public.aspirantes where folio = 'ASP-2026-00001'
)
order by s.fecha desc;

-- ----------------------------------------------------------------------------
-- 13. Documentos pendientes o rechazados
-- ----------------------------------------------------------------------------
select d.id, d.tipo, d.estado, d.observaciones, d.creado_en,
       coalesce(al.matricula, asp.folio) as expediente,
       concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno) as persona
from public.documentos d
join public.personas p on p.id = d.persona_id
left join public.alumnos al on al.persona_id = d.persona_id
left join public.aspirantes asp on asp.persona_id = d.persona_id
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
join public.personas p on p.id = al.persona_id
join public.alumno_tutor at on at.alumno_id = al.persona_id and at.contacto_principal
join public.personas tp on tp.id = at.tutor_id
left join public.parentescos par on par.id = at.parentesco_id
left join public.telefonos tt on tt.persona_id = at.tutor_id and tt.es_principal
order by p.apellido_paterno, p.apellido_materno, p.nombre;

-- ----------------------------------------------------------------------------
-- 15. Movimientos recientes de alumnos
-- ----------------------------------------------------------------------------
select m.fecha, m.tipo, al.matricula,
       concat_ws(' ', p.apellido_paterno, p.apellido_materno) || ', ' || p.nombre as alumno,
       m.motivo,
       m.grupo_anterior_id, m.grupo_nuevo_id
from public.movimientos_alumno m
join public.alumnos al on al.persona_id = m.alumno_id
join public.personas p on p.id = al.persona_id
order by m.fecha desc, m.creado_en desc
limit 50;
