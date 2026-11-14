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

$id_persona = campo('id_persona', 40);
if (!es_uuid($id_persona) || !servicio_listo()) {
    flash('error', 'No se pudo restablecer la contraseña.');
    redirigir($volver);
}

$respuesta = supabase_consulta_servidor('GET', 'perfiles', ['select' => 'id_perfil,rol', 'id_persona' => 'eq.' . $id_persona, 'limit' => 1]);
$perfil = respuesta_exitosa($respuesta) && !empty($respuesta['data'][0]) ? $respuesta['data'][0] : null;

if ($perfil === null) {
    flash('error', 'Esa persona no tiene cuenta de acceso.');
    redirigir($volver);
}
if (in_array($perfil['rol'], ['admin', 'control_escolar'], true) && (string) $usuario['rol'] !== 'admin') {
    flash('error', 'Solo un administrador puede restablecer esa cuenta.');
    redirigir($volver);
}

$clave = clave_temporal();
if (!cambiar_contrasena_cuenta((string) $perfil['id_perfil'], $clave)) {
    flash('error', 'No se pudo cambiar la contraseña en Supabase.');
    redirigir($volver);
}

supabase_consulta_servidor('PATCH', 'perfiles', ['id_perfil' => 'eq.' . $perfil['id_perfil']], ['debe_cambiar_contrasena' => true], 'return=minimal');
bitacora_registrar($usuario, 'restablecer_clave', 'perfiles', (string) $perfil['id_perfil']);

header('Cache-Control: no-store');
portal_render('Contraseña restablecida', 'alumnos', '<div class="contenedor"><div class="credenciales"><h3>Contraseña restablecida</h3>'
    . '<p>Contraseña temporal: <strong><code>' . escapar($clave) . '</code></strong></p>'
    . '<p>Solo se muestra ahora. La persona deberá cambiarla al entrar.</p>'
    . '<p><a class="boton-tabla" href="' . escapar($volver) . '">Volver</a></p></div></div>');
