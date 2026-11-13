# Prueba para MantisHub — Bloque "Apartar lugar"

Copia cada campo en el formulario de "Reportar incidencia" de MantisHub.

| Campo MantisHub | Valor |
|---|---|
| Proyecto | Preparatoria José María Morelos y Pavón — Sitio web |
| Categoría | Formularios / Admisión |
| Resumen (título) | [Prueba] El formulario "Apartar lugar" valida y guarda correctamente al aspirante |
| Severidad | Menor (es una prueba, no un fallo) |
| Prioridad | Normal |
| Reporter | (tu usuario) |
| Versión / Entorno | Navegador ___, escritorio/móvil, `http://localhost:8000` |

## Descripción

Verificar que el formulario de registro de aspirantes de `contacto.html#apartar-lugar` envía los datos a `contacto.php`, valida los campos y confirma el registro.

## Pasos para reproducir

1. Abrir `contacto.html` y bajar a la sección "Apartar lugar".
2. Llenar: nombre, apellidos, teléfono de 10 dígitos, correo válido, fecha de nacimiento, ciclo (2026-2027), grado (1), colegio.
3. Marcar la casilla del aviso de privacidad.
4. Pulsar "Apartar Lugar".

## Resultado esperado

- El navegador valida teléfono (`pattern`), correo (`type=email`) y campos obligatorios.
- Se redirige a `contacto.html?enviado=1#apartar-lugar` y aparece el mensaje de éxito.
- El registro queda guardado en Supabase (tabla `aspirantes`, estado `nuevo`).

## Resultado actual (ejecutado el 2026-11-11)

Prueba del front-end (HTML + JS) con Chrome headless 155 sobre `python3 -m http.server`:

- PASS — Existe el formulario `#form-contacto`.
- PASS — `action="contacto.php"` y `method="post"`.
- PASS — Los 9 campos obligatorios tienen `required` (nombre, apellidos, teléfono, correo, fecha_nacimiento, ciclo, grado, colegio, privacidad).
- PASS — Teléfono con `pattern="[0-9]{10}"` y correo con `type="email"`.
- PASS — Campo trampa `sitio_web` presente.
- PASS — `js/sitio.js` fija la fecha máxima en hoy (2026-11-11).
- PASS — Teléfono inválido (`abc123`) bloquea el envío y muestra el aviso.
- PASS — Teléfono válido (`2221234567`) no bloquea el envío.
- PASS — `?enviado=1` muestra "¡Listo! Recibimos tus datos…".
- PASS — `?error=datos`, `?error=limite` y `?error=servidor` muestran su aviso.
- PASS — Las 7 páginas y `portal/` responden HTTP 200.

No ejecutado (falta PHP en el equipo): el guardado real en Supabase desde `contacto.php` y la regla de límite por IP.

## Casos negativos a comprobar

- Teléfono con letras o menos de 10 dígitos → debe bloquearse.
- Sin aceptar privacidad → debe bloquearse.
- Campo trampa `sitio_web` lleno (bot) → finge éxito pero NO guarda.
- Fecha futura o anterior a 1990 → `contacto.php` responde `error=datos`.

## Notas / adjuntos

Captura de pantalla del mensaje de éxito y del error (si hay).
