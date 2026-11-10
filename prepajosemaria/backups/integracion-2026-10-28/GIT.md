# Cómo trabajar con Git en este proyecto

Este repositorio guarda el sitio de la **Preparatoria José María Morelos y Pavón**.
Git registra la historia de los cambios: puedes ver qué cambió, cuándo y volver atrás.

## 1. Conceptos básicos

| Concepto | Qué es |
|---|---|
| **Repositorio** | La carpeta del proyecto + la carpeta oculta `.git/` con todo el historial |
| **Commit** | Una "foto" del proyecto en un momento dado, con un mensaje |
| **Rama (`branch`)** | Una línea de trabajo. La principal se llama `main` |
| **Remoto (`remote`)** | Copia del repositorio en un servidor (GitHub, GitLab…) |
| **`origin`** | Nombre habitual del remoto principal |

## 2. El ciclo diario

```bash
# 1. Ver qué cambió
git status

# 2. Ver el detalle de los cambios
git diff

# 3. Marcar los archivos que quieres guardar
git add .                  # todo
git add contacto.html      # o solo uno

# 4. Guardar la "foto" con un mensaje claro
git commit -m "Corrige el teléfono del formulario de contacto"

# 5. Ver el historial
git log --oneline --graph
```

## 3. Comandos que vas a usar seguido

```bash
git status                 # estado actual
git diff                   # cambios aún no guardados
git diff --staged          # cambios ya marcados con git add
git log --oneline          # historial resumido
git show <hash>            # detalle de un commit
git branch                 # ramas locales
git switch -c mi-rama      # crear y cambiarse a una rama nueva
git switch main            # volver a la rama principal
```

## 4. Deshacer cosas

```bash
# Descartar cambios de un archivo (¡se pierden!)
git restore archivo.html

# Quitar un archivo del "add" sin perder los cambios
git restore --staged archivo.html

# Ver una versión anterior de un archivo sin borrar la actual
git show <hash>:archivo.html

# Revertir un commit ya guardado (crea un commit nuevo que deshace)
git revert <hash>
```

> `git reset --hard` borra cambios de verdad. Evítalo salvo que sepas exactamente qué hace.

## 5. Ramas: trabajar sin romper `main`

Para cambios grandes o experimentos:

```bash
git switch -c mejora-formulario   # crear rama
# ... editar archivos ...
git add .
git commit -m "Agrega validación al formulario"
git switch main                   # volver a la versión estable
git merge mejora-formulario       # traer los cambios ya probados
```

## 6. Publicarlo en GitHub (cuando quieras)

`gh` no está instalado, así que primero se crea el repositorio vacío en github.com
(sin README ni .gitignore) y luego:

```bash
git remote add origin https://github.com/TU-USUARIO/paginaPreparatoria.git
git push -u origin main
```

Después, para subir cambios:

```bash
git push
```

Si el repositorio es público, cualquiera podrá ver el código. Para un sitio real
conviene crearlo **privado** o publicar solo la carpeta compilada.

## 7. Cómo voy a trabajar yo

1. Antes de tocar algo, reviso `git status` y `git diff`.
2. Hago cambios pequeños y con un objetivo claro.
3. Te explico qué modifiqué antes de guardarlo.
4. Cada bloque terminado se guarda en un commit con mensaje descriptivo.
5. Si algo sale mal, se puede volver al commit anterior.

## 8. Reglas del proyecto

- `css/estilos.css` es el único archivo de estilos.
- `js/sitio.js` es el único archivo de JavaScript.
- No renombrar clases ni los `name=""` de los formularios.
- Los textos, cifras y fechas de ejemplo deben sustituirse por los reales.
- El portal (`portal/index.html`) usa Supabase Auth; los perfiles asignan los roles y RLS controla el acceso a los datos.

## 9. Identidad de los commits

La identidad se configuró **solo para este repositorio**:

```
user.name  = Joseph
user.email = joseph@localhost
```

Para cambiarla por tu correo real:

```bash
git config user.name "Tu Nombre"
git config user.email "tu@correo.com"
```

## 10. Ver el sitio en local

```bash
python3 -m http.server 8000
```

Abre <http://localhost:8000> en el navegador.
