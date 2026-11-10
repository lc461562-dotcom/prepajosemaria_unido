<?php
declare(strict_types=1);

/** Panel del docente: sus materias y grupos. */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['docente']);

$persona = (string) $usuario['persona_id'];
if (!es_uuid($persona)) {
    portal_render('Mis grupos', 'grupos', vista_aviso('Tu cuenta no está ligada a un expediente de docente. Pide apoyo en Control escolar.'));
}

$cargas = datos_cargas_docente($token, $persona);
$filas = '';

foreach ($cargas as $a) {
    $g = is_array($a['grupos'] ?? null) ? $a['grupos'] : [];
    $m = is_array($a['materias'] ?? null) ? $a['materias'] : [];
    $c = is_array($g['ciclos_escolares'] ?? null) ? $g['ciclos_escolares'] : [];
    $activo = !empty($c['activo']);
    $base = 'captura.php?a=' . rawurlencode((string) $a['id']);

    $acciones = $activo
        ? '<a class="boton-tabla" href="' . e($base . '&t=calificaciones') . '">Calificaciones</a> '
          . '<a class="boton-tabla" href="' . e($base . '&t=asistencia') . '">Asistencia</a>'
        : '<span class="panel-vacio">Ciclo cerrado</span>';

    $filas .= '<tr>'
        . '<td>' . e($m['nombre'] ?? '—') . '</td>'
        . '<td>' . e(trim(($g['semestre'] ?? '') . '° ' . ($g['nombre'] ?? ''))) . '</td>'
        . '<td>' . e($g['turno'] ?? '') . '</td>'
        . '<td>' . e($c['nombre'] ?? '') . '</td>'
        . '<td class="acciones">' . $acciones . '</td></tr>';
}

$tabla = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Materia</th><th>Grupo</th><th>Turno</th><th>Ciclo</th><th>Captura</th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">Aún no tienes materias asignadas. Control escolar las asigna en «Grupos y materias».</p>';

$grupos_n = count(array_unique(array_map(static fn($a) => (string) ($a['grupos']['id'] ?? ''), $cargas)));
$materias_n = count(array_unique(array_map(static fn($a) => (string) ($a['materias']['nombre'] ?? ''), $cargas)));
$ciclo_n = (string) ($cargas[0]['grupos']['ciclos_escolares']['nombre'] ?? '—');

$resumen = '<section class="demo-saludo"><div><h2>¡Hola, ' . e((string) ($usuario['nombre'] ?? '')) . '!</h2><p>Panel de docente · Ciclo escolar ' . e($ciclo_n) . '</p></div>'
    . '<span class="demo-circulo">' . e((string) $grupos_n) . '</span></section>'
    . '<div class="demo-metricas">'
    . '<article class="demo-metrica"><span>Grupos asignados</span><strong>' . $grupos_n . '</strong></article>'
    . '<article class="demo-metrica"><span>Materias</span><strong>' . $materias_n . '</strong></article>'
    . '<article class="demo-metrica"><span>Ciclo escolar</span><strong class="demo-metrica-periodo">' . e($ciclo_n) . '</strong></article></div>';

portal_render('Mis grupos', 'grupos', $resumen . tarjeta('Mi carga académica', $tabla));
