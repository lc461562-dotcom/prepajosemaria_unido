<?php
declare(strict_types=1);

/**
 * Acceso al Control escolar.
 *
 * Acepta matrícula o correo en el mismo campo. La contraseña la valida
 * Supabase Auth; aquí nunca se guarda ni se compara.
 */

require __DIR__ . '/app/bootstrap.php';

// Si ya hay sesión, no tiene caso pedir la contraseña otra vez.
if (acceso_usuario() !== null) {
    redirigir('panel.php');
}

$error = '';
$identificador = '';

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'POST') {
    if (!csrf_valido()) {
        $error = 'La sesión expiró. Vuelve a intentarlo.';
    } else {
        $identificador = (string) ($_POST['identificador'] ?? '');
        $clave = (string) ($_POST['clave'] ?? '');

        $resultado = acceso_intentar($identificador, $clave);

        if ($resultado['ok']) {
            redirigir('panel.php');
        }

        $error = (string) ($resultado['error'] ?? 'No se pudo iniciar sesión.');
    }
}

$titulo = 'Acceso a Control escolar';

ob_start();
require __DIR__ . '/app/views/login.php';
$contenido = ob_get_clean();

require __DIR__ . '/app/views/layout.php';
