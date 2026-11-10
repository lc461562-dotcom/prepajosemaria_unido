<?php
declare(strict_types=1);

/**
 * Recibe el formulario «Apartar lugar» de contacto.html y guarda al aspirante
 * en Supabase (tabla `aspirantes`).
 *
 * Usa la llave pública: la política de seguridad de la tabla solo permite
 * INSERTAR registros nuevos con estado «nuevo» y sin datos internos.
 * La llave secreta (si está configurada) solo se usa para limitar abusos.
 */

require __DIR__ . '/portal/app/bootstrap.php';

function volver_a_contacto(string $parametro): never
{
    header('Location: contacto.html?' . $parametro . '#apartar-lugar', true, 303);
    exit;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    volver_a_contacto('x=1');
}

// El formulario debe venir de este mismo sitio.
$origen = (string) ($_SERVER['HTTP_ORIGIN'] ?? '');
if ($origen !== '' && parse_url($origen, PHP_URL_HOST) !== parse_url('http://' . ($_SERVER['HTTP_HOST'] ?? ''), PHP_URL_HOST)) {
    http_response_code(403);
    exit;
}

// Campo trampa: un robot lo llena; fingimos éxito sin guardar nada.
if (campo('sitio_web', 50) !== '') {
    volver_a_contacto('enviado=1');
}

$nombre = campo('nombre', 80);
$apellidos = campo('apellidos', 80);
$telefono = preg_replace('/\D/', '', campo('telefono', 20)) ?? '';
$correo = strtolower(campo('correo', 120));
$nacimiento = campo('fecha_nacimiento', 10);
$ciclo = campo('ciclo', 9);
$grado = (int) campo('grado', 1);
$colegio = campo('colegio', 120);

$valido = $nombre !== '' && $apellidos !== ''
    && preg_match('/^\d{10}$/', $telefono)
    && filter_var($correo, FILTER_VALIDATE_EMAIL)
    && fecha_valida($nacimiento) && $nacimiento <= date('Y-m-d') && $nacimiento >= '1990-01-01'
    && preg_match('/^\d{4}-\d{4}$/', $ciclo)
    && $grado >= 1 && $grado <= 3
    && $colegio !== ''
    && campo('privacidad', 1) === '1';

if (!$valido) {
    volver_a_contacto('error=datos');
}

$ip = (string) ($_SERVER['REMOTE_ADDR'] ?? '');
$ip_valida = filter_var($ip, FILTER_VALIDATE_IP) !== false;

// Límite por conexión: 5 registros por hora (solo si hay llave de servidor).
if ($ip_valida && (string) config('supabase_service_key', '') !== '') {
    $desde = gmdate('c', time() - 3600);
    $r = sb_rest('GET', 'aspirantes', [
        'select' => 'id', 'ip' => 'eq.' . $ip, 'creado_en' => 'gte.' . $desde, 'limit' => 5,
    ], null, null, true);
    if ($r['status'] === 200 && is_array($r['data']) && count($r['data']) >= 5) {
        volver_a_contacto('error=limite');
    }
}

$fila = [
    'nombre'            => $nombre,
    'apellidos'         => $apellidos,
    'telefono'          => $telefono,
    'correo'            => $correo,
    'fecha_nacimiento'  => $nacimiento,
    'ciclo_interes'     => $ciclo,
    'grado_interes'     => $grado,
    'colegio'           => $colegio,
    'origen'            => 'contacto',
    'estado'            => 'nuevo',
    'acepta_privacidad' => true,
    'acepta_privacidad_en' => gmdate('c'),
    'user_agent'        => mb_substr((string) ($_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 250),
];
if ($ip_valida) {
    $fila['ip'] = $ip;
}

// return=minimal: la llave pública puede insertar, pero no leer lo insertado.
$r = sb_rest('POST', 'aspirantes', [], [$fila], null, false, 'return=minimal');

if ($r['status'] >= 200 && $r['status'] < 300) {
    volver_a_contacto('enviado=1');
}

error_log('portal: contacto.php: ' . http_mensaje($r));
volver_a_contacto('error=servidor');
