<?php
declare(strict_types=1);

/** Cambio de contraseña de la cuenta en sesión (cualquier rol). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio();

if (portal_validar_post()) {
    $actual = (string) ($_POST['actual'] ?? '');
    $nueva = (string) ($_POST['nueva'] ?? '');
    $repetir = (string) ($_POST['repetir'] ?? '');
    $error = null;

    if ($actual === '' || $nueva === '') {
        $error = 'Completa todos los campos.';
    } elseif ($nueva !== $repetir) {
        $error = 'La contraseña nueva y su confirmación no coinciden.';
    } elseif (mb_strlen($nueva) < 8 || !preg_match('/\pL/u', $nueva) || !preg_match('/\d/', $nueva)) {
        $error = 'La contraseña nueva debe tener al menos 8 caracteres, con letras y números.';
    } elseif ($nueva === $actual) {
        $error = 'La contraseña nueva debe ser distinta a la actual.';
    } else {
        // Comprueba la actual (evita que alguien con la sesión abierta la cambie).
        $verificacion = supabase_iniciar_sesion((string) $usuario['email'], $actual);
        if (!$verificacion['ok']) {
            $error = 'La contraseña actual no es correcta.';
        } else {
            $respuesta = http_json('PUT', supabase_direccion('/auth/v1/user'), [
                'apikey: ' . config('supabase_anon_key'),
                'Authorization: Bearer ' . $token,
                'Content-Type: application/json',
            ], ['password' => $nueva]);

            if ($respuesta['status'] !== 200) {
                error_log('portal: cambio de contraseña: ' . http_mensaje($respuesta));
                $error = 'No se pudo cambiar la contraseña. ' . traducir_error_auth(http_mensaje($respuesta));
            } else {
                supabase_consulta('PATCH', 'perfiles', ['id_perfil' => 'eq.' . $usuario['id_perfil']],
                    ['debe_cambiar_contrasena' => false], $token, false, 'return=minimal');
                unset($_SESSION['perfil'], $_SESSION['perfil_en']);
                flash('ok', 'Contraseña actualizada.');
                redirigir('panel.php');
            }
        }
    }

    flash('error', (string) $error);
    redirigir('clave.php');
}

$obligatorio = !empty($usuario['cambiar_clave']);
$aviso = $obligatorio
    ? '<p class="aviso aviso-info">Tu contraseña es temporal. Elige una nueva para continuar.</p>'
    : '';

$formulario = $aviso . '<form method="post" action="clave.php" class="formulario-portal" autocomplete="off">'
    . csrf_campo()
    . '<label for="actual">Contraseña actual</label>'
    . '<input type="password" id="actual" name="actual" required autocomplete="current-password">'
    . '<label for="nueva">Contraseña nueva</label>'
    . '<input type="password" id="nueva" name="nueva" required minlength="8" autocomplete="new-password">'
    . '<p class="ayuda-campo">Mínimo 8 caracteres, con letras y números.</p>'
    . '<label for="repetir">Repite la contraseña nueva</label>'
    . '<input type="password" id="repetir" name="repetir" required minlength="8" autocomplete="new-password">'
    . '<button type="submit" class="boton">Cambiar contraseña</button>'
    . '</form>';

portal_render('Cambiar contraseña', 'clave', '<div class="contenedor">' . tarjeta('Cambio de contraseña', $formulario, 'tarjeta-angosta') . '</div>',
    $obligatorio ? ['clave' => ['Cambiar contraseña', 'clave.php']] : null);
