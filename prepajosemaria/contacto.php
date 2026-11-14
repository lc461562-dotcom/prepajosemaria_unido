<?php
declare(strict_types=1);

/**
 * Recibe el formulario «Apartar lugar» de contacto.html y guarda al aspirante
 * en Supabase por medio de la función registrar_aspirante().
 *
 * Usa la llave pública: el visitante no tiene permiso sobre ninguna tabla; la
 * función valida los datos, limita a 5 registros por hora por conexión y crea
 * de una vez la persona, su teléfono y el aspirante.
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
$paterno = campo('apellido_paterno', 80);
$materno = campo('apellido_materno', 80);
$telefono = preg_replace('/\D/', '', campo('telefono', 20)) ?? '';
$correo = strtolower(campo('correo', 120));
$nacimiento = campo('fecha_nacimiento', 10);
$ciclo = campo('ciclo', 9);
$grado = (int) campo('grado', 1);
$colegio = campo('colegio', 120);

$valido = $nombre !== '' && $paterno !== ''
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

$respuesta = supabase_consulta('POST', 'rpc/registrar_aspirante', [], ['p' => [
    'nombre'                   => $nombre,
    'apellido_paterno'         => $paterno,
    'apellido_materno'         => $materno,
    'telefono'                 => $telefono,
    'correo'                   => $correo,
    'fecha_nacimiento'         => $nacimiento,
    'ciclo'                    => $ciclo,
    'grado_interes'            => $grado,
    'colegio'                  => $colegio,
    'origen'                   => 'formulario_contacto',
    'acepta_privacidad'        => true,
    'aviso_privacidad_version' => '2026-11',   // cambiarla cuando se publique un aviso nuevo
    'ip'                       => filter_var($ip, FILTER_VALIDATE_IP) !== false ? $ip : null,
    'user_agent'               => mb_substr((string) ($_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 250),
]]);

if ($respuesta['status'] >= 200 && $respuesta['status'] < 300) {
    volver_a_contacto('enviado=1');
}

$codigo = is_array($respuesta['data'] ?? null) ? (string) ($respuesta['data']['code'] ?? '') : '';
if ($codigo === '54000') {
    volver_a_contacto('error=limite');
}
if ($codigo === '22023') {
    volver_a_contacto('error=datos');
}

error_log('portal: contacto.php: ' . http_mensaje($respuesta));
volver_a_contacto('error=servidor');
