# Modelo de datos — Consulta del alumno

Propuesta de modelo entidad-relación para la base de datos en Supabase.
En esta etapa el portal es **solo de consulta**: muestra la ficha del alumno,
sus materias, horarios, docentes, calificaciones y asistencias.

- Esquema SQL: `supabase/migrations/0001_tipos_y_tablas.sql` y `0002_rls.sql`
- Catálogo real de la escuela: `supabase/seed.sql`
- Datos de ejemplo para probar: `supabase/seed_demo.sql`
- Consultas listas para el portal: `supabase/consultas.sql`
- Opcional (formulario del sitio): `0003_formulario_aspirantes.sql`
- Instrucciones: `supabase/README.md`
- Diagramas: `docs/diagramas.html`

> **Fuera de alcance por ahora:** pagos, becas, proceso de inscripción, expediente
> documental, noticias y avisos. Si más adelante se retoman, el esquema anterior
> quedó guardado en el historial de Git (commit `2298537`).

---

## 1. Alcance

| Módulo | Para qué sirve |
|---|---|
| Catálogos | Género, tipo de teléfono, parentesco, área de conocimiento y escuela de procedencia |
| Personas | Datos de la persona, domicilio, teléfonos y sus cuentas de acceso |
| Papeles | Alumno, docente y tutor: la misma persona con distinto rol en la escuela |
| Estructura académica | Ciclo, plan, materias, grupos, asignaciones y horarios |
| Pertenencia | Qué alumno está en qué grupo |
| Evaluación | Calificaciones por periodo y asistencias |
| Vistas | Consultas ya armadas para las pantallas del portal |

El portal **no captura trámites**: solo lee. La carga de datos se hace desde el
panel de Supabase o desde el futuro módulo administrativo.

---

## 2. Cómo se conecta con el sitio

```
Portal (portal/)
   │
   ├─ Supabase Auth (correo + contraseña)
   ├─ SELECT sobre las vistas (RLS decide qué filas ve cada quien)
   └─ Storage para la foto del alumno (opcional)

Sitio público
   └─ Formulario "Apartar lugar" → aspirantes (solo si se ejecuta 0003)
```

La clave `anon` puede ir en el navegador: **RLS es la que protege los datos**.
La clave `service_role` nunca va en el frontend.

---

## 3. Decisiones de diseño

### 3.1 Normalización

1. **Una sola tabla `personas`.** El nombre, la CURP, el correo y el domicilio se
   guardan una vez. `alumnos`, `docentes`, `tutores` y `perfiles` no repiten esos
   datos: solo apuntan a la persona con el mismo `id`.
2. **Direcciones en tabla aparte.** Dos hermanos pueden compartir domicilio sin
   escribir la misma dirección dos veces. `personas.direccion_id` apunta a ella.
3. **Teléfonos en tabla aparte.** Una persona puede tener casa, celular y recados.
   `telefonos` guarda cada uno con su `tipo_telefono_id` y marca cuál es el
   principal (índice único parcial: solo uno por persona).
4. **Catálogos con identificador** en lugar de texto libre: `generos`,
   `tipos_telefono`, `parentescos`, `areas` y `escuelas_secundaria`. Así
   «Femenino» no se escribe de cinco formas distintas.
5. **Llaves propias (`uuid`), no naturales.** Un teléfono puede cambiar de dueño y
   una calle se repite en cada ciudad; por eso ni el número ni la dirección son
   llave primaria.
6. **`aspirantes` se queda con texto libre a propósito.** Es un buzón de entrada
   del sitio, no el registro maestro: los datos se copian a `personas` cuando el
   aspirante se convierte en alumno.

### 3.2 Estructura

7. **`auth.users` no se toca.** `perfiles` guarda la cuenta, el rol y el estado,
   con `id = auth.users.id` y `persona_id` como llave hacia `personas`.
8. **Un rol por cuenta**: `admin`, `control_escolar`, `docente`, `alumno`, `tutor`.
9. **Nada se borra**: se usa `activo` o `estado`. Los históricos se conservan.
10. **Enums de Postgres** para roles, turnos, tipos y estados: son pocos y
    estables. Los catálogos se usan donde la escuela podría agregar valores.
11. **La asignación es la pieza central**: une grupo + materia + docente; de ahí
    cuelgan horarios, calificaciones y asistencias.
12. **Pertenencia sin trámite**: `alumno_grupo` solo dice en qué grupo está cada
    alumno, sin estados de inscripción ni documentación.
13. **Calificaciones por periodo**: una fila por alumno + asignación + periodo, no
    un campo por parcial. Agregar periodos no cambia el esquema.
14. **Tutores con tabla puente**, porque un tutor puede tener varios hijos y un
    alumno varios tutores.
15. **Todo con RLS activo**. Sin políticas, nadie ve nada.
16. **Fechas escolares con `date`** y registros con `timestamptz`
    (America/Mexico_City).

---

## 4. Diagramas

El modelo completo no cabe en una sola hoja sin volverse ilegible. El
entidad-relación se divide en tres módulos, en notación de Chen (rectángulo =
entidad, óvalo = atributo, rombo = relación). Las entidades que se repiten entre
módulos aparecen punteadas.

### 4.1 Personas y contacto

![Diagrama entidad-relación de personas y contacto](diagramas/er-personas.png)

- Vectorial: `diagramas/er-personas.svg`
- Fuente editable: `diagramas/er-personas.dot`

### 4.2 Estructura académica

![Diagrama entidad-relación de la estructura académica](diagramas/er-academico.png)

- Vectorial: `diagramas/er-academico.svg`
- Fuente editable: `diagramas/er-academico.dot`

### 4.3 Evaluación y asistencia

![Diagrama entidad-relación de evaluación y asistencia](diagramas/er-evaluacion.png)

- Vectorial: `diagramas/er-evaluacion.svg`
- Fuente editable: `diagramas/er-evaluacion.dot`

### 4.4 Modelo físico (las tablas)

![Diagrama de tablas y llaves](diagramas/tablas.png)

Las mismas entidades ya convertidas en las **24 tablas** reales, con sus columnas,
tipos y llaves: `PK` primaria, `FK` foránea, `UK` valor único, barra = uno y
flecha gruesa = muchos.

- Vectorial: `diagramas/tablas.svg`
- Fuente editable: `diagramas/tablas.dot`

Los cuatro diagramas también se pueden ver juntos en **`docs/diagramas.html`**.

---

## 5. Tablas

### 5.1 Catálogos

| Tabla | Propósito | Campos clave |
|---|---|---|
| `generos` | Femenino, masculino, otro | `nombre` único |
| `tipos_telefono` | Casa, celular, trabajo, recados | `nombre` único |
| `parentescos` | Madre, padre, tutor legal… | `nombre` único |
| `areas` | Área de conocimiento (materias y especialidad docente) | `nombre` único |
| `escuelas_secundaria` | Escuela de procedencia | `nombre` único, `municipio` |

### 5.2 Personas y contacto

| Tabla | Propósito | Campos clave |
|---|---|---|
| `personas` | Datos de la persona | `nombre`, `apellidos`, `curp` única, `fecha_nacimiento`, `genero_id`, `correo`, `direccion_id` |
| `direcciones` | Domicilio | `calle`, `numero_exterior`, `numero_interior`, `colonia`, `municipio`, `estado`, `codigo_postal` |
| `telefonos` | Teléfonos de la persona | `persona_id`, `tipo_telefono_id`, `numero`, `es_principal` |

### 5.3 Cuentas y papeles

| Tabla | Propósito | Campos clave |
|---|---|---|
| `perfiles` | Cuenta de acceso y rol | `id` = `auth.users.id`, `persona_id` única, `rol`, `activo` |
| `alumnos` | Papel de alumno | `persona_id` (PK), `matricula` única, `escuela_secundaria_id`, `estado`, `foto_path` |
| `docentes` | Papel de docente | `persona_id` (PK), `cedula` única, `area_id`, `activo` |
| `tutores` | Papel de tutor | `persona_id` (PK), `ocupacion` |
| `alumno_tutor` | Puente alumno ↔ tutor | `(alumno_id, tutor_id)`, `parentesco_id`, `contacto_principal`, `puede_ver_calificaciones` |

### 5.4 Estructura académica

| Tabla | Propósito | Campos clave |
|---|---|---|
| `ciclos_escolares` | Ciclo `2026-2027` | `nombre` único, fechas, `activo` (solo uno) |
| `planes_estudio` | Plan incorporado a la BUAP | `nombre`, `clave`, `anio`, `vigente` |
| `materias` | Catálogo de asignaturas | `plan_id`, `area_id`, `clave`, `semestre` (1–6), `horas_semana` |
| `grupos` | Grupo por semestre y turno | `ciclo_id`, `semestre`, `nombre`, `turno`, `aula`, `tutor_id` |
| `alumno_grupo` | Alumno en un grupo | `alumno_id`, `grupo_id`, `ciclo_id`, `activo` |
| `asignaciones` | Materia + grupo + docente | `grupo_id`, `materia_id`, `docente_id` |
| `horarios` | Días y horas | `asignacion_id`, `dia` (1–5), `hora_inicio`, `hora_fin`, `aula` |

### 5.5 Evaluación

| Tabla | Propósito | Campos clave |
|---|---|---|
| `periodos_evaluacion` | Parciales, ordinarios, extraordinarios | `ciclo_id`, `nombre`, `tipo`, `orden` |
| `calificaciones` | Una fila por alumno, asignación y periodo | `alumno_id`, `asignacion_id`, `periodo_id`, `valor` (0–10) |
| `asistencias` | Pase de lista | `alumno_id`, `asignacion_id`, `fecha`, `estado` |

### 5.6 Sitio público

| Tabla | Propósito | Campos clave |
|---|---|---|
| `aspirantes` | Buzón del formulario "Apartar lugar" | `correo`, `telefono`, `mensaje`, `acepta_privacidad`, `estado`, `asignado_a` |

---

## 6. Vistas para el portal

Están listas para conectarse a las pantallas: el frontend solo hace
`select * from vista_…` y RLS filtra automáticamente.

| Vista | Devuelve | Pantalla del portal |
|---|---|---|
| `vista_alumno_detalle` | Ficha, domicilio, teléfono, grupo actual, ciclo y tutor principal | "Mis datos" |
| `vista_horario_alumno` | Día, hora, materia, docente y aula | "Horario" |
| `vista_boleta` | Materia, docente, periodo y calificación | "Calificaciones" |
| `vista_asistencia_resumen` | Presentes, faltas, retardos y justificadas por materia | "Asistencias" |

Ejemplo desde el portal:

```js
const { data } = await supabase
  .from('vista_boleta')
  .select('*')
  .order('periodo');
```

Un alumno recibe solo sus filas; un tutor, las de sus hijos; el docente, las de sus
grupos; control escolar, todas.

---

## 7. Reglas de negocio

1. Solo puede haber **un ciclo escolar activo** a la vez.
2. Un alumno pertenece a **un grupo por ciclo** (índice único parcial en `alumno_grupo`).
3. El grupo y el ciclo del alumno deben coincidir: lo garantiza una llave foránea compuesta.
4. Una asignación no puede repetir materia dentro del mismo grupo.
5. Las calificaciones y asistencias se registran **contra la asignación**, no contra el grupo:
   así queda claro qué docente las capturó.
6. La calificación va de **0 a 10** con dos decimales.
7. Un tutor solo ve a los alumnos con `puede_ver_calificaciones = true`.
8. La matrícula y la CURP son únicas cuando existen (la CURP puede faltar al inicio).
9. Cada persona tiene **un solo teléfono principal** (índice único parcial).
10. Un alumno dado de baja conserva su historial: se cambia `estado`, no se borra.
11. Una misma persona puede ser alumno y tutor a la vez; son dos filas distintas que
    apuntan a la misma `persona`.

---

## 8. Seguridad (RLS)

| Rol | Puede |
|---|---|
| `admin` / `control_escolar` | Ver y administrar todo |
| `docente` | Ver a los alumnos de sus grupos; capturar calificaciones y asistencias de sus asignaciones |
| `alumno` | Ver su ficha, horario, boleta y asistencias |
| `tutor` | Ver lo mismo que su hijo, si está autorizado |
| `anon` | Nada (salvo insertar en `aspirantes` si se ejecuta 0003) |

Funciones auxiliares:

- `rol_actual()` → rol del usuario autenticado
- `es_administrativo()` → `admin` o `control_escolar`
- `persona_actual()` → persona ligada a la cuenta
- `alumno_actual()` → persona de la cuenta, solo si además es alumno
- `puede_ver_alumno(uuid)` → administración, el propio alumno, su tutor autorizado
  o un docente que le da clase
- `puede_ver_persona(uuid)` → administración, uno mismo, un docente (su nombre es
  parte del directorio) o un alumno/tutor que ya se puede ver
- `docente_imparte(uuid)` → si el docente tiene esa asignación

Además, un trigger impide que un usuario cambie su propio rol, su estado o la
persona a la que está ligada.

> Nota: los datos de contacto del docente son visibles para las cuentas activas,
> porque el alumno necesita ubicar a quien le da clase. El domicilio y los
> teléfonos de los alumnos solo los ve quien tiene permiso sobre ese alumno.

---

## 9. Puesta en marcha

1. Crear el proyecto en Supabase (`us-east-1` o `us-west-1`).
2. Ejecutar `instalacion-completa.sql` (recrea el esquema y deja todo listo) o,
   por separado, `0001`, `0002`, `0003` y `seed.sql`.
3. Opcional: `seed_demo.sql` para ver las vistas con datos de ejemplo.
4. Crear el primer usuario en **Authentication → Users** y ligarlo:

```sql
with nueva as (
  insert into public.personas (nombre, apellidos, correo)
  values ('Nombre', 'Apellidos', 'correo@escuela.mx')
  returning id
)
insert into public.perfiles (id, persona_id, rol)
select 'UUID-DEL-USUARIO', id, 'admin' from nueva;
```

5. Copiar `Project URL` y la clave publicable al frontend.
6. Consultar las vistas desde el portal (`consultas.sql` tiene las consultas listas).

> Si vienes de la versión anterior del modelo, hay que recrear el esquema: las
> tablas cambiaron de estructura. Las cuentas de Authentication no se borran, pero
> quedan sin perfil y hay que volver a ligarlas con el bloque del punto 4.

## 10. Si más adelante se retoman pagos o inscripción

Se agregan como migraciones nuevas (`0004_pagos.sql`, `0005_inscripcion.sql`) sin tocar
las tablas actuales. El esquema completo anterior está en el commit `2298537` y sirve
como base para recuperarlo.
