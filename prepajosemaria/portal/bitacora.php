<?php
declare(strict_types=1);

/** Bitácora de acciones administrativas (últimos 200 movimientos). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['administrativo']);

$respuesta = supabase_consulta('GET', 'bitacora', [
    'select' => 'creado_en,correo_perfil,accion,tabla_afectada,id_registro_afectado,datos', 'order' => 'creado_en.desc', 'limit' => 200,
], null, $token);

$filas = '';
foreach (($respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : []) as $registro) {
    $cuando = (new DateTime((string) $registro['creado_en']))->setTimezone(new DateTimeZone('America/Mexico_City'))->format('d/m/Y H:i');
    $filas .= '<tr><td>' . escapar($cuando) . '</td><td>' . escapar($registro['correo_perfil'] ?? '—') . '</td>'
        . '<td>' . escapar($registro['accion']) . '</td><td>' . escapar($registro['tabla_afectada'] ?? '') . '</td>'
        . '<td>' . escapar(is_array($registro['datos'] ?? null) ? json_encode($registro['datos'], JSON_UNESCAPED_UNICODE) : '') . '</td></tr>';
}

$tabla = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Fecha</th><th>Quién</th><th>Acción</th><th>Tabla</th><th>Detalle</th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">Aún no hay movimientos.</p>';

portal_render('Bitácora', 'bitacora', '<div class="contenedor">' . tarjeta('Bitácora', $tabla) . '</div>');
