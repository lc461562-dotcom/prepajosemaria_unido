<?php
declare(strict_types=1);

/**
 * Sesión del portal.
 *
 * La cookie guarda solo el identificador de sesión; los tokens de Supabase
 * viven en el servidor. JavaScript no puede leer la cookie (HttpOnly).
 */

function iniciar_sesion(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) {
        return;
    }

    $minutos = (int) config('session_idle_minutes', 45);

    ini_set('session.use_strict_mode', '1');
    ini_set('session.use_only_cookies', '1');
    ini_set('session.gc_maxlifetime', (string) ($minutos * 60));

    $directorio = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/')), '/');
    $ruta = ($directorio === '' ? '/' : $directorio . '/');

    session_name((string) config('session_name', 'jmmp_portal'));
    session_set_cookie_params([
        'lifetime' => 0,             // se cierra al cerrar el navegador
        'path'     => $ruta,
        'secure'   => es_https(),
        'httponly' => true,
        'samesite' => 'Lax',
    ]);

    session_start();
}

/** Token CSRF de la sesión actual. */
function csrf_token(): string
{
    if (empty($_SESSION['csrf']) || !is_string($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }

    return $_SESSION['csrf'];
}

/** Campo oculto listo para un formulario. */
function csrf_campo(): string
{
    return '<input type="hidden" name="csrf" value="' . escapar(csrf_token()) . '">';
}

/** Valida el token enviado por POST. */
function csrf_valido(): bool
{
    $enviado = $_POST['csrf'] ?? '';
    return is_string($enviado) && $enviado !== '' && hash_equals(csrf_token(), $enviado);
}
