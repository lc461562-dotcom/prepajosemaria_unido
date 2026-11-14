<?php
declare(strict_types=1);

/**
 * Cierre de sesión.
 * Solo por POST y con token CSRF: un enlace GET permitiría cerrar la sesión
 * de otra persona con una imagen o un enlace malicioso.
 */

require __DIR__ . '/app/bootstrap.php';

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST' || !csrf_valido()) {
    redirigir(acceso_usuario() !== null ? 'panel.php' : 'index.php');
}

acceso_cerrar();
redirigir('index.php');
