# Portal de Control escolar (PHP)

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

Para dar de alta alumnos y docentes y para entrar con matrícula hace falta `SUPABASE_SERVICE_KEY`
en `.env`. Las altas llaman a funciones de la base (`registrar_alumno`, `registrar_docente`) que
crean todo en un solo paso; ver [`base-de-datos.md`](base-de-datos.md).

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
> cambia `SUPABASE_URL` **y** `SUPABASE_ANON_KEY` juntas (cada proyecto tiene su propia llave).
> Para entrar con **matrícula** hace falta `SUPABASE_SERVICE_KEY`.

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

La base se crea con `base-de-datos/01_tablas.sql`, `02_seguridad_y_funciones.sql` y `03_catalogos.sql` (ver
[`instalacion.md`](instalacion.md)). El portal necesita la versión normalizada:
`diagnostico.php` avisa si falta.

### Importar alumnos desde Excel o CSV

`importar.php` acepta `.xlsx` o `.csv` (máximo 100 alumnos por archivo). Columnas
obligatorias: `matricula`, `nombre`, `apellido_paterno`. Opcionales:
`apellido_materno`, `curp`, `fecha_nacimiento`, `correo`, `telefono`, domicilio
(`calle`, `numero`, `colonia`, `municipio`, `estado`, `cp`), grupo (`semestre`,
`grupo`, `turno`) y tutor (`tutor_nombre`, `tutor_apellido_paterno`,
`tutor_apellido_materno`, `tutor_telefono`, `parentesco`). Un archivo con una sola
columna `apellidos` también sirve: se separa en paterno y materno.

`base-de-datos/plantillas/alumnos_ejemplo.xlsx` trae 24 alumnos ficticios de
1° A matutino (matrículas `26-0101` a `26-0124`) para probar. Antes hay que
cargar `04_datos_ejemplo.sql`, que crea el grupo. Para borrarlos:
`borrar_datos_ejemplo.sql` y las cuentas en Authentication → Users.

---

## 4. Cómo se inicia sesión

1. La persona escribe **matrícula o correo** y contraseña.
2. Si es matrícula, el servidor pide a la base el correo de su cuenta con la
   función `correo_acceso_de_matricula()` (solo la llave de servidor puede
   llamarla).
3. Supabase Auth valida la contraseña.
4. Se lee el rol en `perfiles` y se guarda la sesión en el servidor.

La cookie es `HttpOnly`, `SameSite=Lax` y `Secure` cuando hay HTTPS.
JavaScript no puede leer los tokens de Supabase: quedan en el servidor.

### Crear una cuenta de alumno (mientras llega el módulo administrativo)

1. **Authentication → Users → Add user** con el correo
   `matricula@alumnos.jmmp.edu.mx` y una contraseña temporal.
2. Copia el UUID del usuario.
3. Mejor usa **Alta de alumno** en el portal: crea la cuenta y, en un solo paso
   (`registrar_alumno()`), la persona, el alumno, su grupo y su tutor.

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
| RLS como última barrera | `base-de-datos/02_seguridad_y_funciones.sql`, sección 7 |
| CSP, `X-Frame-Options`, `nosniff` | `app/bootstrap.php` |
| `service_role` solo en servidor | `.env` + `.gitignore` |

Pendiente para producción: HTTPS obligatorio, respaldos probados, correo
transaccional y revisión de logs.

---

## 6. Qué sigue

1. Pantalla para editar los datos de un alumno (hoy solo se dan de alta).
2. Boletas en PDF y reportes.
3. Recuperación de contraseña por correo (hoy la restablece administración).

## Aspecto visual
El portal comparte la paleta y la tipografía del sitio:
- `css/estilos.css`: variables de color (`:root`), tipografías, base y encabezado.
- `css/portal-app.css`: todo lo propio del portal (menú, acceso, tarjetas, tablas, formularios, avisos). Incluye los ajustes para celular.
- `portal/portal.js`: mostrar/ocultar contraseña y menú desplegable en celular.
- `portal/app/views/layout.php` y `portal/app/nav.php`: estructura y menú de cada rol.
