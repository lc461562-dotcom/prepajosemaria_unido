<?php
declare(strict_types=1);

/**
 * Utilidades generales del portal.
 */

/**
 * Devuelve un valor de configuración.
 *
 * @return mixed
 */
function config(?string $clave = null, $defecto = null)
{
    static $configuracion = null;

    if ($configuracion === null) {
        $configuracion = require __DIR__ . '/config.php';
    }

    if ($clave === null) {
        return $configuracion;
    }

    return array_key_exists($clave, $configuracion) ? $configuracion[$clave] : $defecto;
}

/**
 * Claves obligatorias que faltan en el .env (vacío si todo está bien).
 *
 * @return string[]
 */
function config_faltante(): array
{
    $faltan = [];
    foreach (['supabase_url' => 'SUPABASE_URL', 'supabase_anon_key' => 'SUPABASE_ANON_KEY'] as $clave => $nombre) {
        if ((string) config($clave, '') === '') {
            $faltan[] = $nombre;
        }
    }
    return $faltan;
}

/** ¿Se pueden mostrar detalles técnicos? Solo en local o con APP_DEBUG=1. */
function modo_tecnico(): bool
{
    return config('app_env') === 'local' || (bool) config('app_debug', false);
}

/** Escapa texto para HTML. */
function escapar($valor): string
{
    return htmlspecialchars((string) ($valor ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

/** Redirige y termina la petición. */
function redirigir(string $destino): never
{
    header('Location: ' . $destino, true, 303);
    exit;
}

/** ¿La petición llegó por HTTPS? (incluye proxies bien configurados) */
function es_https(): bool
{
    if (!empty($_SERVER['HTTPS']) && strtolower((string) $_SERVER['HTTPS']) !== 'off') {
        return true;
    }

    $protocolo = strtolower((string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? ''));
    return $protocolo === 'https';
}

/** Fecha ISO (Y-m-d) a dd/mm/aaaa. */
function fecha_mx(?string $fecha): string
{
    if (!$fecha) {
        return '—';
    }

    $partes = explode('-', substr($fecha, 0, 10));
    if (count($partes) !== 3) {
        return $fecha;
    }

    return $partes[2] . '/' . $partes[1] . '/' . $partes[0];
}

/** Hora HH:MM:SS a HH:MM. */
function hora_corta(?string $hora): string
{
    return $hora ? substr($hora, 0, 5) : '';
}

/** Número con un decimal, o guion si no hay valor. */
function calificacion($valor): string
{
    if ($valor === null || $valor === '') {
        return '—';
    }

    return is_numeric($valor) ? number_format((float) $valor, 1, '.', '') : (string) $valor;
}

/** Matrícula normalizada para buscar: sin espacios y en mayúsculas. */
function normalizar_matricula(string $matricula): string
{
    return strtoupper(preg_replace('/[^A-Za-z0-9._-]/', '', trim($matricula)) ?? '');
}

/** Correo de acceso que se genera para un alumno. */
function correo_de_alumno(string $matricula): string
{
    $usuario = strtolower(preg_replace('/[^A-Za-z0-9._-]/', '', $matricula) ?? '');
    return $usuario . '@' . config('alumnos_dominio');
}

/** ¿Es un UUID válido? Evita mandar basura a PostgREST. */
function es_uuid(string $valor): bool
{
    return (bool) preg_match(
        '/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i',
        $valor
    );
}

/** «Paterno Materno» a partir de una fila de personas (apellido_paterno y apellido_materno). */
function apellidos_de(array $persona): string
{
    return trim(($persona['apellido_paterno'] ?? '') . ' ' . ($persona['apellido_materno'] ?? ''));
}

/** Etiqueta legible de un rol. */
function nombre_rol(string $rol): string
{
    return [
        'admin'           => 'Administrador',
        'control_escolar' => 'Control escolar',
        'docente'         => 'Docente',
        'alumno'          => 'Estudiante',
        'tutor'           => 'Tutor',
    ][$rol] ?? $rol;
}

/** ¿El rol puede administrar? */
function es_administrativo(?string $rol): bool
{
    return in_array($rol, ['admin', 'control_escolar'], true);
}

/* ---------- Avisos de una sola vista (flash) ---------- */

/** Guarda un aviso para mostrarlo en la siguiente página. $tipo: ok | error | info */
function flash(string $tipo, string $mensaje): void
{
    $_SESSION['flash'][] = ['tipo' => $tipo, 'mensaje' => $mensaje];
}

/** Devuelve y borra los avisos pendientes. */
function flash_tomar(): array
{
    $avisos = $_SESSION['flash'] ?? [];
    unset($_SESSION['flash']);
    return is_array($avisos) ? $avisos : [];
}

/** Texto limpio de un campo POST/GET (recorta y limita el largo). */
function campo(string $nombre, int $max = 200, string $origen = 'post'): string
{
    $fuente = $origen === 'get' ? $_GET : $_POST;
    $valor = $fuente[$nombre] ?? '';
    if (!is_string($valor)) {
        return '';
    }
    $valor = trim(preg_replace('/[\x00-\x08\x0B\x0C\x0E-\x1F]/', '', $valor) ?? '');
    return mb_substr($valor, 0, $max);
}

/** ¿La fecha viene como AAAA-MM-DD y existe? */
function fecha_valida(string $fecha): bool
{
    $fecha_convertida = DateTime::createFromFormat('Y-m-d', $fecha);
    return $fecha_convertida !== false && $fecha_convertida->format('Y-m-d') === $fecha;
}

/** Contraseña temporal legible (sin caracteres que se confunden). */
function clave_temporal(int $largo = 10): string
{
    $alfabeto = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    $max = strlen($alfabeto) - 1;
    $clave = '';
    for ($indice = 0; $indice < $largo; $indice++) {
        $clave .= $alfabeto[random_int(0, $max)];
    }
    return $clave;
}
