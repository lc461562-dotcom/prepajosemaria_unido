<?php
declare(strict_types=1);

/**
 * Autenticación del portal.
 *
 * Flujo:
 *   1. La persona escribe matrícula o correo + contraseña.
 *   2. Si es matrícula, se busca su correo de acceso (service_role).
 *   3. Supabase Auth valida la contraseña.
 *   4. Se lee el perfil (rol) con el token del usuario y se guarda en sesión.
 *
 * Nunca se guarda la contraseña ni se consulta la tabla de usuarios de Auth.
 */

const PORTAL_MAX_INTENTOS = 5;
const PORTAL_VENTANA_INTENTOS = 900; // 15 minutos

/** Inicia sesión. Devuelve ['ok' => bool, 'error' => ?string]. */
function auth_intentar(string $identificador, string $clave): array
{
    $identificador = trim($identificador);

    if ($identificador === '' || $clave === '') {
        return ['ok' => false, 'error' => 'Escribe tu matrícula o correo y tu contraseña.'];
    }

    if (strlen($identificador) > 120 || strlen($clave) > 200) {
        return ['ok' => false, 'error' => 'Los datos no son válidos.'];
    }

    // Sin proyecto de Supabase configurado no hay nada que probar: se dice qué falta.
    $faltan = config_faltante();
    if ($faltan !== []) {
        error_log('portal: configuración incompleta, falta en .env: ' . implode(', ', $faltan)
            . ' (archivo buscado: ' . config('env_archivo') . ')');
        return [
            'ok'    => false,
            'error' => modo_tecnico()
                ? 'Falta configurar en el archivo .env: ' . implode(', ', $faltan)
                    . (config('env_encontrado') ? '.' : ' (no se encontró el archivo ' . config('env_archivo') . ').')
                : 'El portal no está disponible por un problema de configuración. Avisa al administrador.',
        ];
    }

    $ip = (string) ($_SERVER['REMOTE_ADDR'] ?? '0.0.0.0');

    if (auth_intentos_fallidos($identificador, $ip) >= PORTAL_MAX_INTENTOS) {
        return [
            'ok'    => false,
            'error' => 'Demasiados intentos fallidos. Espera 15 minutos o pide apoyo en Control escolar.',
        ];
    }

    // Si trae @ se trata como correo; si no, como matrícula. Así un correo
    // con formato raro llega a Supabase y recibe el mismo error genérico.
    // La matrícula necesita la clave de servidor para buscar el correo de acceso:
    // sin ella se avisa claramente, en vez de decir «contraseña incorrecta».
    if (!str_contains($identificador, '@') && config('supabase_service_key') === '') {
        error_log('portal: acceso por matrícula desactivado: falta SUPABASE_SERVICE_KEY.');
        return [
            'ok'    => false,
            'error' => modo_tecnico()
                ? 'El acceso por matrícula está desactivado: falta SUPABASE_SERVICE_KEY en el .env. Entra con tu correo.'
                : 'El acceso por matrícula no está disponible por ahora. Entra con tu correo institucional.',
        ];
    }

    $correo = str_contains($identificador, '@')
        ? strtolower($identificador)
        : auth_correo_de_matricula($identificador);

    if ($correo === null) {
        auth_registrar_intento($identificador, $ip, false);
        return ['ok' => false, 'error' => 'Matrícula o correo y contraseña incorrectos.'];
    }

    $resultado = sb_login($correo, $clave);

    if (!$resultado['ok']) {
        auth_registrar_intento($identificador, $ip, false);
        return ['ok' => false, 'error' => traducir_error_auth((string) $resultado['error'])];
    }

    $perfil = sb_perfil($resultado['access_token'], $resultado['user_id']);

    if ($perfil === null || !$perfil['activo']) {
        auth_registrar_intento($identificador, $ip, false);
        return [
            'ok'    => false,
            'error' => 'La cuenta entró, pero no tiene un perfil activo. Pide apoyo en Control escolar.',
        ];
    }

    // Sesión nueva: se descarta cualquier dato anterior y se cambia el ID.
    $_SESSION = [];
    session_regenerate_id(true);

    $_SESSION['auth'] = [
        'user_id'       => $resultado['user_id'],
        'email'         => $resultado['email'],
        'access_token'  => $resultado['access_token'],
        'refresh_token' => $resultado['refresh_token'],
        'expires_at'    => time() + max(60, $resultado['expires_in']),
    ];

    $_SESSION['perfil']    = $perfil;
    $_SESSION['perfil_en'] = time();
    $_SESSION['actividad'] = time();
    csrf_token(); // token nuevo para la sesión nueva

    auth_registrar_intento($identificador, $ip, true);
    auth_limpiar_intentos();

    return ['ok' => true, 'error' => null];
}

/**
 * Devuelve el correo de acceso de una matrícula, o null si no existe.
 * Usa service_role porque la tabla alumnos no es legible por anon.
 */
function auth_correo_de_matricula(string $matricula): ?string
{
    if (config('supabase_service_key') === '') {
        error_log('portal: acceso por matrícula desactivado: falta SUPABASE_SERVICE_KEY.');
        return null;
    }

    $matricula = normalizar_matricula($matricula);

    $consulta = [
        'select'   => 'correo_acceso,personas(correo)',
        'matricula'=> 'eq.' . $matricula,
        'limit'    => 1,
    ];

    $respuesta = sb_rest('GET', 'alumnos', $consulta, null, null, true);

    // Si la migración 0005 todavía no se ejecutó, `correo_acceso` no existe.
    // Se reintenta solo con el correo de la persona.
    if ($respuesta['status'] === 400 && str_contains(http_mensaje($respuesta), 'correo_acceso')) {
        $consulta['select'] = 'personas(correo)';
        $respuesta = sb_rest('GET', 'alumnos', $consulta, null, null, true);
    }

    if ($respuesta['status'] !== 200 || !is_array($respuesta['data']) || $respuesta['data'] === []) {
        return null;
    }

    $fila = $respuesta['data'][0];
    $persona = is_array($fila['personas'] ?? null) ? $fila['personas'] : [];

    $correo = trim((string) ($fila['correo_acceso'] ?? ''));
    if ($correo === '') {
        $correo = trim((string) ($persona['correo'] ?? ''));
    }

    return filter_var($correo, FILTER_VALIDATE_EMAIL) ? $correo : null;
}

/** Token válido del usuario; lo renueva si está por vencer. */
function auth_token(): ?string
{
    if (empty($_SESSION['auth']['access_token'])) {
        return null;
    }

    $expira = (int) ($_SESSION['auth']['expires_at'] ?? 0);

    if ($expira > time() + 60) {
        return (string) $_SESSION['auth']['access_token'];
    }

    $refresh = (string) ($_SESSION['auth']['refresh_token'] ?? '');
    if ($refresh === '') {
        auth_olvidar();
        return null;
    }

    $nuevo = sb_refrescar($refresh);
    if (!$nuevo['ok']) {
        auth_olvidar();
        return null;
    }

    $_SESSION['auth']['access_token']  = $nuevo['access_token'];
    $_SESSION['auth']['refresh_token'] = $nuevo['refresh_token'];
    $_SESSION['auth']['expires_at']    = time() + max(60, $nuevo['expires_in']);

    return (string) $nuevo['access_token'];
}

/**
 * Usuario de la sesión, o null.
 * Comprueba inactividad y refresca el perfil cada minuto para detectar
 * cuentas desactivadas o cambios de rol.
 */
function auth_usuario(): ?array
{
    if (empty($_SESSION['auth']['user_id'])) {
        return null;
    }

    $inactividad = time() - (int) ($_SESSION['actividad'] ?? 0);
    if ($inactividad > (int) config('session_idle_minutes', 45) * 60) {
        auth_olvidar();
        return null;
    }

    $_SESSION['actividad'] = time();

    $token = auth_token();
    if ($token === null) {
        return null;
    }

    $necesita_perfil = empty($_SESSION['perfil'])
        || (time() - (int) ($_SESSION['perfil_en'] ?? 0)) > 60;

    if ($necesita_perfil) {
        $perfil = sb_perfil($token, (string) $_SESSION['auth']['user_id']);

        if ($perfil === null || !$perfil['activo']) {
            auth_olvidar();
            return null;
        }

        $_SESSION['perfil']    = $perfil;
        $_SESSION['perfil_en'] = time();
    }

    $perfil = $_SESSION['perfil'];

    return [
        'id'         => (string) $_SESSION['auth']['user_id'],
        'email'      => (string) ($_SESSION['auth']['email'] ?? ''),
        'rol'        => (string) ($perfil['rol'] ?? ''),
        'persona_id' => (string) ($perfil['persona_id'] ?? ''),
        'nombre'     => (string) ($perfil['nombre'] ?? ''),
        'apellidos'  => (string) ($perfil['apellidos'] ?? ''),
        'cambiar_clave' => (bool) ($perfil['cambiar_clave'] ?? false),
    ];
}

/** Exige sesión; si no hay, manda al acceso. */
function auth_requerido(): array
{
    $usuario = auth_usuario();
    if ($usuario === null) {
        redirigir('index.php');
    }
    return $usuario;
}

/**
 * Descarta los datos de acceso pero conserva la sesión PHP.
 * Se usa cuando el token o el perfil dejan de ser válidos: así la pantalla
 * de acceso puede generar un CSRF nuevo sin quedar en un estado roto.
 */
function auth_olvidar(): void
{
    unset($_SESSION['auth'], $_SESSION['perfil'], $_SESSION['perfil_en'], $_SESSION['actividad']);
}

/** Cierra la sesión y borra la cookie. */
function auth_cerrar(): void
{
    $_SESSION = [];

    if (ini_get('session.use_cookies')) {
        $parametros = session_get_cookie_params();
        setcookie(session_name(), '', [
            'expires'  => time() - 42000,
            'path'     => $parametros['path'],
            'domain'   => $parametros['domain'],
            'secure'   => $parametros['secure'],
            'httponly' => true,
            'samesite' => 'Lax',
        ]);
    }

    if (session_status() === PHP_SESSION_ACTIVE) {
        session_destroy();
    }
}

/** Cuenta los fallos recientes de esa matrícula/correo o IP. */
function auth_intentos_fallidos(string $identificador, string $ip): int
{
    if (config('supabase_service_key') === '') {
        return 0;
    }

    // Solo los caracteres que puede tener una matrícula, un correo o una IP.
    // Evita que el valor rompa la sintaxis de filtros de PostgREST.
    $identificador = preg_replace('/[^A-Za-z0-9@._-]/', '', $identificador) ?? '';
    $ip = preg_replace('/[^0-9A-Fa-f:.]/', '', $ip) ?? '';
    if ($identificador === '') {
        $identificador = 'desconocido';
    }
    if ($ip === '') {
        $ip = '0.0.0.0';
    }

    $desde = gmdate('Y-m-d\TH:i:s\Z', time() - PORTAL_VENTANA_INTENTOS);

    $respuesta = sb_rest('GET', 'intentos_login', [
        'select'     => 'id',
        'exito'      => 'eq.false',
        'creado_en'  => 'gte.' . $desde,
        'or'         => '(identificador.eq.' . $identificador . ',ip.eq.' . $ip . ')',
        'limit'      => PORTAL_MAX_INTENTOS + 5,
    ], null, null, true);

    if ($respuesta['status'] !== 200 || !is_array($respuesta['data'])) {
        return 0; // tabla ausente o sin permisos: no se bloquea el acceso
    }

    return count($respuesta['data']);
}

/** Guarda un intento para auditoría y límite de intentos. */
function auth_registrar_intento(string $identificador, string $ip, bool $exito): void
{
    if (config('supabase_service_key') === '') {
        return;
    }

    $respuesta = sb_rest('POST', 'intentos_login', [], [
        'identificador' => substr($identificador, 0, 120),
        'ip'            => $ip,
        'exito'         => $exito,
    ], null, true);

    if ($respuesta['status'] >= 400) {
        error_log('portal: no se pudo registrar el intento: ' . http_mensaje($respuesta));
    }
}

/**
 * Borra intentos de más de 30 días. Se ejecuta de vez en cuando (1 % de los
 * accesos) para no convertir cada inicio de sesión en un DELETE.
 */
function auth_limpiar_intentos(): void
{
    if (config('supabase_service_key') === '' || random_int(1, 100) !== 1) {
        return;
    }

    $limite = gmdate('Y-m-d\TH:i:s\Z', time() - (30 * 86400));

    sb_rest(
        'DELETE',
        'intentos_login',
        ['creado_en' => 'lt.' . $limite],
        null,
        null,
        true,
        'return=minimal'
    );
}
