<?php
declare(strict_types=1);

/**
 * Configuración del portal.
 *
 * Los valores salen de portal/.env.
 *
 * El proyecto de Supabase NO tiene valor por defecto: si falta SUPABASE_URL o
 * SUPABASE_ANON_KEY, el portal avisa qué falta en lugar de conectarse en
 * silencio a otro proyecto. La clave secreta tampoco tiene nunca un valor
 * por defecto.
 */

// Por omisión: portal/.env. En un servidor con Nginx o con el código fuera
// de public_html se puede apuntar a otra ruta con la variable PORTAL_ENV_FILE.
$ruta_env = getenv('PORTAL_ENV_FILE');
if (!is_string($ruta_env) || $ruta_env === '') {
    $ruta_env = dirname(__DIR__) . '/.env';
}

$valores_archivo_env = cargar_env($ruta_env);

$texto = static function (string $clave, string $defecto = '') use ($valores_archivo_env): string {
    $valor = $valores_archivo_env[$clave] ?? '';
    return trim($valor) !== '' ? trim($valor) : $defecto;
};

$entero = static function (string $clave, int $defecto, int $minimo, int $maximo) use ($valores_archivo_env): int {
    $valor = isset($valores_archivo_env[$clave]) ? (int) $valores_archivo_env[$clave] : $defecto;
    return max($minimo, min($maximo, $valor));
};

$bandera = static function (string $clave, bool $defecto = false) use ($valores_archivo_env): bool {
    if (!isset($valores_archivo_env[$clave])) {
        return $defecto;
    }
    return in_array(strtolower(trim($valores_archivo_env[$clave])), ['1', 'true', 'si', 'sí', 'yes', 'on'], true);
};

return [
    'app_env'   => $texto('APP_ENV', 'local'),
    'app_debug' => $bandera('APP_DEBUG', false),

    'env_archivo'          => $ruta_env,
    'env_encontrado'       => is_file($ruta_env),

    'supabase_url'         => rtrim($texto('SUPABASE_URL', ''), '/'),
    'supabase_anon_key'    => $texto('SUPABASE_ANON_KEY', ''),
    'supabase_service_key' => $texto('SUPABASE_SERVICE_KEY', ''),

    // Ruta a cacert.pem (solo si el PHP no encuentra los certificados solo, p. ej. XAMPP).
    'ca_bundle'            => $texto('SSL_CA_BUNDLE', ''),

    'session_name'         => preg_replace('/[^A-Za-z0-9_]/', '', $texto('SESSION_NAME', 'jmmp_portal')) ?: 'jmmp_portal',
    'session_idle_minutes' => $entero('SESSION_IDLE_MINUTES', 45, 5, 480),

    'alumnos_dominio' => $texto('ALUMNOS_DOMINIO', 'alumnos.jmmp.edu.mx'),
];
