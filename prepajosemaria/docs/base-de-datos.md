# Base de datos

Base de PostgreSQL en **Supabase**. Todo el código está en `base-de-datos/`
(cómo instalarla: [`instalacion.md`](instalacion.md)):

- `01_tablas.sql`: tipos, tablas, índices y, al final, las relaciones con
  `alter table … add foreign key … references …`.
- `02_seguridad_y_funciones.sql`: lo que Supabase necesita para el portal
  (funciones, triggers, vistas, seguridad por filas y permisos).

## 1. Ideas principales

1. **Primero la persona, después el papel.** El nombre, la CURP, el correo, el
   domicilio y los teléfonos se guardan una sola vez en `personas`. Un alumno es
   una fila en `personas` más una en `alumnos` cuya llave `id_alumno` vale lo
   mismo que el `id_persona`; igual los docentes (`id_docente`) y los tutores
   (`id_tutor`). El aspirante apunta a su persona con `id_persona`.
2. **Cada tabla habla de una sola cosa.** Los datos que se repetían como texto
   (colonias, municipios, aulas, ocupaciones…) son catálogos con su propia llave
   (`id_colonia`, `id_municipio`, `id_aula`…).
3. **Las relaciones N:M tienen tabla de unión:** `alumno_tutor`, `alumno_grupo`,
   y `asignaciones` (grupo + materia + docente).
4. **Nada se duplica ni se calcula dos veces:** lo que se puede deducir no se
   guarda. El ciclo de un alumno se sabe por su grupo, y el último y el próximo
   contacto de un aspirante salen de `seguimientos_aspirante`.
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
| Llaves | Cada tabla tiene su llave `id_<tabla en singular>` y una regla `unique` sobre la combinación que no se puede repetir (por ejemplo `unique (id_alumno, id_asignacion, id_periodo_evaluacion)` en calificaciones). |

### Nombres de tablas y columnas

- **Llave primaria:** `id_` + la tabla en singular: `id_alumno`, `id_grupo`, `id_periodo_evaluacion`.
- **Llave foránea:** se llama igual que la llave a la que apunta: `asignaciones.id_grupo` → `grupos.id_grupo`.
  Así, al ver `id_ciclo_escolar` en cualquier tabla se sabe a dónde apunta.
- Si una tabla apunta dos veces a la misma, el nombre dice para qué:
  `id_grupo_anterior` / `id_grupo_nuevo`, `id_docente_asesor` (el docente asesor del
  grupo, para no confundirlo con los tutores, que son padres o madres) y
  `id_registrado_por`, `id_validado_por`, `id_asignado_a` (la cuenta que hizo la acción).
- Todo en español y sin abreviaturas: `dia_semana`, `foto_ruta`, `tipo_archivo`,
  `debe_cambiar_contrasena`, `cedula_profesional`, `intentos_inicio_sesion`.
  Se evita la ñ porque da problemas en los nombres: `anio`, `contrasena`, `tamano_bytes`.

La calle se guarda como texto en `direcciones`: el nombre de una calle no
determina ningún otro dato («Hidalgo» existe en muchas colonias).

## 3. Diagramas entidad-relación

Notación de Chen: rectángulo = entidad, doble rectángulo = entidad débil,
elipse = atributo, nombre subrayado = llave primaria, rombo = relación con su
tipo (1:1, 1:N, N:M) y su cardinalidad (mín,máx), punteado = entidad de otro
módulo. Las llaves foráneas no se dibujan como elipse: las representa el rombo.
Se omiten `creado_en` y `actualizado_en`.

Diagrama completo (toda la base en una sola imagen):
[`er_completo.png`](diagramas/er_completo.png) · [`er_completo.pdf`](diagramas/er_completo.pdf).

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

`PK` = llave primaria, `FK` = llave foránea, `PK/FK` = las dos (la llave del alumno es la de su persona).

**Catálogos**

```
generos(PK id_genero, nombre)
tipos_telefono(PK id_tipo_telefono, nombre)
parentescos(PK id_parentesco, nombre)
areas(PK id_area, nombre)
ocupaciones(PK id_ocupacion, nombre)
aulas(PK id_aula, nombre)
canales_contacto(PK id_canal_contacto, nombre)
```

**Domicilio**

```
estados(PK id_estado, nombre)
municipios(PK id_municipio, FK id_estado, nombre)
colonias(PK id_colonia, FK id_municipio, nombre, codigo_postal)
escuelas_secundaria(PK id_escuela_secundaria, nombre, FK id_municipio)
direcciones(PK id_direccion, calle, numero_exterior, numero_interior, FK id_colonia, referencias, creado_en, actualizado_en)
```

**Personas y contacto**

```
personas(PK id_persona, nombre, apellido_paterno, apellido_materno, curp, fecha_nacimiento, FK id_genero, correo, FK id_direccion, creado_en, actualizado_en)
telefonos(PK id_telefono, FK id_persona, FK id_tipo_telefono, numero, es_principal, creado_en)
documentos(PK id_documento, FK id_persona, tipo, estado, archivo_ruta, nombre_original, tipo_archivo, tamano_bytes, observaciones, FK id_validado_por, validado_en, creado_en, actualizado_en)
```

**Cuentas y papeles**

```
perfiles(PK/FK id_perfil, FK id_persona, rol, activo, debe_cambiar_contrasena, ultimo_acceso_en, creado_en, actualizado_en)
alumnos(PK/FK id_alumno, matricula, FK id_escuela_secundaria, foto_ruta, fecha_ingreso, estado, creado_en, actualizado_en)
docentes(PK/FK id_docente, cedula_profesional, FK id_area, activo, creado_en, actualizado_en)
tutores(PK/FK id_tutor, FK id_ocupacion, creado_en, actualizado_en)
alumno_tutor(PK/FK id_alumno, PK/FK id_tutor, FK id_parentesco, contacto_principal, puede_ver_calificaciones, creado_en)
```

**Estructura académica**

```
ciclos_escolares(PK id_ciclo_escolar, nombre, fecha_inicio, fecha_fin, activo, creado_en, actualizado_en)
planes_estudio(PK id_plan_estudio, nombre, clave, anio, vigente, creado_en, actualizado_en)
materias(PK id_materia, FK id_plan_estudio, FK id_area, clave, nombre, semestre, horas_semana, creditos, tipo, activa, creado_en, actualizado_en)
grupos(PK id_grupo, FK id_ciclo_escolar, semestre, nombre, turno, FK id_aula, capacidad, FK id_docente_asesor, activo, creado_en, actualizado_en)
alumno_grupo(PK id_alumno_grupo, FK id_alumno, FK id_grupo, fecha_alta, activo, creado_en)
asignaciones(PK id_asignacion, FK id_grupo, FK id_materia, FK id_docente, creado_en)
horarios(PK id_horario, FK id_asignacion, dia_semana, hora_inicio, hora_fin, FK id_aula)
```

**Evaluación y asistencia**

```
periodos_evaluacion(PK id_periodo_evaluacion, FK id_ciclo_escolar, nombre, tipo, orden, fecha_inicio, fecha_fin)
calificaciones(PK id_calificacion, FK id_alumno, FK id_asignacion, FK id_periodo_evaluacion, calificacion, comentario, FK id_registrado_por, creado_en, actualizado_en)
asistencias(PK id_asistencia, FK id_alumno, FK id_asignacion, fecha, estado, observaciones, FK id_registrado_por, creado_en)
```

**Aspirantes**

```
aspirantes(PK id_aspirante, folio, FK id_persona, FK id_tutor, FK id_ciclo_escolar, grado_interes, turno_interes, FK id_escuela_secundaria, origen, estado, FK id_asignado_a, como_se_entero, mensaje, notas, acepta_privacidad, acepta_privacidad_en, aviso_privacidad_version, ip, user_agent, convertido_en, creado_en, actualizado_en)
seguimientos_aspirante(PK id_seguimiento, FK id_aspirante, FK id_canal_contacto, fecha, notas, estado_anterior, estado_nuevo, fecha_proximo_contacto, FK id_registrado_por, creado_en)
```

**Movimientos y auditoría**

```
movimientos_alumno(PK id_movimiento, FK id_alumno, FK id_ciclo_escolar, tipo, fecha, motivo, FK id_grupo_anterior, FK id_grupo_nuevo, FK id_registrado_por, creado_en)
bitacora(PK id_bitacora, FK id_perfil, correo_perfil, accion, tabla_afectada, id_registro_afectado, datos, ip, creado_en)
intentos_inicio_sesion(PK id_intento, identificador, ip, fue_exitoso, creado_en)
```


## 5. Funciones que usa el portal

| Función | Quién la usa | Qué hace |
|---|---|---|
| `registrar_aspirante(p)` | Sitio público (`contacto.php`) | Valida el formulario, limita a 5 registros por hora por conexión y crea persona + teléfono + aspirante. |
| `registrar_alumno(p)` | Servidor (alta e importación) | En un solo paso: domicilio, persona, teléfono, alumno, perfil, grupo, tutor y movimiento de alta. Si viene `id_aspirante`, reutiliza su persona. |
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
| `vista_aspirantes` | Bandeja de aspirantes con sus datos, su tutor y su último/próximo contacto (solo administración). |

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
`01_tablas.sql`. No incluye lo que es propio de Supabase (RLS, funciones,
triggers y vistas); los `enum` son `varchar` con un `check` de los valores
permitidos.
