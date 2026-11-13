# Base de datos

Base de PostgreSQL en **Supabase**. Todo el código está en `base-de-datos/`
(cómo instalarla: [`instalacion.md`](instalacion.md)).

## 1. Ideas principales

1. **Primero la persona, después el papel.** El nombre, la CURP, el correo, el
   domicilio y los teléfonos se guardan una sola vez en `personas`. Un alumno es
   una fila en `personas` más una en `alumnos` con la misma llave (`persona_id`);
   igual los docentes, los tutores y los aspirantes.
2. **Cada tabla habla de una sola cosa.** Los datos que se repetían como texto
   (colonias, municipios, aulas, ocupaciones…) son catálogos con su propio `id`.
3. **Las relaciones N:M tienen tabla de unión:** `alumno_tutor`, `alumno_grupo`,
   y `asignaciones` (grupo + materia + docente).
4. **Nada se duplica ni se calcula dos veces:** lo que se puede deducir (el ciclo
   de un alumno se sabe por su grupo) no se guarda.
5. **La seguridad vive en la base (RLS):** aunque alguien consiga la llave
   pública, cada cuenta solo ve las filas que le corresponden.
6. **Nada se borra:** se usa `activo` o `estado`, y los cambios del alumno quedan
   en `movimientos_alumno`.

## 2. Normalización aplicada

| Forma normal / regla | Cómo se cumple |
|---|---|
| **1FN** · valores atómicos | Nombre y **apellido paterno / materno** en columnas separadas. El domicilio separado en calle, números y colonia. |
| **1FN** · sin grupos repetidos | Una persona con varios teléfonos → tabla `telefonos` (atributo multivaluado). |
| **2FN** · sin dependencias parciales | En las tablas de unión (`alumno_tutor`, `calificaciones`, `asistencias`…) cada dato depende de la combinación completa; los datos del alumno, de la materia o del docente viven en su propia tabla. |
| **3FN** · sin dependencias transitivas | El código postal depende de la colonia y la colonia del municipio: `estados → municipios → colonias → direcciones`. La escuela de procedencia apunta a su municipio. |
| Catálogos | `generos`, `tipos_telefono`, `parentescos`, `areas`, `ocupaciones`, `aulas`, `canales_contacto`, `estados`, `municipios`, `colonias`, `escuelas_secundaria`. |
| Listas cerradas | Rol, turno, tipo de materia, estados del alumno, de asistencia, del aspirante y del documento… son tipos `enum`: PostgreSQL solo acepta los valores definidos y los guarda una sola vez, como un catálogo. |
| Llaves | Las tablas usan un `id` propio (`uuid`) y una regla `unique` sobre la combinación que no se puede repetir (por ejemplo `unique (alumno_id, asignacion_id, periodo_id)` en calificaciones). |

La calle se guarda como texto en `direcciones`: el nombre de una calle no
determina ningún otro dato («Hidalgo» existe en muchas colonias).

## 3. Diagramas entidad-relación

Divididos por módulo para que se puedan leer. Notación: rectángulo = entidad,
rombo = relación, ● = llave primaria, ○ = atributo, doble borde = entidad débil o
asociativa, punteado = entidad de otro módulo. Se omiten `creado_en` y
`actualizado_en`.

| Módulo | Diagrama |
|---|---|
| Domicilio | [`er_1_dom.png`](diagramas/er_1_dom.png) |
| Personas y contacto | [`er_2_per.png`](diagramas/er_2_per.png) |
| Cuentas y papeles | [`er_3_rol.png`](diagramas/er_3_rol.png) |
| Estructura académica | [`er_4_aca.png`](diagramas/er_4_aca.png) |
| Evaluación y asistencia | [`er_5_eva.png`](diagramas/er_5_eva.png) |
| Aspirantes | [`er_6_asp.png`](diagramas/er_6_asp.png) |
| Movimientos y auditoría | [`er_7_mov.png`](diagramas/er_7_mov.png) |

Cada diagrama también está en `.svg` (vectorial) y `.dot` (fuente de Graphviz).

## 4. Modelo relacional (35 tablas)

**Catálogos**

```
generos(PK id, nombre)
tipos_telefono(PK id, nombre)
parentescos(PK id, nombre)
areas(PK id, nombre)
ocupaciones(PK id, nombre)
aulas(PK id, nombre)
canales_contacto(PK id, nombre)
```

**Domicilio**

```
estados(PK id, nombre)
municipios(PK id, FK estado_id, nombre)
colonias(PK id, FK municipio_id, nombre, codigo_postal)
escuelas_secundaria(PK id, nombre, FK municipio_id)
direcciones(PK id, calle, numero_exterior, numero_interior, FK colonia_id, referencias, creado_en, actualizado_en)
```

**Personas y contacto**

```
personas(PK id, nombre, apellido_paterno, apellido_materno, curp, fecha_nacimiento, FK genero_id, correo, FK direccion_id, creado_en, actualizado_en)
telefonos(PK id, FK persona_id, FK tipo_telefono_id, numero, es_principal, creado_en)
documentos(PK id, FK persona_id, tipo, estado, archivo_path, nombre_original, mime_type, tamano_bytes, observaciones, FK validado_por, validado_en, creado_en, actualizado_en)
```

**Cuentas y papeles**

```
perfiles(PK id, FK persona_id, rol, activo, debe_cambiar_password, ultimo_acceso, creado_en, actualizado_en)
alumnos(PK/FK persona_id, matricula, FK escuela_secundaria_id, foto_path, fecha_ingreso, estado, creado_en, actualizado_en)
docentes(PK/FK persona_id, cedula, FK area_id, activo, creado_en, actualizado_en)
tutores(PK/FK persona_id, FK ocupacion_id, creado_en, actualizado_en)
alumno_tutor(PK/FK alumno_id, PK/FK tutor_id, FK parentesco_id, contacto_principal, puede_ver_calificaciones, creado_en)
```

**Estructura académica**

```
ciclos_escolares(PK id, nombre, fecha_inicio, fecha_fin, activo, creado_en, actualizado_en)
planes_estudio(PK id, nombre, clave, anio, vigente, creado_en, actualizado_en)
materias(PK id, FK plan_id, FK area_id, clave, nombre, semestre, horas_semana, creditos, tipo, activa, creado_en, actualizado_en)
grupos(PK id, FK ciclo_id, semestre, nombre, turno, FK aula_id, capacidad, FK tutor_id, activo, creado_en, actualizado_en)
alumno_grupo(PK id, FK alumno_id, FK grupo_id, fecha_alta, activo, creado_en)
asignaciones(PK id, FK grupo_id, FK materia_id, FK docente_id, creado_en)
horarios(PK id, FK asignacion_id, dia, hora_inicio, hora_fin, FK aula_id)
```

**Evaluación y asistencia**

```
periodos_evaluacion(PK id, FK ciclo_id, nombre, tipo, orden, fecha_inicio, fecha_fin)
calificaciones(PK id, FK alumno_id, FK asignacion_id, FK periodo_id, valor, comentario, FK registrado_por, creado_en, actualizado_en)
asistencias(PK id, FK alumno_id, FK asignacion_id, fecha, estado, observacion, FK registrado_por, creado_en)
```

**Aspirantes**

```
aspirantes(PK id, folio, FK persona_id, FK tutor_id, FK ciclo_id, grado_interes, turno_interes, FK escuela_secundaria_id, origen, estado, FK asignado_a, como_se_entero, mensaje, notas, acepta_privacidad, acepta_privacidad_en, aviso_privacidad_version, ip, user_agent, convertido_en, ultimo_contacto_en, proximo_contacto_en, creado_en, actualizado_en)
seguimiento_aspirante(PK id, FK aspirante_id, FK canal_id, fecha, nota, estado_anterior, estado_nuevo, proximo_contacto, FK registrado_por, creado_en)
```

**Movimientos y auditoría**

```
movimientos_alumno(PK id, FK alumno_id, FK ciclo_id, tipo, fecha, motivo, FK grupo_anterior_id, FK grupo_nuevo_id, FK registrado_por, creado_en)
bitacora(PK id, FK actor_id, actor_correo, accion, tabla, registro_id, datos, ip, creado_en)
intentos_login(PK id, identificador, ip, exito, creado_en)
```


## 5. Funciones que usa el portal

| Función | Quién la usa | Qué hace |
|---|---|---|
| `registrar_aspirante(p)` | Sitio público (`contacto.php`) | Valida el formulario, limita a 5 registros por hora por conexión y crea persona + teléfono + aspirante. |
| `registrar_alumno(p)` | Servidor (alta e importación) | En un solo paso: domicilio, persona, teléfono, alumno, perfil, grupo, tutor y movimiento de alta. Si viene `aspirante_id`, reutiliza su persona. |
| `registrar_docente(p)` | Servidor | Persona, docente y perfil. |
| `correo_acceso_de_matricula(m)` | Servidor (inicio de sesión) | Devuelve el correo de la cuenta de un alumno para entrar con matrícula. |
| `crear_direccion(…)` y `obtener_*` | Funciones de alta | Buscan la colonia, el municipio, el aula… y si no existen los crean. Comparan sin mayúsculas, acentos ni espacios dobles. |
| `directorio_docentes()` | Vistas | Nombre, área y correo de los docentes, sin exponer sus datos personales. |
| `es_administrativo()`, `puede_ver_alumno()`, `puede_ver_persona()`… | Seguridad (RLS) | Deciden qué filas ve cada cuenta. |

Si una alta falla, la base no deja nada a medias: todo ocurre en una transacción.

## 6. Vistas

| Vista | Para qué |
|---|---|
| `vista_alumno_detalle` | Ficha del alumno y lista de alumnos (con apellidos, domicilio, grupo, aula y tutor). |
| `vista_horario_alumno` | Horario semanal. |
| `vista_boleta` | Calificaciones por periodo. |
| `vista_asistencia_resumen` | Presentes, faltas y retardos por materia. |
| `vista_kardex` | Promedio por ciclo y materia. |
| `vista_aspirantes` | Bandeja de aspirantes con sus datos y su tutor (solo administración). |

Todas usan `security_invoker`: respetan la seguridad de quien consulta.

## 7. Reglas que cuida la base

- Un solo ciclo activo, un solo teléfono principal por persona y un solo tutor
  principal por alumno.
- Un alumno no puede estar activo en dos grupos del mismo ciclo.
- La materia de una asignación debe ser del mismo semestre que el grupo.
- Sin choques de horario del mismo grupo o del mismo docente.
- La calificación debe usar un periodo del ciclo del grupo y estar entre 0 y 10.
- Solo se captura calificación o asistencia a alumnos del grupo; el docente no
  puede cambiar a quién pertenece un registro ni falsificar quién lo capturó.
- Nadie cambia su propio rol ni reactiva su cuenta.
- El folio del aspirante (`ASP-2026-00001`) y la fecha de aceptación del aviso de
  privacidad los pone la base.

## 8. Versión en SQL Server

`base-de-datos/sql-server/control_escolar_sqlserver.sql` es la **misma base**
traducida a SQL Server (tablas, llaves, reglas e índices), en minúsculas, con
`varchar` y sin `dbo`. Se generó a partir de la base real, así que coincide con
`01_esquema.sql`. No incluye lo que es propio de Supabase (RLS, funciones,
triggers y vistas); los `enum` son `varchar` con un `check` de los valores
permitidos.
