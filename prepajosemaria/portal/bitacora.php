<?php
declare(strict_types=1);

/** Bitácora de acciones administrativas (últimos 200 movimientos). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['administrativo']);

$r = sb_rest('GET', 'bitacora', [
    'select' => 'creado_en,actor_correo,accion,tabla,registro_id,datos', 'order' => 'creado_en.desc', 'limit' => 200,
], null, $token);

$filas = '';
foreach (($r['status'] === 200 && is_array($r['data']) ? $r['data'] : []) as $b) {
    $cuando = (new DateTime((string) $b['creado_en']))->setTimezone(new DateTimeZone('America/Mexico_City'))->format('d/m/Y H:i');
    $filas .= '<tr><td>' . e($cuando) . '</td><td>' . e($b['actor_correo'] ?? '—') . '</td>'
        . '<td>' . e($b['accion']) . '</td><td>' . e($b['tabla'] ?? '') . '</td>'
        . '<td>' . e(is_array($b['datos'] ?? null) ? json_encode($b['datos'], JSON_UNESCAPED_UNICODE) : '') . '</td></tr>';
}

$tabla = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Fecha</th><th>Quién</th><th>Acción</th><th>Tabla</th><th>Detalle</th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">Aún no hay movimientos.</p>';

portal_render('Bitácora', 'bitacora', '<div class="contenedor">' . tarjeta('Bitácora', $tabla) . '</div>');
