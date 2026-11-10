# Preparatoria José María Morelos y Pavón — Guía del proyecto

## Estructura de carpetas

```
paginaPreparatoria/
├── index.html                  Inicio (portada con carrusel)
├── identidad.html              Identidad institucional
├── oferta-educativa.html       Oferta educativa
├── vida-estudiantil.html       Vida estudiantil
├── noticias.html               Noticias y eventos
├── aspirantes.html             Aspirantes (requisitos, proceso y documentos)
├── contacto.html               Contacto (datos, formulario "Apartar lugar" y preguntas frecuentes)
│
├── css/
│   └── estilos.css             ÚNICO archivo de estilos (sitio + portal)
├── js/
│   ├── sitio.js                JavaScript del sitio (carruseles, pestañas, menú, transición)
│   └── redes.js                Enlaces de Facebook, Instagram y WhatsApp (edita solo este archivo)
│
├── img/                        logos/ · portada/ · eventos/ · aspirantes/ · redes/ · iconos/
├── docs/                       avisoLegal.pdf · politicaPrivacidad.pdf · plan-estudios.pdf · modelo-datos.md
│   └── diagramas/              3 diagramas entidad-relación + modelo físico (.svg, .png y fuente .dot)
│                                generar.js · visor en docs/diagramas.html
├── supabase/                   Base de datos del portal (ver supabase/README.md)
│   └── migrations/             0001_tipos_y_tablas.sql · 0002_rls.sql · 0003_formulario_aspirantes.sql (opcional)
└── portal/
    └── index.html              Acceso a Control escolar (usa el mismo css/estilos.css)
```

## Qué toca cada cosa

| Quiero cambiar… | Archivo | Dónde |
|---|---|---|
| Cualquier color | `css/estilos.css` | Sección 1, bloque `:root` |
| Fondo general de la página | `css/estilos.css` | `--fondo-pagina` |
| Color de los títulos | `css/estilos.css` | `--texto-titulo` |
| Color del texto normal | `css/estilos.css` | `--texto` y `--texto-suave` |
| Fondo del encabezado / pie | `css/estilos.css` | `--fondo-encabezado` / `--fondo-pie` |
| Fondo de las bandas oscuras (cifras, valores, cita) | `css/estilos.css` | `--fondo-oscuro` |
| Opción activa del menú | `css/estilos.css` | `--fondo-seleccion` |
| Forma / tamaño del logo | `css/estilos.css` | `--logo-radio`, `--logo-alto` |
| Ancho máximo del contenido | `css/estilos.css` | `--ancho-max` y `--margen-lateral` |
| Enlaces de redes sociales | `js/redes.js` | `facebook`, `instagram`, `whatsapp` |
| Velocidad de los carruseles | `index.html` y los `.html` con `data-carrusel` | atributo `data-auto` (milisegundos) |
| Velocidad de la transición entre páginas | `css/estilos.css` | `--duracion-pagina` |
| Fotos de la portada (inicio) | `index.html` | bloque `<section class="portada">`, cada `<img src>` |
| Textos y fotos de una página | el `.html` de esa página | busca el texto o el `src="img/…"` |
| Menú de navegación | todos los `.html` | bloque `<nav class="menu">` (igual en todas) |
| Campos del formulario | `contacto.html` | etiquetas `<input>` / `<select>` |
| Pantalla de acceso | `portal/index.html` | — |

### Colores independientes
Cada variable de color controla una sola cosa: hay variables de **fondo** (`--fondo-…`),
de **texto** (`--texto-…`) y de **líneas** (`--borde`, `--linea-…`). Ninguna sirve de fondo y
de texto a la vez, así que cambiar un fondo no modifica ningún texto, ni al revés.

## Cómo agregar cosas

- **Un carrusel**: copia un bloque `<div class="carrusel" data-carrusel>` de cualquier página y cambia
  las diapositivas (`diap-foto`, `diap-noticia`, `diap-ancha`, `diap-texto`).
- **Velocidad de un carrusel**: agrega o cambia `data-auto="8000"` en el `<div class="carrusel">`
  (8000 = 8 segundos entre cada avance). Se detiene solo al pasar el mouse por encima.
- **Una diapositiva de portada**: copia un `<div class="portada-slide">` en `index.html`.
- **Una pestaña de materias**: agrega un `<button>` en `.tabs-lista` y su `<div class="tab-panel">` en el mismo orden.
- **Una página nueva**: copia `noticias.html`, cambia `<title>`, el contenido de `<main>` y la clase `activo`
  del menú; agrega el enlace al menú de **todas** las páginas.

## Estructura de navegación (después del estudio de usabilidad)

El menú tiene **siete** secciones: Inicio · Identidad · Oferta educativa · Vida estudiantil · Noticias · Aspirantes · Contacto.
Cada tema vive en **un solo lugar** para que nadie tenga que adivinar dónde buscarlo:

| Tema | Dónde está |
|---|---|
| Datos de contacto (teléfono, correo, horario, dirección) | `contacto.html#datos` |
| Formulario "Apartar lugar" | `contacto.html#apartar-lugar` |
| Preguntas frecuentes | `contacto.html#faq` |
| Requisitos, proceso y documentos | `aspirantes.html` |
| Fechas de admisión | `noticias.html#fechas-admision` |
| Calendario escolar | `oferta-educativa.html#calendario` |

`aspirantes.html` ya no repite el formulario ni las preguntas frecuentes: solo enlaza a Contacto.
`noticias.html` ya no tiene el calendario: se movió a Oferta educativa.

## Estado del contenido (octubre 2026)

- **Misión, visión, objetivos, claves BUAP/SEP, teléfono y correo:** tomados de `DatosPrepa.docx` del ZIP de información.
- **Plan de estudios:** transcrito de las imágenes del ZIP y disponible en `docs/plan-estudios.pdf`. Falta el **2.º semestre**, que no venía en las imágenes.
- **Fotografías:** se incorporaron 21 imágenes nuevas del ZIP a `img/eventos/`.
- **Pendiente de información oficial:** requisitos y fechas de admisión, noticias y comunicados reales, dirección exacta y horarios.
- **Redes sociales:** los iconos y su funcionamiento ya están listos. Solo faltan las URL en `js/redes.js`.
- **Pendiente de desarrollo:** backend de los formularios (`contacto.php`) y conexión del portal a Supabase.
  El esquema de la base ya está listo en `supabase/` y explicado en `docs/modelo-datos.md`; falta crear el proyecto y pegar las claves.

## Importante

- No cambies los **nombres de las clases** (`class="banda"`, `class="carrusel"`…): están enlazados con el CSS y el JS.
- No cambies los atributos **`name="…"`** de los formularios: los leerá el backend.
- Para las redes sociales edita **solo `js/redes.js`**; no hace falta tocar las 7 páginas.
- Cuando tengas la información oficial pendiente, sustitúyela en el `.html` correspondiente.
- La transición entre páginas se desactiva sola si la persona tiene activada la opción de "reducir movimiento".
- Si JavaScript falla, el sitio sigue siendo legible (los carruseles se pueden deslizar y todo el contenido está en el HTML).

## Control escolar (portal)

- El menú del sitio abre `portal/index.html` en la misma pestaña.
- El acceso usa Supabase Auth (`portal/acceso.js` y `js/supabase-cliente.js`) y conduce al panel protegido `portal/panel.html`.
- El perfil de la base de datos determina el rol; las políticas RLS limitan los registros que recibe cada cuenta. No se aceptan cuentas de demostración.
- Para usar el portal en producción, configura el proyecto Supabase, las cuentas institucionales, sus perfiles y las políticas descritas en `supabase/README.md`.
