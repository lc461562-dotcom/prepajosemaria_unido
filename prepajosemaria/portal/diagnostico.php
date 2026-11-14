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
foreach (['curl', 'openssl', 'mbstring', 'json'] as $extension) {
    linea(extension_loaded($extension) ? 'ok' : 'mal', "Extensión $extension " . (extension_loaded($extension) ? 'activa' : 'NO activa: actívala en php.ini'));
}

/* 2. Archivo .env */
echo PHP_EOL . "2. Configuración (.env)" . PHP_EOL;
linea(config('env_encontrado') ? 'ok' : 'mal',
    config('env_encontrado')
        ? 'Archivo .env encontrado: ' . config('env_archivo')
        : 'NO se encontró ' . config('env_archivo') . ' → copia .env.example como .env');

$url = (string) config('supabase_url', '');
$llave_publica = (string) config('supabase_anon_key', '');
$servicio = (string) config('supabase_service_key', '');

if ($url === '') {
    linea('mal', 'SUPABASE_URL está vacía.');
} elseif (!preg_match('#^https://[a-z0-9]{20}\.supabase\.co$#', $url)) {
    linea('mal', 'SUPABASE_URL no parece de Supabase (debe ser https://xxxxxxxxxxxxxxxxxxxx.supabase.co, sin /rest/v1/ al final). Valor: ' . $url);
} else {
    linea('ok', 'SUPABASE_URL: ' . $url);
}

if ($llave_publica === '') {
    linea('mal', 'SUPABASE_ANON_KEY está vacía (Project Settings → API Keys → publishable).');
} elseif (str_starts_with($llave_publica, 'sb_secret_')) {
    linea('mal', 'SUPABASE_ANON_KEY tiene una llave SECRETA. Ahí va la «publishable» (sb_publishable_…).');
} elseif (!str_starts_with($llave_publica, 'sb_publishable_') && !str_starts_with($llave_publica, 'eyJ')) {
    linea('mal', 'SUPABASE_ANON_KEY no tiene formato conocido (debe empezar con sb_publishable_ o eyJ).');
} else {
    linea('ok', 'SUPABASE_ANON_KEY con formato válido (' . strlen($llave_publica) . ' caracteres).');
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
$certificados = (string) config('ca_bundle', '');
if ($certificados !== '') {
    linea(is_file($certificados) ? 'info' : 'mal', 'SSL_CA_BUNDLE: ' . $certificados . (is_file($certificados) ? '' : ' (el archivo NO existe)'));
}

$salud = http_json('GET', $url . '/auth/v1/health', ['apikey: ' . $llave_publica, 'Accept: application/json']);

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
// Cada tabla con su llave primaria: si la columna no existe, la base es de una versión anterior.
$tablas_clave = [
    'perfiles' => 'id_perfil', 'alumnos' => 'id_alumno', 'aspirantes' => 'id_aspirante',
    'seguimientos_aspirante' => 'id_seguimiento', 'intentos_inicio_sesion' => 'id_intento', 'colonias' => 'id_colonia',
];
foreach ($tablas_clave as $tabla => $columna) {
    $respuesta = supabase_consulta('GET', $tabla, ['select' => $columna, 'limit' => 1]);
    $codigo = is_array($respuesta['data']) ? (string) ($respuesta['data']['code'] ?? '') : '';

    if ($respuesta['status'] === 200) {
        linea('ok', "Tabla $tabla existe.");
    } elseif ($respuesta['status'] === 404 || $codigo === 'PGRST205' || $codigo === '42P01') {
        linea('mal', "Tabla $tabla NO existe en este proyecto → ejecuta base-de-datos/01_tablas.sql, 02_seguridad_y_funciones.sql y 03_catalogos.sql en el SQL Editor (ver docs/instalacion.md).");
    } elseif ($codigo === '42703' || $codigo === 'PGRST204') {
        linea('mal', "La tabla $tabla no tiene la columna $columna: la base es de una versión anterior (nombres viejos). "
            . 'Vuelve a ejecutar base-de-datos/01_tablas.sql, 02_seguridad_y_funciones.sql y 03_catalogos.sql (ver docs/instalacion.md).');
    } elseif ($respuesta['status'] === 401 || $respuesta['status'] === 403 || $codigo === '42501') {
        linea('ok', "Tabla $tabla existe y está protegida (sin sesión no se puede leer: es lo esperado).");
    } else {
        linea('aviso', "Tabla $tabla: HTTP " . $respuesta['status'] . ' ' . http_mensaje($respuesta));
    }
}

/* 5. Llave de servidor */
if ($servicio !== '') {
    echo PHP_EOL . "5. Llave de servidor" . PHP_EOL;
    $respuesta = supabase_consulta('GET', 'perfiles', ['select' => 'id_perfil,rol,activo', 'limit' => 50], null, null, true);
    if ($respuesta['status'] === 200 && is_array($respuesta['data'])) {
        $total = count($respuesta['data']);
        linea('ok', "La llave secreta funciona. Perfiles encontrados: $total" . ($total === 50 ? ' (o más)' : '') . '.');
        if ($total === 0) {
            linea('aviso', 'No hay ningún perfil: una cuenta de Authentication sin fila en «perfiles» NO puede entrar. Ver docs/instalacion.md, «Crear el primer administrador».');
        } else {
            $roles = array_count_values(array_map(static fn($perfil) => (string) ($perfil['rol'] ?? '?'), $respuesta['data']));
            linea('info', 'Roles: ' . json_encode($roles, JSON_UNESCAPED_UNICODE));
        }
    } else {
        linea('mal', 'La llave secreta no funcionó (HTTP ' . $respuesta['status'] . '): ' . http_mensaje($respuesta));
    }
}

echo PHP_EOL . str_repeat('=', 60) . PHP_EOL;
echo $problemas === 0
    ? "Sin fallas. Si aun así no puedes entrar, lo que falta es la CUENTA: debe existir en" . PHP_EOL
      . "Authentication → Users del proyecto NUEVO y tener una fila en «perfiles»." . PHP_EOL
    : "Hay $problemas falla(s). Corrígelas en el orden en que aparecen." . PHP_EOL;
