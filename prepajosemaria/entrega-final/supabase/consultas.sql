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
       p.apellidos || ', ' || p.nombre as alumno
from public.grupos g
join public.ciclos_escolares c on c.id = g.ciclo_id and c.activo
join public.alumno_grupo ag on ag.grupo_id = g.id and ag.activo
join public.alumnos al on al.persona_id = ag.alumno_id
join public.personas p on p.id = al.persona_id
order by g.semestre, g.nombre, p.apellidos, p.nombre;

-- ----------------------------------------------------------------------------
-- 7. Materias y docentes de un grupo
-- ----------------------------------------------------------------------------
select g.semestre, g.nombre as grupo,
       m.nombre as materia,
       p.nombre || ' ' || p.apellidos as docente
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
       p.nombre || ' ' || p.apellidos as docente,
       h.aula
from public.horarios h
join public.asignaciones a on a.id = h.asignacion_id
join public.grupos g on g.id = a.grupo_id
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
select p.nombre, p.apellidos, p.curp, p.correo,
       ge.nombre as genero,
       d.calle, d.numero_exterior, d.colonia, d.municipio, d.estado, d.codigo_postal,
       string_agg(tt.nombre || ': ' || t.numero, ' · ' order by t.es_principal desc) as telefonos
from public.personas p
left join public.generos ge on ge.id = p.genero_id
left join public.direcciones d on d.id = p.direccion_id
left join public.telefonos t on t.persona_id = p.id
left join public.tipos_telefono tt on tt.id = t.tipo_telefono_id
where p.correo = 'ana.ramirez@demo.local'
group by p.id, p.nombre, p.apellidos, p.curp, p.correo, ge.nombre,
         d.calle, d.numero_exterior, d.colonia, d.municipio, d.estado, d.codigo_postal;
