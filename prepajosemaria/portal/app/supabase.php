<?php
declare(strict_types=1);

/**
 * Acceso a Supabase.
 *
 * Regla de oro: las consultas normales usan el token del usuario que inició
 * sesión (RLS decide qué filas ve). La clave service_role solo se usa en
 * operaciones de servidor: resolver una matrícula, crear cuentas, auditar.
 */

function supabase_direccion(string $ruta): string
{
    return config('supabase_url') . $ruta;
}

/**
 * Consulta PostgREST.
 *
 * @param array<string,string|int> $consulta  Filtros de PostgREST.
 * @param string|null             $token     JWT del usuario.
 * @param bool                    $servicio  Usa service_role (omite RLS).
 * @param string|null             $prefer    Cabecera Prefer adicional.
 */
function supabase_consulta(
    string $metodo,
    string $tabla,
    array $consulta = [],
    ?array $cuerpo = null,
    ?string $token = null,
    bool $servicio = false,
    ?string $prefer = null
): array {
    $clave = $servicio ? config('supabase_service_key') : config('supabase_anon_key');

    if ($servicio && $clave === '') {
        return [
            'status'  => 0,
            'data'    => null,
            'error'   => 'Falta SUPABASE_SERVICE_KEY en el archivo .env.',
            'headers' => [],
        ];
    }

    $url = supabase_direccion('/rest/v1/' . ltrim($tabla, '/'));

    if ($consulta !== []) {
        $url .= '?' . http_build_query($consulta, '', '&', PHP_QUERY_RFC3986);
    }

    $cabeceras = [
        'apikey: ' . $clave,
        'Accept: application/json',
    ];

    $autorizacion = $token ?: ($servicio ? $clave : '');
    if ($autorizacion !== '') {
        $cabeceras[] = 'Authorization: Bearer ' . $autorizacion;
    }

    if ($metodo !== 'GET') {
        $cabeceras[] = 'Content-Type: application/json';
        $cabeceras[] = 'Prefer: ' . ($prefer ?? 'return=representation');
    } elseif ($prefer !== null) {
        $cabeceras[] = 'Prefer: ' . $prefer;
    }

    return http_json($metodo, $url, $cabeceras, $cuerpo);
}

/** Inicia sesión contra Supabase Auth con correo y contraseña. */
function supabase_iniciar_sesion(string $correo, string $clave): array
{
    $respuesta = http_json(
        'POST',
        supabase_direccion('/auth/v1/token?grant_type=password'),
        [
            'apikey: ' . config('supabase_anon_key'),
            'Content-Type: application/json',
        ],
        ['email' => $correo, 'password' => $clave]
    );

    if ($respuesta['status'] === 200 && !empty($respuesta['data']['access_token'])) {
        $datos = $respuesta['data'];

        return [
            'ok'            => true,
            'access_token'  => (string) $datos['access_token'],
            'refresh_token' => (string) ($datos['refresh_token'] ?? ''),
            'expires_in'    => (int) ($datos['expires_in'] ?? 3600),
            'user_id'       => (string) ($datos['user']['id'] ?? ''),
            'email'         => (string) ($datos['user']['email'] ?? $correo),
            'error'         => null,
        ];
    }

    return [
        'ok'    => false,
        'error' => http_mensaje($respuesta),
    ];
}

/** Renueva el token del usuario. */
function supabase_renovar_token(string $refresh_token): array
{
    $respuesta = http_json(
        'POST',
        supabase_direccion('/auth/v1/token?grant_type=refresh_token'),
        [
            'apikey: ' . config('supabase_anon_key'),
            'Content-Type: application/json',
        ],
        ['refresh_token' => $refresh_token]
    );

    if ($respuesta['status'] === 200 && !empty($respuesta['data']['access_token'])) {
        $datos = $respuesta['data'];

        return [
            'ok'            => true,
            'access_token'  => (string) $datos['access_token'],
            'refresh_token' => (string) ($datos['refresh_token'] ?? $refresh_token),
            'expires_in'    => (int) ($datos['expires_in'] ?? 3600),
        ];
    }

    return ['ok' => false, 'error' => http_mensaje($respuesta)];
}

/** Perfil (rol y persona) de una cuenta. */
function supabase_perfil(string $token, string $id_perfil): ?array
{
    $respuesta = supabase_consulta(
        'GET',
        'perfiles',
        [
            'select'    => 'rol,id_persona,activo,debe_cambiar_contrasena,personas(nombre,apellido_paterno,apellido_materno)',
            'id_perfil' => 'eq.' . $id_perfil,
            'limit'     => 1,
        ],
        null,
        $token
    );

    if ($respuesta['status'] !== 200 || !is_array($respuesta['data']) || $respuesta['data'] === []) {
        if ($respuesta['status'] !== 200) {
            error_log('portal: no se pudo leer el perfil: ' . http_mensaje($respuesta));
        }
        return null;
    }

    $fila = $respuesta['data'][0];
    $persona = is_array($fila['personas'] ?? null) ? $fila['personas'] : [];

    return [
        'rol'           => (string) ($fila['rol'] ?? ''),
        'id_persona'    => (string) ($fila['id_persona'] ?? ''),
        'activo'        => (bool) ($fila['activo'] ?? false),
        'cambiar_clave' => (bool) ($fila['debe_cambiar_contrasena'] ?? false),
        'nombre'        => (string) ($persona['nombre'] ?? ''),
        'apellidos'     => apellidos_de($persona),
    ];
}

/** Traduce los errores de Supabase Auth a algo que el usuario entienda. */
function traducir_error_auth(string $mensaje): string
{
    if (preg_match('/invalid login credentials|invalid_grant/i', $mensaje)) {
        return 'Matrícula o correo y contraseña incorrectos.';
    }

    if (preg_match('/email not confirmed/i', $mensaje)) {
        return 'La cuenta todavía no confirma el correo. Pide apoyo en Control escolar.';
    }

    if (preg_match('/too many requests|rate limit/i', $mensaje)) {
        return 'Demasiados intentos seguidos. Espera un minuto y vuelve a probar.';
    }

    if (preg_match('/user not found/i', $mensaje)) {
        return 'Matrícula o correo y contraseña incorrectos.';
    }

    if (preg_match('/ssl|certificate|cainfo|unable to get local issuer/i', $mensaje)) {
        error_log('portal: error de certificado SSL al hablar con Supabase: ' . $mensaje);
        return 'No se pudo establecer una conexión segura con el servidor. Avisa al administrador del sistema.';
    }

    if (preg_match('/failed to fetch|network|could not resolve|timeout|timed out|connection refused|couldn.t connect/i', $mensaje)) {
        return 'No hay conexión con el servidor. Revisa tu internet e inténtalo de nuevo.';
    }

    error_log('portal: error de autenticación: ' . $mensaje);
    return 'No se pudo iniciar sesión. Inténtalo de nuevo.';
}
