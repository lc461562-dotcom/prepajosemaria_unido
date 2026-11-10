<?php
declare(strict_types=1);

/** Restablece la contraseña de una cuenta (alumno o docente) a una temporal. Solo POST. */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';
require __DIR__ . '/app/altas.php';

[$usuario, $token] = portal_inicio(['administrativo']);

$volver = campo('volver', 60);
$volver = in_array($volver, ['docentes.php'], true) || preg_match('/^panel\.php\?alumno=[0-9a-f-]{36}$/i', $volver) ? $volver : 'panel.php';

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST' || !csrf_valido()) {
    flash('error', 'La página caducó. Intenta de nuevo.');
    redirigir($volver);
}

$persona = campo('persona', 40);
if (!es_uuid($persona) || !servicio_listo()) {
    flash('error', 'No se pudo restablecer la contraseña.');
    redirigir($volver);
}

$r = srv('GET', 'perfiles', ['select' => 'id,rol', 'persona_id' => 'eq.' . $persona, 'limit' => 1]);
$perfil = srv_ok($r) && !empty($r['data'][0]) ? $r['data'][0] : null;

if ($perfil === null) {
    flash('error', 'Esa persona no tiene cuenta de acceso.');
    redirigir($volver);
}
if (in_array($perfil['rol'], ['admin', 'control_escolar'], true) && (string) $usuario['rol'] !== 'admin') {
    flash('error', 'Solo un administrador puede restablecer esa cuenta.');
    redirigir($volver);
}

$clave = clave_temporal();
if (!auth_admin_clave((string) $perfil['id'], $clave)) {
    flash('error', 'No se pudo cambiar la contraseña en Supabase.');
    redirigir($volver);
}

srv('PATCH', 'perfiles', ['id' => 'eq.' . $perfil['id']], ['debe_cambiar_password' => true], 'return=minimal');
bitacora_registrar($usuario, 'restablecer_clave', 'perfiles', (string) $perfil['id']);

header('Cache-Control: no-store');
portal_render('Contraseña restablecida', 'alumnos', '<div class="contenedor"><div class="credenciales"><h3>Contraseña restablecida</h3>'
    . '<p>Contraseña temporal: <strong><code>' . e($clave) . '</code></strong></p>'
    . '<p>Solo se muestra ahora. La persona deberá cambiarla al entrar.</p>'
    . '<p><a class="boton-tabla" href="' . e($volver) . '">Volver</a></p></div></div>');
