# Cómo editar el sitio

## Qué toca cada cosa

| Quiero cambiar… | Archivo | Dónde |
|---|---|---|
| Cualquier color (sitio y portal) | `css/estilos.css` | Sección 2, bloque `:root` |
| Azul marino del encabezado, pie y botones | `css/estilos.css` | `--marino` y `--marino-2` |
| Color de enlaces | `css/estilos.css` | `--azul` |
| Dorado del botón principal y acentos | `css/estilos.css` | `--dorado` y `--dorado-oscuro` |
| Fondos claros de las bandas | `css/estilos.css` | `--fondo-suave` y `--fondo-tinte` |
| Color del texto | `css/estilos.css` | `--texto` y `--texto-suave` |
| Tipo de letra | `css/estilos.css` | `--fuente` (texto) y `--fuente-titulo` (títulos); los archivos están en `fuentes/` |
| Ancho máximo del contenido | `css/estilos.css` | `--ancho-max` y `--margen` |
| Enlaces de redes sociales | `js/redes.js` | `facebook`, `whatsapp` (si están vacíos, el icono no aparece) |
| Velocidad de los carruseles | los `.html` con `data-carrusel` | atributo `data-auto` (milisegundos) |
| Fotos de la portada (inicio) | `index.html` | bloque `<section class="portada">`, cada `<img src>` |
| Textos y fotos de una página | el `.html` de esa página | busca el texto o el `src="img/…"` |
| Menú y pie de página | todos los `.html` | bloques `<nav class="menu">` y `<footer class="pie">` (iguales en todas) |
| Campos del formulario | `contacto.html` | etiquetas `<input>` / `<select>` |
| Aspecto del portal | `css/portal-app.css` | ver `docs/portal.md` |

Los ajustes para tableta y celular están junto a cada componente dentro de `css/estilos.css`
(bloques `@media`), no en una sección aparte.

## Componentes disponibles

- **Texto + foto**: `<div class="contenedor dos-col">` con un `.texto-bloque` y una `<img class="foto-bloque">`.
  Agrega `invertido` para poner la foto a la izquierda y `justificado` para justificar los párrafos.
- **Mosaico de tres fotos**: `<div class="mosaico">` con tres `<img>` (la primera es la grande).
- **Galería**: `<div class="galeria">` con `<figure>`; `class="ancha"` ocupa dos columnas y `class="alta"` dos filas.
- **Tarjetas con icono**: `<ul class="tarjetas">` (tres por fila) o `<ul class="tarjetas de-4">` (cuatro por fila).
- **Carrusel**: copia un bloque `<div class="carrusel" data-carrusel>` y cambia las diapositivas
  (`diap-foto`, `diap-noticia`, `diap-texto`). `data-auto="8000"` = 8 segundos entre cada avance.
- **Diapositiva de portada**: copia un `<div class="portada-slide">` en `index.html`.
- **Pestaña de materias**: agrega un `<button>` en `.tabs-lista` y su `<div class="tab-panel">` en el mismo orden.
- **Botones**: `boton` (azul marino), `boton-accion` (dorado), `boton-borde` (contorno, sobre fondo oscuro).
- **Página nueva**: copia `noticias.html`, cambia `<title>`, el contenido de `<main>` y la clase `activo`
  del menú; agrega el enlace al menú y al pie de **todas** las páginas.

## Dónde vive cada tema

El menú tiene siete secciones: Inicio · Nosotros · Oferta educativa · Noticias · Galería · Aspirantes · Contacto,
más el acceso a Control escolar. Cada tema vive en un solo lugar:

| Tema | Dónde está |
|---|---|
| Datos de contacto (teléfono, correo, horario, dirección) | `contacto.html#datos` |
| Formulario «Apartar lugar» | `contacto.html#apartar-lugar` |
| Preguntas frecuentes | `contacto.html#faq` |
| Requisitos, proceso y documentos | `aspirantes.html` |
| Fechas de admisión | `noticias.html#fechas-admision` |
| Calendario escolar | `oferta-educativa.html#calendario` |

## Importante

- No cambies los **nombres de las clases** (`class="banda"`, `class="carrusel"`…): están enlazados con el CSS y el JS.
- No cambies los atributos **`name="…"`** de los formularios: los lee `contacto.php`.
- Para las redes sociales edita **solo `js/redes.js`**; no hace falta tocar las 7 páginas.
- Si JavaScript falla, el sitio sigue siendo legible (los carruseles se pueden deslizar y todo el contenido está en el HTML).
