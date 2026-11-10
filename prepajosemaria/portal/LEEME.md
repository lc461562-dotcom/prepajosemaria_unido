# Portal · Control escolar (PHP)

Portal del sitio: acceso, ficha del alumno, horario, calificaciones,
asistencias y —más adelante— captura para docentes y administración.

El sitio público sigue siendo HTML/CSS/JS. Solo esta carpeta es dinámica.

```
portal/
├── index.php            Acceso (matrícula o correo + contraseña)
├── panel.php            Panel según el rol
├── salir.php            Cierre de sesión (solo POST)
├── .htaccess            Bloquea app/ y archivos ocultos
├── .env.example         Plantilla de configuración
└── app/
    ├── bootstrap.php    Arranque, cabeceras de seguridad y sesión
    ├── config.php       Lee el .env
    ├── env.php          Lector de .env
    ├── helpers.php      Utilidades (escapado, fechas, roles)
    ├── http.php         Cliente HTTP con cURL
    ├── supabase.php     Auth y PostgREST
    ├── sesion.php       Cookie de sesión y CSRF
    ├── auth.php         Inicio de sesión, tokens y límite de intentos
    ├── datos.php        Consultas del portal (RLS mediante)
    ├── vistas.php       HTML del panel
    └── views/
        ├── layout.php   Plantilla base
        └── login.php    Pantalla de acceso
```

`portal-js/` es el prototipo anterior en JavaScript. Se conserva solo como
referencia mientras termina la migración; no se debe publicar.

---

## 0. Páginas del portal (por rol)

| Rol | Páginas |
|---|---|
| Todos | `index.php` (acceso), `clave.php` (cambiar contraseña), `salir.php` |
| Alumno / tutor | `panel.php` con menú: Datos generales, Horario, Calificaciones, Asistencias, Kardex |
| Docente | `docente.php` (sus grupos) → `captura.php` (calificaciones por periodo y asistencia por fecha) |
| Administración | `panel.php` (lista/búsqueda de alumnos), `alumno_nuevo.php`, `importar.php` (Excel/CSV), `docentes.php`, `grupos.php` (materias y docentes por grupo), `aspirantes.php`, `bitacora.php`, `restablecer.php` |
| Público | `../contacto.php` recibe el formulario «Apartar lugar» y lo guarda en `aspirantes` |

Cómo está organizado el código (para rediseñar sin romper nada):

* `app/datos.php` consulta Supabase; `app/vistas.php` y cada página arman el HTML;
  `app/views/layout.php` es la plantilla con el menú lateral; `app/nav.php` define el menú por rol.
* `app/altas.php` y `app/importador.php` usan la **llave secreta** (crear cuentas): solo se llaman
  desde páginas que exigen rol de administración.
* Estilos del portal: `css/estilos.css`, secciones 14, 14.1 y 14.2.

Para dar de alta alumnos y docentes (y para el límite de abusos del formulario público) hace falta
`SUPABASE_SERVICE_KEY` en `.env`. Ejecuta también la migración `0009_kardex.sql`.

---

## 1. Probar con XAMPP

Sí, XAMPP sirve. Solo hay que usar **Apache con PHP 8.1 o superior**; MySQL
no se usa (la base está en Supabase).

1. Instala XAMPP con PHP 8.2.
2. Copia todo el proyecto dentro de `htdocs`:
   - Windows: `C:\xampp\htdocs\preparatoria`
   - Linux: `/opt/lampp/htdocs/preparatoria`
3. Enciende **Apache**.
4. Copia `portal/.env.example` a `portal/.env`.
5. Abre `portal/.env` y llena `SUPABASE_SERVICE_KEY` (ver punto 2).
6. Abre <http://localhost/preparatoria/portal/>.

No abras el portal con `file://` ni con el servidor estático de Python: PHP no
se ejecuta así.

### Si Apache marca error 500 o 403

En `C:\xampp\apache\conf\httpd.conf` (o `/opt/lampp/etc/httpd.conf`):

```apache
<Directory "C:/xampp/htdocs">
    AllowOverride All
</Directory>
```

y confirma que estén activos `mod_rewrite` y `mod_headers` (en XAMPP vienen
activos). Después reinicia Apache.

Extensiones necesarias: `curl`, `openssl`, `json` y `session` (vienen activas
en XAMPP). `mbstring` ya no es obligatoria.

### Si aparece "SSL certificate problem"

XAMPP a veces no tiene configurado el paquete de certificados para cURL. En
`php.ini` (XAMPP → Config → PHP (php.ini)) agrega o descomenta:

```ini
curl.cainfo = "C:\xampp\apache\bin\curl-ca-bundle.crt"
openssl.cafile = "C:\xampp\apache\bin\curl-ca-bundle.crt"
```

Si ese archivo no existe, descarga <https://curl.se/ca/cacert.pem>, guárdalo
en `C:\xampp\php\extras\ssl\cacert.pem` y apunta ambas rutas ahí. Reinicia
Apache. **No desactives la verificación SSL**: el portal habla con Supabase por
HTTPS y esa verificación es parte de la seguridad.

---

## 2. Configuración (.env)

> **Cómo comprobar que todo está bien:** abre `http://localhost/…/portal/diagnostico.php`.
> Revisa PHP, el `.env`, el certificado SSL, las llaves y que las tablas existan, y dice qué
> corregir. Solo funciona con `APP_ENV=local` y desde tu propia computadora.
>
> **La URL es la base del proyecto** (`https://xxxx.supabase.co`), **sin** `/rest/v1/` al final:
> el portal agrega `/auth/v1/…` y `/rest/v1/…` por su cuenta. Si cambias de proyecto de Supabase,
> cambia `SUPABASE_URL` **y** `SUPABASE_ANON_KEY` juntas (cada proyecto tiene su propia llave) y
> `js/supabase-cliente.js`. Para entrar con **matrícula** hace falta `SUPABASE_SERVICE_KEY`.

```env
APP_ENV=local
APP_DEBUG=0

SUPABASE_URL=https://TU-PROYECTO.supabase.co
SUPABASE_ANON_KEY=sb_publishable_...

# Project Settings → API → secret key / service_role
SUPABASE_SERVICE_KEY=sb_secret_...

SESSION_NAME=jmmp_portal
SESSION_IDLE_MINUTES=45
ALUMNOS_DOMINIO=alumnos.jmmp.edu.mx
```

La clave `SUPABASE_SERVICE_KEY`:

- **Nunca** va en el navegador, en JavaScript ni en el repositorio.
- Solo la usa el servidor para buscar el correo de una matrícula, crear
  cuentas, registrar intentos y escribir la auditoría.
- Si se deja vacía, el acceso **por correo** funciona, pero el acceso por
  matrícula y el límite de intentos quedan desactivados.

El archivo real `.env` está en `.gitignore`.

Si el hosting usa Nginx o el código queda fuera de `public_html`, mueve el
`.env` fuera de la carpeta pública y define `PORTAL_ENV_FILE` en la
configuración de PHP-FPM/Apache apuntando a esa ruta. Así la clave de servicio
no depende de una regla de Apache.

---

## 3. Base de datos

El portal funciona con el esquema actual. Para aprovechar el acceso por
matrícula, la auditoría y el expediente, ejecuta una vez en **Supabase → SQL Editor**:

```text
supabase/migrations/0005_acceso_auditoria.sql
supabase/migrations/0006_aspirantes.sql
supabase/migrations/0007_operacion_escolar.sql
```

Agrega:

| Objeto | Para qué |
|---|---|
| `alumnos.correo_acceso` | Correo con el que inicia sesión el alumno |
| `perfiles.debe_cambiar_password` | Obligar cambio de contraseña temporal |
| `bitacora` | Auditoría de altas, cambios e importaciones |
| `intentos_login` | Límite de 5 fallos en 15 minutos |
| `aspirantes.folio` / `seguimiento_aspirante` | Seguimiento de aspirantes |
| `documentos` | Expediente documental (ruta y validación, no el archivo) |
| `movimientos_alumno` | Altas, cambios de grupo y bajas |

Si instalas desde cero, `instalacion-completa.sql` ya incluye las tres migraciones.

El RLS sigue activo: el portal consulta con el token del usuario y la base
decide qué filas devuelve. La clave de servicio solo se usa en las operaciones
descritas arriba.

---

## 4. Cómo se inicia sesión

1. La persona escribe **matrícula o correo** y contraseña.
2. Si es matrícula, el servidor busca su `correo_acceso` (o el correo de
   `personas` como respaldo).
3. Supabase Auth valida la contraseña.
4. Se lee el rol en `perfiles` y se guarda la sesión en el servidor.

La cookie es `HttpOnly`, `SameSite=Lax` y `Secure` cuando hay HTTPS.
JavaScript no puede leer los tokens de Supabase: quedan en el servidor.

### Crear una cuenta de alumno (mientras llega el módulo administrativo)

1. **Authentication → Users → Add user** con el correo
   `matricula@alumnos.jmmp.edu.mx` y una contraseña temporal.
2. Copia el UUID del usuario.
3. En SQL Editor, crea persona + perfil + alumno y guarda el mismo correo en
   `correo_acceso` (ver `supabase/README.md`, punto 3).

Cuando esté el módulo de Control escolar, estos pasos se harán desde el portal
y la clave de servicio no saldrá del servidor.

---

## 5. Seguridad implementada

| Medida | Dónde |
|---|---|
| Contraseñas validadas por Supabase Auth (bcrypt) | `app/supabase.php` |
| Sesión en servidor + cookie `HttpOnly` | `app/sesion.php` |
| Token CSRF en todos los POST | `app/sesion.php` |
| Límite de intentos (5 en 15 min) | `app/auth.php` |
| Mensajes de error genéricos | `app/auth.php` |
| Escapado de toda salida HTML | `e()` en `app/helpers.php` |
| Consultas parametrizadas por PostgREST | `app/datos.php` |
| RLS como última barrera | `supabase/migrations/0002_rls.sql` |
| CSP, `X-Frame-Options`, `nosniff` | `app/bootstrap.php` |
| `service_role` solo en servidor | `.env` + `.gitignore` |

Pendiente para producción: HTTPS obligatorio, respaldos probados, correo
transaccional y revisión de logs.

---

## 6. Qué sigue

1. Módulo de Control escolar: alta de alumnos y tutores, grupos y cuentas.
2. Importación CSV con validación y vista previa.
3. Captura de asistencias y calificaciones para docentes.
4. Cambio obligatorio de contraseña y recuperación.
5. Boletas en PDF y reportes.
6. Retirar `portal-js/` cuando el portal PHP cubra todo.

## Aspecto visual (Campus Morelos)
El portal usa el mismo estilo que el panel de demostración del sitio:
- `css/estilos.css`: estilos del sitio y clases `demo-*` (cabecera, menú azul, tarjetas).
- `css/portal-app.css`: estilos de formularios, tablas, pestañas y avisos del portal con datos reales.
- `portal/app/views/layout.php` y `portal/app/nav.php`: estructura y menú de cada rol.
Los antiguos `portal/index.html`, `acceso.js`, `panel.html` y `panel.js` (demo) se retiraron; siguen en el historial de git.
