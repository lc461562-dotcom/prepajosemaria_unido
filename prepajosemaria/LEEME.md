# Preparatoria José María Morelos y Pavón

Sitio web de la preparatoria y **portal de Control escolar** (alumnos, tutores,
docentes y administración) con base de datos en **Supabase**.

## Estructura del proyecto

```
prepajosemaria/
├── index.html, identidad.html, oferta-educativa.html,
│   vida-estudiantil.html, noticias.html, aspirantes.html,
│   contacto.html               Páginas del sitio público
├── contacto.php                Recibe el formulario «Apartar lugar»
├── css/                        estilos.css (sitio) · portal-app.css (portal)
├── js/                         sitio.js · redes.js (enlaces de redes sociales)
├── fuentes/                    Tipografías del sitio (Inter y Lora)
├── img/                        Fotos, logos e iconos del sitio
├── archivos/                   PDF públicos: aviso legal, privacidad, plan de estudios
│
├── portal/                     Portal de Control escolar (PHP 8.1+)
│   ├── *.php                   Una página por pantalla
│   ├── app/                    Código interno (no se sirve por web)
│   └── .env.example            Plantilla de configuración
│
├── base-de-datos/              Código de la base de datos (Supabase)
│   ├── 01_tablas.sql           Tablas y relaciones (borra y crea desde cero)
│   ├── 02_seguridad_y_funciones.sql  Funciones, triggers, vistas y seguridad (RLS)
│   ├── 03_catalogos.sql        Datos base de la escuela (materias, ciclo…)
│   ├── 04_datos_ejemplo.sql    Opcional: datos ficticios para probar
│   ├── borrar_datos_ejemplo.sql
│   ├── verificar.sql           Comprueba que la base esté completa
│   ├── consultas.sql           Consultas de ejemplo
│   ├── plantillas/             Excel de ejemplo para «Importar alumnos»
│   └── sql-server/             La misma base en SQL Server (para clase)
│
└── docs/                       Documentación
    ├── instalacion.md          Supabase + base de datos + portal, paso a paso
    ├── base-de-datos.md        Modelo, normalización, tablas y seguridad
    ├── diagramas/              Diagramas entidad-relación (por módulo y completo)
    ├── portal.md               Cómo está hecho el portal y cómo configurarlo
    ├── sitio.md                Cómo editar el sitio (colores, textos, carruseles…)
    ├── git.md                  Cómo trabajar con Git
    └── pruebas-mantishub.md    Casos de prueba
```

## Empezar

1. **Base de datos:** sigue [`docs/instalacion.md`](docs/instalacion.md). En resumen,
   en Supabase → SQL Editor ejecutas, en orden, `base-de-datos/01_tablas.sql`,
   `02_seguridad_y_funciones.sql` y `03_catalogos.sql`.
2. **Portal:** copia `portal/.env.example` a `portal/.env` y llena las llaves de
   Supabase. Para probar en tu computadora usa XAMPP (ver
   [`docs/portal.md`](docs/portal.md)).
3. **Comprobar:** abre `portal/diagnostico.php` (solo en local) y ejecuta
   `base-de-datos/verificar.sql` en Supabase.

## Reglas importantes

- La llave `SUPABASE_SERVICE_KEY` vive **solo** en `portal/.env` (que está en
  `.gitignore`). Nunca va en HTML, JavaScript ni en el repositorio.
- `.htaccess` impide que se sirvan por web `portal/app/`, `base-de-datos/`,
  `docs/` y los archivos `.sql` y `.env`.
- No cambies los atributos `name="…"` de los formularios ni las clases del HTML:
  los usan `contacto.php`, el CSS y el JavaScript.
