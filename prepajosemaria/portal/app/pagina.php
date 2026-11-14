<?php
declare(strict_types=1);

/**
 * Ayudas comunes de las páginas del portal (después de bootstrap.php).
 *
 *   [$usuario, $token] = portal_inicio(['docente']);
 *   ...
 *   portal_render('Título', 'seccion', $html, $menu);
 */

require_once __DIR__ . '/datos.php';
require_once __DIR__ . '/vistas.php';
require_once __DIR__ . '/nav.php';

/**
 * Exige sesión y, opcionalmente, un rol. Devuelve [usuario, token].
 *
 * @param string[] $roles  Vacío = cualquier rol. 'administrativo' = admin o control escolar.
 */
function portal_inicio(array $roles = []): array
{
    $usuario = acceso_requerido();
    $token = acceso_token();

    if ($token === null) {
        redirigir('index.php');
    }

    $rol = (string) $usuario['rol'];

    if ($roles !== []) {
        $permitido = in_array($rol, $roles, true)
            || (in_array('administrativo', $roles, true) && es_administrativo($rol));

        if (!$permitido) {
            flash('error', 'No tienes permiso para esa sección.');
            redirigir('panel.php');
        }
    }

    // Contraseña temporal: hasta que no la cambie solo puede ver esa pantalla.
    $pagina = basename((string) ($_SERVER['SCRIPT_NAME'] ?? ''));
    if (!empty($usuario['cambiar_clave']) && $pagina !== 'clave.php') {
        redirigir('clave.php');
    }

    return [$usuario, $token];
}

/** En POST exige CSRF válido; si no, avisa y regresa a la misma página. */
function portal_validar_post(): bool
{
    if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
        return false;
    }
    if (!csrf_valido()) {
        flash('error', 'La página caducó. Intenta de nuevo.');
        redirigir(basename((string) $_SERVER['SCRIPT_NAME']));
    }
    return true;
}

/** Dibuja la página dentro de la plantilla con menú lateral y termina. */
function portal_render(string $titulo, string $seccion, string $contenido, ?array $menu = null): never
{
    global $usuario;

    $menu ??= menu_portal((string) $usuario['rol']);
    $body_class = 'portal portal-demo-dashboard';
    $avisos = flash_tomar();

    require __DIR__ . '/views/layout.php';
    exit;
}

/** Tarjeta con título (atajo para las vistas). */
function tarjeta(string $titulo, string $html, string $clase = ''): string
{
    return '<section class="panel-tarjeta ' . escapar($clase) . '"><h2>' . escapar($titulo) . '</h2>' . $html . '</section>';
}

/** Campo de formulario con su etiqueta. */
function campo_form(string $nombre_campo, string $etiqueta, string $valor = '', string $tipo = 'text', string $extra = ''): string
{
    return '<label for="' . escapar($nombre_campo) . '">' . escapar($etiqueta) . '</label>'
        . '<input type="' . escapar($tipo) . '" id="' . escapar($nombre_campo) . '" name="' . escapar($nombre_campo) . '" value="' . escapar($valor) . '" ' . $extra . '>';
}

/** Lista desplegable. $opciones: valor => texto. */
function select_form(string $nombre_campo, string $etiqueta, array $opciones, string $elegido = ''): string
{
    $html = '<label for="' . escapar($nombre_campo) . '">' . escapar($etiqueta) . '</label><select id="' . escapar($nombre_campo) . '" name="' . escapar($nombre_campo) . '">';
    foreach ($opciones as $valor => $texto) {
        $html .= '<option value="' . escapar((string) $valor) . '"' . ((string) $valor === $elegido ? ' selected' : '') . '>' . escapar($texto) . '</option>';
    }
    return $html . '</select>';
}

/** Grupos del ciclo activo: id_grupo => «1° A · matutino». */
function opciones_grupos(string $token): array
{
    $respuesta = supabase_consulta('GET', 'grupos', [
        'select' => 'id_grupo,semestre,nombre,turno,ciclos_escolares!inner(nombre,activo)',
        'ciclos_escolares.activo' => 'eq.true',
        'order'  => 'semestre.asc,nombre.asc',
    ], null, $token);

    $opciones = ['' => '— Sin grupo por ahora —'];
    if ($respuesta['status'] === 200 && is_array($respuesta['data'])) {
        foreach ($respuesta['data'] as $grupo) {
            $opciones[(string) $grupo['id_grupo']] = $grupo['semestre'] . '° ' . $grupo['nombre'] . ' · ' . $grupo['turno'];
        }
    }
    return $opciones;
}

/** Aviso cuando falta la llave de servidor. */
function aviso_sin_servicio(): string
{
    return '<div class="contenedor"><p class="aviso aviso-error">Esta función necesita la llave secreta de Supabase. '
        . 'Agrega <code>SUPABASE_SERVICE_KEY=sb_secret_…</code> en <code>portal/.env</code> y reinicia el servidor.</p></div>';
}
