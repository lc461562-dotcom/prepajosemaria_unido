# Instalación: Supabase, base de datos y portal

## 1. Crear el proyecto en Supabase

1. Entra a <https://supabase.com> y crea una organización (gratuita).
2. **New project** con esta configuración:

| Campo | Qué elegir |
|---|---|
| Nombre | `preparatoriaJMMP` (el que prefieras) |
| Contraseña de la base | Genera una y **guárdala**; no se vuelve a mostrar |
| Región | **East US (North Virginia)** o **West US (North California)** |
| Habilitar la API de datos | ✅ Sí |
| Exponer automáticamente nuevas tablas | ❌ No: el esquema da los permisos a mano |
| Habilitar RLS automático | ✅ Sí: cualquier tabla nueva nace cerrada |

## 2. Crear la base de datos

Todo el código está en la carpeta `base-de-datos/`. En **Supabase → SQL Editor →
New query** ejecuta, en este orden (pega el archivo completo y pulsa **Run**):

| Orden | Archivo | Qué hace |
|---|---|---|
| 1 | `01_esquema.sql` | Crea toda la base: tipos, 35 tablas, llaves, índices, funciones, triggers, 6 vistas, seguridad (RLS) y permisos. Al final muestra 4 comprobaciones que deben decir `ok = true`. |
| 2 | `02_catalogos.sql` | Datos base: géneros, tipos de teléfono, parentescos, áreas, canales de contacto, ocupaciones, plan de estudios con sus 52 materias, ciclo 2026-2027 y periodos de evaluación. |
| 3 | `03_datos_ejemplo.sql` | **Opcional.** Grupo 1° A con docentes, alumnos, tutores, horario, calificaciones y asistencias ficticios. Se borran con `borrar_datos_ejemplo.sql`. |
| 4 | `verificar.sql` | Revisa que no falte nada. El último resultado debe decir **ESQUEMA COMPLETO**. |

> ⚠️ **`01_esquema.sql` empieza borrando todo el esquema `public` con sus
> datos.** Úsalo en un proyecto nuevo o cuando quieras empezar de cero.
> Si tu base ya tiene datos reales que quieres conservar, no lo ejecutes: usa
> `base-de-datos/opcional/0010_conservar_datos.sql` (ver la sección 6).
>
> Las cuentas de **Authentication → Users** no se borran, pero quedan sin perfil:
> hay que volver a ligarlas (sección 3).

## 3. Crear el primer administrador

1. **Authentication → Users → Add user**: correo y contraseña del responsable.
2. Copia el **UUID** del usuario.
3. En el SQL Editor, crea su persona y liga la cuenta:

```sql
with nueva as (
  insert into public.personas (nombre, apellido_paterno, apellido_materno, correo)
  values ('Nombre', 'Paterno', 'Materno', 'correo@escuela.mx')
  returning id
)
insert into public.perfiles (id, persona_id, rol)
select 'UUID-DEL-USUARIO', id, 'admin' from nueva;
```

Con esa cuenta, todo lo demás se hace desde el portal: alta e importación de
alumnos, alta de docentes, grupos y materias, aspirantes y contraseñas.

## 4. Configurar el portal

1. En **Project Settings → API** copia `Project URL`, la llave **publishable /
   anon** y la llave **secret / service_role**.
2. Copia `portal/.env.example` a `portal/.env` y llénalo:

```env
APP_ENV=local
APP_DEBUG=0

SUPABASE_URL=https://TU-PROYECTO.supabase.co
SUPABASE_ANON_KEY=sb_publishable_...
SUPABASE_SERVICE_KEY=sb_secret_...

SESSION_NAME=jmmp_portal
SESSION_IDLE_MINUTES=45
ALUMNOS_DOMINIO=alumnos.jmmp.edu.mx
```

- La URL va **sin** `/rest/v1/` al final.
- La llave publishable/anon es pública: la seguridad la da RLS.
- La llave secret/service_role **nunca** sale del servidor.

3. Prueba en local con XAMPP y abre `http://localhost/…/portal/diagnostico.php`:
   revisa PHP, el `.env`, el certificado SSL, las llaves y las tablas, y dice qué
   corregir. Detalles de XAMPP en [`portal.md`](portal.md).

## 5. Probar que la seguridad funciona

- **Sin sesión** (el sitio público) no se puede leer ninguna tabla. Lo único que
  puede hacer es llamar a `registrar_aspirante()` desde el formulario
  «Apartar lugar», con un límite de 5 registros por hora por conexión.
- **Un alumno** solo ve su ficha, horario, boleta, asistencias y kardex.
- **Un tutor** solo ve a sus hijos (si `puede_ver_calificaciones` está activo).
- **Un docente** solo ve a los alumnos de sus grupos del ciclo activo y captura
  calificaciones y asistencias de sus materias.
- **Administración y control escolar** ven y editan todo.

Si un alumno ve datos de otro, detente: vuelve a ejecutar `01_esquema.sql` en un
proyecto de pruebas y revisa `verificar.sql`.

## 6. Si ya tenías una base con datos (opcional)

`base-de-datos/opcional/0010_conservar_datos.sql` convierte una base creada con
la versión anterior del proyecto a la estructura normalizada **sin perder los
datos** (apellidos, domicilios, aspirantes…). Solo sirve para eso:

1. Haz un respaldo (Database → Backups).
2. Sube primero el portal actualizado; el portal anterior no funciona con la base nueva.
3. Ejecuta el archivo en el SQL Editor. Corre en una transacción: si algo falla, no cambia nada.
4. Revisa los casos dudosos y bórralos al terminar:

```sql
select * from public.revision_normalizacion order by tabla, id;
drop table public.revision_normalizacion;
```

## 7. Recomendaciones

- Activa respaldos diarios antes de capturar calificaciones reales.
- La foto del alumno y los documentos van en un bucket **privado** de Storage;
  la tabla `documentos` guarda solo la ruta, el tipo y su estado.
- El plan gratuito de Supabase pausa los proyectos inactivos; para producción
  conviene el plan de pago más pequeño.
