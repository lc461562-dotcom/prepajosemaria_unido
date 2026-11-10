# Supabase — instalación y puesta en marcha

Esquema de la base de datos del Control escolar. En esta etapa el portal es
**solo de consulta**: ficha del alumno, materias, horarios, docentes,
calificaciones y asistencias.

```
supabase/
├── README.md
├── instalacion-completa.sql            Todo en un solo archivo (pegar una vez)
├── seed.sql                            Catálogo real de la escuela
├── seed_demo.sql                       OPCIONAL: datos de ejemplo
├── limpiar-demo.sql                    Borra esos datos de ejemplo
├── permisos.sql                        Repara y verifica los permisos (grant)
├── consultas.sql                       Consultas listas para el portal
└── migrations/
    ├── 0001_tipos_y_tablas.sql          Tablas, índices, triggers y vistas
    ├── 0002_rls.sql                     Funciones de apoyo y políticas (RLS)
    └── 0003_formulario_aspirantes.sql   OPCIONAL: buzón del formulario del sitio
```

El modelo está explicado en `docs/modelo-datos.md`.

---

## 1. Crear el proyecto

1. Entra a <https://supabase.com> y crea una organización (gratuita).
2. **New project**:
   - Nombre: `prepa-morelos`
   - Contraseña de base de datos: guárdala en un lugar seguro.
   - Región: la más cercana a Puebla (`us-east-1` o `us-west-1`).
3. Espera a que termine el aprovisionamiento (2–3 minutos).

### Configuración recomendada en el asistente

| Campo | Qué elegir |
|---|---|
| Nombre | `preparatoriaJMMP` (el que prefieras) |
| Contraseña | Genera una y **guárdala**; no se vuelve a mostrar |
| Región | América → **East US (North Virginia)** o **West US (North California)**. Evita São Paulo |
| Habilitar la API de datos | ✅ Sí (la necesita `supabase-js`) |
| Exponer automáticamente nuevas tablas | ❌ No: el esquema da los permisos a mano |
| Habilitar RLS automático | ✅ Sí: cualquier tabla nueva nace cerrada |

Las dos últimas opciones son la combinación más segura: nadie ve una tabla nueva
hasta que se le da permiso y se le escribe una política.

## 2. Ejecutar el esquema

### Opción A — SQL Editor (la más rápida)

Abre `supabase/instalacion-completa.sql`, copia **todo** el contenido y pégalo en
**SQL Editor → New query**. Pulsa **Run** una sola vez.

Ese archivo ya contiene, en orden, las tablas, la seguridad, el buzón del
formulario y el catálogo de materias. Tarda unos segundos.

> **Ojo:** el script **borra el esquema `public` y lo crea de nuevo**. Sirve para
> una instalación nueva o para reiniciar un proyecto de pruebas. Si ya hay datos
> reales, no lo ejecutes: usa las migraciones por separado y escribe una
> migración nueva para los cambios.

### Opción B — archivo por archivo

Si prefieres hacerlo paso a paso:

1. **SQL Editor → New query**: pega `0001_tipos_y_tablas.sql` completo y pulsa **Run**.
2. Repite con `0002_rls.sql`.
3. Solo si quieres guardar los envíos del formulario: ejecuta `0003_formulario_aspirantes.sql`.
4. Repite con `seed.sql`.

Debe terminar sin errores. Se puede volver a ejecutar: usa `if not exists` y borra
las políticas antes de crearlas.

> Si vienes de la versión anterior del modelo (con `alumnos.nombre` y
> `alumnos.direccion`), las tablas ya existen y `if not exists` las dejaría como
> están. En ese caso hay que recrear el esquema (ver abajo).

### Volver a empezar (recrear el esquema)

En un proyecto de pruebas:

```sql
drop schema public cascade;
create schema public;
grant usage on schema public to anon, authenticated, service_role;
```

Después vuelve a ejecutar `instalacion-completa.sql` (que ya hace ese primer
paso) o las migraciones en orden. **Las cuentas de Authentication no se borran**,
pero quedan sin perfil: hay que volver a ligarlas con el bloque del punto 3.

### Opción C — CLI

```bash
npx supabase login
npx supabase link --project-ref TU_PROJECT_REF
npx supabase db push
```

## 3. Crear el primer administrador

1. **Authentication → Users → Add user**: correo y contraseña del responsable.
2. Copia el UUID del usuario.
3. En **SQL Editor**, crea la persona y liga la cuenta en un solo paso:

```sql
with nueva as (
  insert into public.personas (nombre, apellidos, correo)
  values ('Nombre', 'Apellidos', 'correo@escuela.mx')
  returning id
)
insert into public.perfiles (id, persona_id, rol)
select 'UUID-DEL-USUARIO', id, 'admin' from nueva;
```

Los datos personales viven en `personas`; `perfiles` solo guarda la cuenta, el
rol y el estado. Con esa cuenta ya se pueden crear las demás y cargar los datos.

## 4. Cargar el catálogo de la escuela

`seed.sql` ya trae los catálogos (géneros, tipos de teléfono, parentescos y áreas)
y el plan de estudios completo: las 52 materias de 1.º, 3.º, 4.º, 5.º y 6.º
semestre, el ciclo 2026-2027 y los periodos de evaluación.

1. **SQL Editor**: ejecuta `seed.sql` completo (si usaste `instalacion-completa.sql`, ya quedó cargado).
2. Verifica que quedaron las materias:

```sql
select semestre, count(*) from public.materias group by semestre order by semestre;
```

Debe devolver 12 en 1.º, 11 en 3.º, 11 en 4.º, 9 en 5.º y 9 en 6.º.
El 2.º semestre queda vacío hasta que la escuela lo proporcione.

### Datos de ejemplo (opcional)

`seed_demo.sql` crea un grupo 1° A, cuatro docentes, tres alumnos con domicilio y
teléfono, dos tutores, horario, calificaciones y asistencias para ver las vistas
con información. No crea cuentas de acceso.

```text
SQL Editor → New query → pegar seed_demo.sql → Run
```

Para borrarlo después: `limpiar-demo.sql`.

### Consultas de apoyo

`consultas.sql` tiene listas las consultas que usará el portal: ficha, horario,
boleta, promedio, asistencias, alumnos del grupo y horario del grupo.

### Orden para cargar datos reales

1. `generos`, `tipos_telefono`, `parentescos`, `areas` (catálogos; `seed.sql` ya los trae)
2. `ciclos_escolares`
3. `planes_estudio`
4. `materias`
5. `personas` y, si se tienen, `direcciones` y `telefonos`
6. `docentes` (una fila por persona, con su `area_id`)
7. `grupos`
8. `alumnos` (una fila por persona, con su matrícula)
9. `alumno_grupo`
10. `asignaciones`
11. `horarios`
12. `periodos_evaluacion`
13. `calificaciones` y `asistencias`

La regla del modelo: **primero la persona, después el papel**. Un alumno es una
fila en `personas` más una fila en `alumnos` con el mismo `persona_id`. Lo mismo
para docentes y tutores.

## 5. Conectar el sitio

En **Project Settings → API** copia `Project URL` y `anon public key`.
La clave `anon` es pública: **RLS es la que protege los datos**.
La clave `service_role` nunca debe ir en el HTML ni en el repositorio.

## 6. Probar que la seguridad funciona

Con la clave `anon` (sin sesión):

```js
// Debe devolver 0 filas o un error de permisos; nunca datos
const { data } = await supabase.from('alumnos').select('*');
const { data: boleta } = await supabase.from('vista_boleta').select('*');
```

Ya con sesión de alumno:

```js
// Solo las filas del propio alumno
const { data } = await supabase.from('vista_boleta').select('*');
```

Si un alumno ve calificaciones de otro, **detente** y revisa que `0002_rls.sql`
se haya ejecutado completo.

### El formulario no debe pedir la fila de vuelta

`anon` solo tiene `INSERT`, no `SELECT`. Por eso, al guardar un aspirante **no**
uses `.select()` después del `insert`: PostgREST necesita `SELECT` para devolver
la fila y la operación falla con `permission denied`.

```js
// Bien: no devuelve nada, solo confirma
const { error } = await supabase.from('aspirantes').insert(datos);
if (error) { /* mostrar mensaje */ }

// Mal: pide SELECT y falla siempre
await supabase.from('aspirantes').insert(datos).select();
```

## 7. Si aparece "permission denied"

Síntoma: el portal o el formulario responden

```json
{ "code": "42501", "message": "permission denied for table aspirantes" }
```

Significa que los permisos (`grant`) no quedaron aplicados aunque las tablas sí
se crearon. Casi siempre pasa cuando se ejecutó el esquema por partes y el último
bloque no se ejecutó.

Solución: ejecuta `permisos.sql` completo en el SQL Editor. Ese archivo es
idempotente y al final imprime tres comprobaciones. Debe mostrar:

- `24 / 24` tablas con RLS.
- `anon` con **solo** `INSERT` en `aspirantes`.
- `authenticated` con `DELETE, INSERT, SELECT, UPDATE`.

Nunca agregues `SELECT` a `anon` sobre `alumnos`, `calificaciones` o las vistas.

## 8. Notas

- La foto del alumno puede ir en un bucket privado (`documentos`) y mostrarse con
  una URL firmada; en esta etapa no se crean buckets.
- Activa respaldos diarios antes de capturar calificaciones reales.
- El plan gratuito de Supabase pausa proyectos inactivos; para producción conviene
  el plan de pago más pequeño.
- Si más adelante se agregan pagos o inscripción, se crean migraciones nuevas
  (`0004_…`) sin modificar las actuales.
