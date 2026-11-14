-- ============================================================================
--  03 · CATÁLOGOS Y DATOS BASE DE LA PREPARATORIA
--
--  Ejecutar DESPUÉS de 01_tablas.sql y 02_seguridad_y_funciones.sql. Se puede volver a ejecutar sin
--  duplicar nada.
--
--  Contenido:
--    · Catálogos: géneros, tipos de teléfono, parentescos, áreas, canales de
--      contacto y ocupaciones
--    · Plan de estudios incorporado a la BUAP
--    · Las 52 materias de los semestres 1, 3, 4, 5 y 6
--    · Ciclo escolar 2026-2027
--    · Periodos de evaluación
--
--  OJO: el 2.º semestre no venía en la información original; se agrega cuando
--  la escuela lo proporcione. Las claves de 3.º a 6.º tampoco se publicaron,
--  por eso quedan vacías (no se inventan).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Catálogos
--    Son los valores que antes se escribían como texto en cada fila.
--    Se pueden ampliar sin tocar el esquema.
-- ----------------------------------------------------------------------------
insert into public.generos (nombre) values
  ('Femenino'), ('Masculino'), ('Otro')
on conflict (nombre) do nothing;

insert into public.tipos_telefono (nombre) values
  ('Casa'), ('Celular'), ('Trabajo'), ('Recados')
on conflict (nombre) do nothing;

insert into public.parentescos (nombre) values
  ('Madre'), ('Padre'), ('Tutor legal'), ('Abuelo/a'), ('Hermano/a'), ('Otro')
on conflict (nombre) do nothing;

insert into public.areas (nombre) values
  ('Ciencias Naturales'),
  ('Ciencias Sociales'),
  ('Matemáticas'),
  ('Lengua y Literatura'),
  ('Lenguas Extranjeras'),
  ('Humanidades'),
  ('Arte y Cultura'),
  ('Educación Física'),
  ('Tecnología'),
  ('Salud'),
  ('Emprendimiento'),
  ('Tutoría')
on conflict (nombre) do nothing;

-- La escuela de procedencia se va llenando conforme llegan los alumnos.
-- No se inventan nombres de secundarias.

insert into public.canales_contacto (nombre) values
  ('Llamada'), ('WhatsApp'), ('Correo'), ('Visita')
on conflict do nothing;

insert into public.ocupaciones (nombre) values
  ('Empleado/a'), ('Comerciante'), ('Hogar'), ('Profesionista'), ('Otro')
on conflict do nothing;

-- Estados, municipios, colonias, aulas y escuelas de procedencia se llenan
-- solos conforme se capturan domicilios y grupos (funciones obtener_*).

-- ----------------------------------------------------------------------------
-- 2. Plan de estudios
-- ----------------------------------------------------------------------------
insert into public.planes_estudio (nombre, clave, vigente)
values ('Plan de estudios incorporado a la BUAP', 'BUAP-INC', true)
on conflict (clave) do nothing;

-- ----------------------------------------------------------------------------
-- 3. Materias
-- ----------------------------------------------------------------------------
insert into public.materias (id_plan_estudio, semestre, nombre, clave)
select p.id_plan_estudio, v.semestre, v.nombre, v.clave
from public.planes_estudio p
cross join (values
  -- 1.er semestre (claves oficiales)
  (1, 'Leer y Escribir para Pensarnos', 'BCU 1001'),
  (1, 'Pensamiento Aritmético', 'BCU 1002'),
  (1, 'Ciudadanía Digital', 'BCU 1003'),
  (1, 'Invitación a la Ciencia. Naturaleza de la Materia con Lab.', 'BCU 1004'),
  (1, 'Estado, Ciudadanía y Relaciones de Poder', 'BCU 1005'),
  (1, 'El Ejercicio de Filosofar y la Perspectiva Humanista', 'BCU 1006'),
  (1, 'Literatura I', 'BCU 1007'),
  (1, 'Educación para la Salud I', 'BCU 1008'),
  (1, 'Ejercicio Físico y Deportivo I', 'BCU 1009'),
  (1, 'Teoría y Expresión del Arte', 'BCU 1010'),
  (1, 'Programa Aula Escuela Comunidad I', 'BCU 1011'),
  (1, 'Lengua Extranjera con Laboratorio I', 'BCU 1012'),

  -- 3.er semestre
  (3, 'Geometría Analítica', null),
  (3, 'Biología I: Del Átomo al Hombre', null),
  (3, 'Lenguaje y Procesos de Escritura para la Investigación', null),
  (3, 'Lengua Extranjera III', null),
  (3, 'Manejo de Datos y Comunicaciones', null),
  (3, 'Historia de la Identidad Mexicana', null),
  (3, 'Psicología Educativa: Vocacional', null),
  (3, 'Fundamentos del Arte', null),
  (3, 'Cultura Física III', null),
  (3, 'Emprendimiento III', null),
  (3, 'Tutoría III', null),

  -- 4.º semestre
  (4, 'Funciones', null),
  (4, 'Biología II: Del Hombre a la Biosfera', null),
  (4, 'Lenguaje y Difusión para la Investigación', null),
  (4, 'Lengua Extranjera IV', null),
  (4, 'Entornos del Desarrollo a Través de Tecnologías Digitales', null),
  (4, 'Historia de la Sociedad Mexicana', null),
  (4, 'Psicología Educativa: Profesiográfica', null),
  (4, 'Apreciación del Arte', null),
  (4, 'Cultura Física IV', null),
  (4, 'Emprendimiento IV', null),
  (4, 'Tutoría IV', null),

  -- 5.º semestre
  (5, 'Cálculo', null),
  (5, 'Física I', null),
  (5, 'Narrativa Literaria', null),
  (5, 'Lengua Extranjera V', null),
  (5, 'Innovación de Aplicaciones', null),
  (5, 'Introducción a la Economía', null),
  (5, 'Cultura Física V', null),
  (5, 'Tutoría V', null),
  (5, 'Emprendimiento V', null),

  -- 6.º semestre
  (6, 'Análisis de Eventos', null),
  (6, 'Física II', null),
  (6, 'Expresión Literaria', null),
  (6, 'Lengua Extranjera VI', null),
  (6, 'Desarrollo de Habilidades Digitales a Través de Dispositivos Autónomos', null),
  (6, 'Problemas Socioeconómicos de México', null),
  (6, 'Cultura Física VI', null),
  (6, 'Tutoría VI', null),
  (6, 'Emprendimiento VI', null)
) as v(semestre, nombre, clave)
where p.clave = 'BUAP-INC'
on conflict (id_plan_estudio, semestre, nombre) do nothing;

-- ----------------------------------------------------------------------------
-- 4. Ciclo escolar
--    Ajusta las fechas cuando la escuela las confirme.
-- ----------------------------------------------------------------------------
insert into public.ciclos_escolares (nombre, fecha_inicio, fecha_fin, activo)
values ('2026-2027', '2026-08-17', '2027-07-09', true)
on conflict (nombre) do nothing;

-- ----------------------------------------------------------------------------
-- 5. Periodos de evaluación
-- ----------------------------------------------------------------------------
insert into public.periodos_evaluacion (id_ciclo_escolar, nombre, tipo, orden)
select c.id_ciclo_escolar, v.nombre, v.tipo::public.tipo_evaluacion, v.orden
from public.ciclos_escolares c
cross join (values
  ('1er parcial', 'parcial', 1),
  ('2do parcial', 'parcial', 2),
  ('3er parcial', 'parcial', 3),
  ('Ordinario',   'ordinario', 4)
) as v(nombre, tipo, orden)
where c.nombre = '2026-2027'
on conflict (id_ciclo_escolar, nombre) do nothing;
