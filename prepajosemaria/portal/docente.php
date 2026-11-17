<?php
declare(strict_types=1);

/** Panel del docente: sus materias y grupos. */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['docente']);

$id_docente = (string) $usuario['id_persona'];
if (!es_uuid($id_docente)) {
    portal_render('Mis grupos', 'grupos', vista_aviso('Tu cuenta no está ligada a un expediente de docente. Pide apoyo en Control escolar.'));
}

$cargas = datos_cargas_docente($token, $id_docente);
$filas = '';

foreach ($cargas as $asignacion) {
    $grupo = is_array($asignacion['grupos'] ?? null) ? $asignacion['grupos'] : [];
    $materia = is_array($asignacion['materias'] ?? null) ? $asignacion['materias'] : [];
    $ciclo_escolar = is_array($grupo['ciclos_escolares'] ?? null) ? $grupo['ciclos_escolares'] : [];
    $activo = !empty($ciclo_escolar['activo']);
    $base = 'captura.php?a=' . rawurlencode((string) $asignacion['id_asignacion']);

    $acciones = $activo
        ? '<a class="boton-tabla" href="' . escapar($base . '&t=calificaciones') . '">Calificaciones</a> '
          . '<a class="boton-tabla" href="' . escapar($base . '&t=asistencia') . '">Asistencia</a>'
        : '<span class="panel-vacio">Ciclo cerrado</span>';

    $filas .= '<tr>'
        . '<td>' . escapar($materia['nombre'] ?? '—') . '</td>'
        . '<td>' . escapar(trim(($grupo['semestre'] ?? '') . '° ' . ($grupo['nombre'] ?? ''))) . '</td>'
        . '<td>' . escapar($grupo['turno'] ?? '') . '</td>'
        . '<td>' . escapar($ciclo_escolar['nombre'] ?? '') . '</td>'
        . '<td class="acciones">' . $acciones . '</td></tr>';
}

$tabla = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Materia</th><th>Grupo</th><th>Turno</th><th>Ciclo</th><th>Captura</th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">Aún no tienes materias asignadas. Control escolar las asigna en «Grupos y materias».</p>';

$total_grupos = count(array_unique(array_map(static fn($asignacion) => (string) ($asignacion['grupos']['id_grupo'] ?? ''), $cargas)));
$total_materias = count(array_unique(array_map(static fn($asignacion) => (string) ($asignacion['materias']['nombre'] ?? ''), $cargas)));
$nombre_ciclo = (string) ($cargas[0]['grupos']['ciclos_escolares']['nombre'] ?? '—');

$resumen = '<section class="resumen-saludo"><div><h2>¡Hola, ' . escapar((string) ($usuario['nombre'] ?? '')) . '!</h2><p>Panel de docente · Ciclo escolar ' . escapar($nombre_ciclo) . '</p></div>'
    . '<span class="resumen-circulo">' . escapar((string) $total_grupos) . '</span></section>'
    . '<div class="resumen-cifras">'
    . '<article class="resumen-cifra"><span>Grupos asignados</span><strong>' . $total_grupos . '</strong></article>'
    . '<article class="resumen-cifra"><span>Materias</span><strong>' . $total_materias . '</strong></article>'
    . '<article class="resumen-cifra"><span>Ciclo escolar</span><strong class="resumen-cifra-texto">' . escapar($nombre_ciclo) . '</strong></article></div>';

portal_render('Mis grupos', 'grupos', $resumen . tarjeta('Mi carga académica', $tabla));
