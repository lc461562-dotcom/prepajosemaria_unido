<?php
declare(strict_types=1);

/**
 * Diagnóstico de la conexión con Supabase.
 *
 * Abre http://localhost/.../portal/diagnostico.php y te dice, paso por paso,
 * qué está bien y qué falta (configuración, certificados SSL, llaves, tablas).
 * No muestra ninguna llave.
 *
 * SOLO funciona con APP_ENV=local y desde la propia computadora. En el hosting
 * responde 404: bórralo del servidor o déjalo, no hace nada ahí.
 */

require __DIR__ . '/app/bootstrap.php';

$local = in_array($_SERVER['REMOTE_ADDR'] ?? '', ['127.0.0.1', '::1'], true);
if (config('app_env') !== 'local' || !$local) {
    http_response_code(404);
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$problemas = 0;

function linea(string $estado, string $texto): void
{
    global $problemas;
    $marca = ['ok' => '[ OK ]', 'mal' => '[FALLA]', 'aviso' => '[ AVISO ]', 'info' => '[  ·   ]'][$estado];
    if ($estado === 'mal') {
        $problemas++;
    }
    echo $marca . ' ' . $texto . PHP_EOL;
}

echo "DIAGNÓSTICO DEL PORTAL" . PHP_EOL . str_repeat('=', 60) . PHP_EOL . PHP_EOL;

/* 1. PHP y extensiones */
echo "1. Servidor PHP" . PHP_EOL;
linea(version_compare(PHP_VERSION, '8.1.0', '>=') ? 'ok' : 'mal',
    'PHP ' . PHP_VERSION . ' (el portal necesita 8.1 o más)');
foreach (['curl', 'openssl', 'mbstring', 'json'] as $ext) {
    linea(extension_loaded($ext) ? 'ok' : 'mal', "Extensión $ext " . (extension_loaded($ext) ? 'activa' : 'NO activa: actívala en php.ini'));
}

/* 2. Archivo .env */
echo PHP_EOL . "2. Configuración (.env)" . PHP_EOL;
linea(config('env_encontrado') ? 'ok' : 'mal',
    config('env_encontrado')
        ? 'Archivo .env encontrado: ' . config('env_archivo')
        : 'NO se encontró ' . config('env_archivo') . ' → copia .env.example como .env');

$url = (string) config('supabase_url', '');
$anon = (string) config('supabase_anon_key', '');
$servicio = (string) config('supabase_service_key', '');

if ($url === '') {
    linea('mal', 'SUPABASE_URL está vacía.');
} elseif (!preg_match('#^https://[a-z0-9]{20}\.supabase\.co$#', $url)) {
    linea('mal', 'SUPABASE_URL no parece de Supabase (debe ser https://xxxxxxxxxxxxxxxxxxxx.supabase.co, sin /rest/v1/ al final). Valor: ' . $url);
} else {
    linea('ok', 'SUPABASE_URL: ' . $url);
}

if ($anon === '') {
    linea('mal', 'SUPABASE_ANON_KEY está vacía (Project Settings → API Keys → publishable).');
} elseif (str_starts_with($anon, 'sb_secret_')) {
    linea('mal', 'SUPABASE_ANON_KEY tiene una llave SECRETA. Ahí va la «publishable» (sb_publishable_…).');
} elseif (!str_starts_with($anon, 'sb_publishable_') && !str_starts_with($anon, 'eyJ')) {
    linea('mal', 'SUPABASE_ANON_KEY no tiene formato conocido (debe empezar con sb_publishable_ o eyJ).');
} else {
    linea('ok', 'SUPABASE_ANON_KEY con formato válido (' . strlen($anon) . ' caracteres).');
}

if ($servicio === '') {
    linea('aviso', 'SUPABASE_SERVICE_KEY vacía → los alumnos NO podrán entrar con matrícula (solo con correo) y no hay límite de intentos.');
} elseif (!str_starts_with($servicio, 'sb_secret_') && !str_starts_with($servicio, 'eyJ')) {
    linea('mal', 'SUPABASE_SERVICE_KEY no tiene formato conocido (debe empezar con sb_secret_ o eyJ).');
} elseif (str_starts_with($servicio, 'sb_publishable_')) {
    linea('mal', 'SUPABASE_SERVICE_KEY tiene la llave PÚBLICA. Ahí va la secreta (sb_secret_…).');
} else {
    linea('ok', 'SUPABASE_SERVICE_KEY configurada.');
}

if ($problemas > 0) {
    echo PHP_EOL . "Corrige lo anterior y vuelve a abrir esta página." . PHP_EOL;
    exit;
}

/* 3. Conexión y certificados */
echo PHP_EOL . "3. Conexión con Supabase (HTTPS)" . PHP_EOL;
$ca = (string) config('ca_bundle', '');
if ($ca !== '') {
    linea(is_file($ca) ? 'info' : 'mal', 'SSL_CA_BUNDLE: ' . $ca . (is_file($ca) ? '' : ' (el archivo NO existe)'));
}

$salud = http_json('GET', $url . '/auth/v1/health', ['apikey: ' . $anon, 'Accept: application/json']);

if ($salud['status'] === 0) {
    $detalle = (string) $salud['error'];
    linea('mal', 'No se pudo conectar: ' . $detalle);
    if (preg_match('/ssl|certificate|issuer/i', $detalle)) {
        echo "       → Es el problema típico de XAMPP en Windows: PHP no tiene certificados." . PHP_EOL;
        echo "         1) Descarga https://curl.se/ca/cacert.pem y guárdalo, por ejemplo, en" . PHP_EOL;
        echo "            C:\\xampp\\php\\extras\\ssl\\cacert.pem" . PHP_EOL;
        echo "         2) En el .env agrega:  SSL_CA_BUNDLE=C:\\xampp\\php\\extras\\ssl\\cacert.pem" . PHP_EOL;
        echo "         3) (alternativa) en php.ini: curl.cainfo y openssl.cafile con esa ruta; reinicia Apache." . PHP_EOL;
        echo "         NO desactives la verificación SSL." . PHP_EOL;
    } elseif (preg_match('/resolve/i', $detalle)) {
        echo "       → No encuentra el servidor: revisa tu internet y que SUPABASE_URL esté bien escrita." . PHP_EOL;
    }
    exit;
}
if ($salud['status'] === 200) {
    linea('ok', 'Supabase Auth responde (HTTP 200): el proyecto existe y la URL es correcta.');
} elseif (in_array($salud['status'], [401, 403], true)) {
    linea('mal', 'Supabase respondió ' . $salud['status'] . ': la llave SUPABASE_ANON_KEY no pertenece a ESTE proyecto (¿copiaste la llave de otro proyecto?).');
} else {
    linea('mal', 'Supabase respondió HTTP ' . $salud['status'] . ': ' . http_mensaje($salud));
}

/* 4. Tablas (con la llave pública; RLS devuelve [] sin sesión, y eso es lo correcto) */
echo PHP_EOL . "4. Base de datos instalada" . PHP_EOL;
foreach (['perfiles' => ['id', '0001-0002'], 'alumnos' => ['persona_id', '0001-0002'], 'aspirantes' => ['id', '0003/0006'], 'intentos_login' => ['id', '0005'], 'colonias' => ['id', '0010']] as $tabla => [$columna, $migracion]) {
    $r = sb_rest('GET', $tabla, ['select' => $columna, 'limit' => 1]);
    $codigo = is_array($r['data']) ? (string) ($r['data']['code'] ?? '') : '';

    if ($r['status'] === 200) {
        linea('ok', "Tabla $tabla existe (migración $migracion).");
    } elseif ($r['status'] === 404 || $codigo === 'PGRST205' || $codigo === '42P01') {
        linea($tabla === 'intentos_login' ? 'aviso' : 'mal', $tabla === 'colonias'
            ? 'La base no tiene la versión normalizada → ejecuta base-de-datos/01_esquema.sql (o, para conservar datos, base-de-datos/opcional/0010_conservar_datos.sql). Ver docs/instalacion.md.'
            : "Tabla $tabla NO existe en este proyecto → ejecuta base-de-datos/01_esquema.sql y 02_catalogos.sql en el SQL Editor (ver docs/instalacion.md).");
    } elseif ($r['status'] === 401 || $r['status'] === 403 || $codigo === '42501') {
        linea('ok', "Tabla $tabla existe y está protegida (sin sesión no se puede leer: es lo esperado).");
    } else {
        linea('aviso', "Tabla $tabla: HTTP " . $r['status'] . ' ' . http_mensaje($r));
    }
}

/* 5. Llave de servidor */
if ($servicio !== '') {
    echo PHP_EOL . "5. Llave de servidor" . PHP_EOL;
    $r = sb_rest('GET', 'perfiles', ['select' => 'id,rol,activo', 'limit' => 50], null, null, true);
    if ($r['status'] === 200 && is_array($r['data'])) {
        $total = count($r['data']);
        linea('ok', "La llave secreta funciona. Perfiles encontrados: $total" . ($total === 50 ? ' (o más)' : '') . '.');
        if ($total === 0) {
            linea('aviso', 'No hay ningún perfil: una cuenta de Authentication sin fila en «perfiles» NO puede entrar. Ver docs/instalacion.md, «Crear el primer administrador».');
        } else {
            $roles = array_count_values(array_map(static fn($p) => (string) ($p['rol'] ?? '?'), $r['data']));
            linea('info', 'Roles: ' . json_encode($roles, JSON_UNESCAPED_UNICODE));
        }
    } else {
        linea('mal', 'La llave secreta no funcionó (HTTP ' . $r['status'] . '): ' . http_mensaje($r));
    }
}

echo PHP_EOL . str_repeat('=', 60) . PHP_EOL;
echo $problemas === 0
    ? "Sin fallas. Si aun así no puedes entrar, lo que falta es la CUENTA: debe existir en" . PHP_EOL
      . "Authentication → Users del proyecto NUEVO y tener una fila en «perfiles»." . PHP_EOL
    : "Hay $problemas falla(s). Corrígelas en el orden en que aparecen." . PHP_EOL;
