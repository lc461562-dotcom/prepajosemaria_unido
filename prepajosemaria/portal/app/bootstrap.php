<?php
declare(strict_types=1);

/**
 * Arranque común de todas las páginas del portal.
 * Se incluye con: require __DIR__ . '/app/bootstrap.php';
 */

require_once __DIR__ . '/env.php';
require_once __DIR__ . '/helpers.php';
require_once __DIR__ . '/http.php';
require_once __DIR__ . '/supabase.php';
require_once __DIR__ . '/sesion.php';
require_once __DIR__ . '/auth.php';

date_default_timezone_set('America/Mexico_City');

$depurar = (bool) config('app_debug', false);
error_reporting(E_ALL);
ini_set('display_errors', $depurar ? '1' : '0');
ini_set('log_errors', '1');

// Cabeceras de seguridad para todas las páginas del portal.
header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: DENY');
header('Referrer-Policy: strict-origin-when-cross-origin');
header('Permissions-Policy: geolocation=(), camera=(), microphone=()');
header(
    "Content-Security-Policy: default-src 'self'; " .
    "img-src 'self' data:; style-src 'self'; script-src 'self'; " .
    "font-src 'self'; connect-src 'self'; base-uri 'none'; " .
    "form-action 'self'; frame-ancestors 'none'"
);

if (config('app_env') === 'production' && es_https()) {
    header('Strict-Transport-Security: max-age=31536000; includeSubDomains');
}

iniciar_sesion();
