-- ============================================================================
--  04 · DATOS DE EJEMPLO (OPCIONAL)
--
--  Sirve para ver las vistas con información antes de cargar datos reales.
--  No crea cuentas de acceso: son personas sin usuario.
--  Para producción, bórralo o no lo ejecutes.
--
--  Requiere haber ejecutado 01_tablas.sql, 02_seguridad_y_funciones.sql y 03_catalogos.sql.
--  Para borrarlos: borrar_datos_ejemplo.sql
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Docentes de ejemplo: persona + datos propios del docente
-- ----------------------------------------------------------------------------
insert into public.personas (nombre, apellido_paterno, correo, id_genero)
select v.nombre, v.apellidos, v.correo, g.id_genero
from (values
  ('María',  'Sánchez',  'maria.sanchez@demo.local',  'Femenino'),
  ('Jorge',  'Ramírez',  'jorge.ramirez@demo.local',  'Masculino'),
  ('Lucía',  'Torres',   'lucia.torres@demo.local',   'Femenino'),
  ('Andrés', 'Flores',   'andres.flores@demo.local',  'Masculino')
) as v(nombre, apellidos, correo, genero)
join public.generos g on g.nombre = v.genero
where not exists (select 1 from public.personas p where p.correo = v.correo);

insert into public.docentes (id_docente, id_area)
select p.id_persona, a.id_area
from (values
  ('maria.sanchez@demo.local',  'Lengua y Literatura'),
  ('jorge.ramirez@demo.local',  'Matemáticas'),
  ('lucia.torres@demo.local',   'Tecnología'),
  ('andres.flores@demo.local',  'Ciencias Sociales')
) as v(correo, area)
join public.personas p on p.correo = v.correo
join public.areas a on a.nombre = v.area
where not exists (select 1 from public.docentes d where d.id_docente = p.id_persona);

-- ----------------------------------------------------------------------------
-- 2. Grupo 1° A, con docente tutor del grupo
-- ----------------------------------------------------------------------------
insert into public.grupos (id_ciclo_escolar, semestre, nombre, turno, id_aula, capacidad, id_docente_asesor)
select c.id_ciclo_escolar, 1, 'A', 'matutino', public.obtener_catalogo('aulas', 'Aula 3'), 40,
       (select d.id_docente
          from public.docentes d
          join public.personas p on p.id_persona = d.id_docente
         where p.correo = 'maria.sanchez@demo.local')
from public.ciclos_escolares c
where c.nombre = '2026-2027'
on conflict (id_ciclo_escolar, semestre, nombre, turno) do nothing;

-- ----------------------------------------------------------------------------
-- 3. Materias asignadas a docentes
-- ----------------------------------------------------------------------------
insert into public.asignaciones (id_grupo, id_materia, id_docente)
select g.id_grupo, m.id_materia, p.id_persona
from public.grupos g
join public.ciclos_escolares c on c.id_ciclo_escolar = g.id_ciclo_escolar and c.nombre = '2026-2027'
cross join (values
  ('Leer y Escribir para Pensarnos', 'maria.sanchez@demo.local'),
  ('Pensamiento Aritmético',         'jorge.ramirez@demo.local'),
  ('Ciudadanía Digital',             'lucia.torres@demo.local'),
  ('Literatura I',                   'maria.sanchez@demo.local'),
  ('Estado, Ciudadanía y Relaciones de Poder', 'andres.flores@demo.local')
) as v(materia, correo)
join public.materias m on m.nombre = v.materia and m.semestre = 1
join public.personas p on p.correo = v.correo
where g.semestre = 1 and g.nombre = 'A'
on conflict (id_grupo, id_materia) do nothing;

-- ----------------------------------------------------------------------------
-- 4. Horario del grupo
-- ----------------------------------------------------------------------------
insert into public.horarios (id_asignacion, dia_semana, hora_inicio, hora_fin, id_aula)
select a.id_asignacion, v.dia_semana, v.hora_inicio::time, v.hora_fin::time, public.obtener_catalogo('aulas', 'Aula 3')
from public.asignaciones a
join public.materias m on m.id_materia = a.id_materia
join (values
  ('Leer y Escribir para Pensarnos', 1, '07:00', '08:40'),
  ('Pensamiento Aritmético',         1, '08:40', '10:20'),
  ('Ciudadanía Digital',             1, '10:40', '12:20'),
  ('Literatura I',                   2, '07:00', '08:40'),
  ('Estado, Ciudadanía y Relaciones de Poder', 2, '08:40', '10:20'),
  ('Pensamiento Aritmético',         2, '10:40', '12:20'),
  ('Leer y Escribir para Pensarnos', 3, '07:00', '08:40'),
  ('Ciudadanía Digital',             3, '08:40', '10:20'),
  ('Literatura I',                   3, '10:40', '12:20'),
  ('Estado, Ciudadanía y Relaciones de Poder', 4, '07:00', '08:40'),
  ('Pensamiento Aritmético',         4, '08:40', '10:20'),
  ('Leer y Escribir para Pensarnos', 5, '07:00', '08:40')
) as v(materia, dia_semana, hora_inicio, hora_fin) on v.materia = m.nombre
where m.semestre = 1
  and not exists (
    select 1 from public.horarios h
     where h.id_asignacion = a.id_asignacion
       and h.dia_semana = v.dia_semana
       and h.hora_inicio = v.hora_inicio::time
  );

-- ----------------------------------------------------------------------------
-- 5. Domicilios de ejemplo
-- ----------------------------------------------------------------------------
select public.crear_direccion(v.calle, v.numero, null, v.colonia, v.municipio, v.estado, v.cp)
from (values
  ('Av. Juárez',          '45',  'Centro',   'Puebla', 'Puebla', '72000'),
  ('Calle 5 de Mayo',     '210', 'La Paz',   'Puebla', 'Puebla', '72160'),
  ('Privada Los Álamos',  '8',   'Jardines', 'Puebla', 'Puebla', '72530')
) as v(calle, numero, colonia, municipio, estado, cp)
where not exists (
  select 1 from public.direcciones d
   where d.calle = v.calle and d.numero_exterior = v.numero
);

-- ----------------------------------------------------------------------------
-- 6. Alumnos de ejemplo: persona + domicilio + teléfono + matrícula
-- ----------------------------------------------------------------------------
insert into public.personas (nombre, apellido_paterno, correo, fecha_nacimiento, id_genero, id_direccion)
select v.nombre, v.apellidos, v.correo, v.nacimiento::date, g.id_genero, d.id_direccion
from (values
  ('Ana',   'Ramírez', 'ana.ramirez@demo.local',   '2010-03-14', 'Femenino',  'Av. Juárez',         '45'),
  ('Beto',  'Cruz',    'beto.cruz@demo.local',     '2010-07-02', 'Masculino', 'Calle 5 de Mayo',    '210'),
  ('Carla', 'Méndez',  'carla.mendez@demo.local',  '2010-11-23', 'Femenino',  'Privada Los Álamos', '8')
) as v(nombre, apellidos, correo, nacimiento, genero, calle, numero)
join public.generos g on g.nombre = v.genero
join public.direcciones d on d.calle = v.calle and d.numero_exterior = v.numero
where not exists (select 1 from public.personas p where p.correo = v.correo);

insert into public.telefonos (id_persona, id_tipo_telefono, numero, es_principal)
select p.id_persona, tt.id_tipo_telefono, v.numero, true
from (values
  ('ana.ramirez@demo.local',  '2221234567'),
  ('beto.cruz@demo.local',    '2229876543'),
  ('carla.mendez@demo.local', '2225550199')
) as v(correo, numero)
join public.personas p on p.correo = v.correo
join public.tipos_telefono tt on tt.nombre = 'Celular'
where not exists (select 1 from public.telefonos t where t.id_persona = p.id_persona);

insert into public.alumnos (id_alumno, matricula, fecha_ingreso, estado)
select p.id_persona, v.matricula, date '2026-08-17', 'activo'
from (values
  ('ana.ramirez@demo.local',  '26-0001'),
  ('beto.cruz@demo.local',    '26-0002'),
  ('carla.mendez@demo.local', '26-0003')
) as v(correo, matricula)
join public.personas p on p.correo = v.correo
on conflict (matricula) do nothing;

insert into public.alumno_grupo (id_alumno, id_grupo)
select al.id_alumno, g.id_grupo
from public.alumnos al
join public.grupos g on g.semestre = 1 and g.nombre = 'A'
join public.ciclos_escolares c on c.id_ciclo_escolar = g.id_ciclo_escolar and c.nombre = '2026-2027'
where al.matricula in ('26-0001','26-0002','26-0003')
  and not exists (
    select 1 from public.alumno_grupo ag
      join public.grupos g2 on g2.id_grupo = ag.id_grupo
     where ag.id_alumno = al.id_alumno and g2.id_ciclo_escolar = g.id_ciclo_escolar and ag.activo
  );

-- ----------------------------------------------------------------------------
-- 7. Tutores de ejemplo y su vínculo con el alumno
-- ----------------------------------------------------------------------------
insert into public.personas (nombre, apellido_paterno, correo, id_genero)
select v.nombre, v.apellidos, v.correo, g.id_genero
from (values
  ('Laura',  'Ramírez', 'laura.ramirez@demo.local', 'Femenino'),
  ('Miguel', 'Cruz',    'miguel.cruz@demo.local',   'Masculino')
) as v(nombre, apellidos, correo, genero)
join public.generos g on g.nombre = v.genero
where not exists (select 1 from public.personas p where p.correo = v.correo);

insert into public.telefonos (id_persona, id_tipo_telefono, numero, es_principal)
select p.id_persona, tt.id_tipo_telefono, v.numero, true
from (values
  ('laura.ramirez@demo.local', '2223456789'),
  ('miguel.cruz@demo.local',   '2227654321')
) as v(correo, numero)
join public.personas p on p.correo = v.correo
join public.tipos_telefono tt on tt.nombre = 'Celular'
where not exists (select 1 from public.telefonos t where t.id_persona = p.id_persona);

insert into public.tutores (id_tutor, id_ocupacion)
select p.id_persona, public.obtener_catalogo('ocupaciones', v.ocupacion)
from (values
  ('laura.ramirez@demo.local', 'Comerciante'),
  ('miguel.cruz@demo.local',   'Chofer')
) as v(correo, ocupacion)
join public.personas p on p.correo = v.correo
where not exists (select 1 from public.tutores t where t.id_tutor = p.id_persona);

insert into public.alumno_tutor (id_alumno, id_tutor, id_parentesco, contacto_principal)
select al.id_alumno, t.id_tutor, pa.id_parentesco, true
from (values
  ('26-0001', 'laura.ramirez@demo.local', 'Madre'),
  ('26-0002', 'miguel.cruz@demo.local',   'Padre')
) as v(matricula, correo_tutor, parentesco)
join public.alumnos al on al.matricula = v.matricula
join public.personas p on p.correo = v.correo_tutor
join public.tutores t on t.id_tutor = p.id_persona
join public.parentescos pa on pa.nombre = v.parentesco
on conflict (id_alumno, id_tutor) do nothing;

-- ----------------------------------------------------------------------------
-- 8. Calificaciones del 1er parcial
-- ----------------------------------------------------------------------------
insert into public.calificaciones (id_alumno, id_asignacion, id_periodo_evaluacion, calificacion)
select al.id_alumno, a.id_asignacion, pe.id_periodo_evaluacion, v.calificacion
from public.alumnos al
join public.alumno_grupo ag on ag.id_alumno = al.id_alumno and ag.activo
join public.asignaciones a on a.id_grupo = ag.id_grupo
join public.materias m on m.id_materia = a.id_materia
join public.grupos g on g.id_grupo = ag.id_grupo
join public.ciclos_escolares c on c.id_ciclo_escolar = g.id_ciclo_escolar and c.nombre = '2026-2027'
join public.periodos_evaluacion pe on pe.id_ciclo_escolar = c.id_ciclo_escolar and pe.nombre = '1er parcial'
join (values
  ('26-0001','Leer y Escribir para Pensarnos', 9.5),
  ('26-0001','Pensamiento Aritmético',         8.0),
  ('26-0001','Ciudadanía Digital',             9.0),
  ('26-0001','Literatura I',                   10.0),
  ('26-0002','Leer y Escribir para Pensarnos', 7.5),
  ('26-0002','Pensamiento Aritmético',         6.0),
  ('26-0002','Ciudadanía Digital',             8.0),
  ('26-0002','Literatura I',                   7.0),
  ('26-0003','Leer y Escribir para Pensarnos', 8.5),
  ('26-0003','Pensamiento Aritmético',         9.0),
  ('26-0003','Ciudadanía Digital',             7.5),
  ('26-0003','Literatura I',                   8.0)
) as v(matricula, materia, calificacion) on v.matricula = al.matricula and v.materia = m.nombre
where not exists (
  select 1 from public.calificaciones cal
   where cal.id_alumno = al.id_alumno
     and cal.id_asignacion = a.id_asignacion
     and cal.id_periodo_evaluacion = pe.id_periodo_evaluacion
);

-- ----------------------------------------------------------------------------
-- 9. Asistencias de la primera semana de septiembre
-- ----------------------------------------------------------------------------
insert into public.asistencias (id_alumno, id_asignacion, fecha, estado)
select al.id_alumno, a.id_asignacion, d::date,
       case when extract(day from d)::int % 4 = 0
            then 'falta'::public.estado_asistencia
            else 'presente'::public.estado_asistencia
       end
from public.alumnos al
join public.alumno_grupo ag on ag.id_alumno = al.id_alumno and ag.activo
join public.asignaciones a on a.id_grupo = ag.id_grupo
cross join generate_series(date '2026-09-01', date '2026-09-05', interval '1 day') as d
where al.matricula in ('26-0001','26-0002','26-0003')
on conflict (id_alumno, id_asignacion, fecha) do nothing;
