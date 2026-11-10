<?php
declare(strict_types=1);

/**
 * Vistas HTML del portal.
 *
 * Reciben datos ya consultados y devuelven cadenas. Todo texto que viene de
 * la base se escapa con e().
 */

function vista_lista_alumnos(array $datos, string $busqueda, string $base = 'panel.php'): string
{
    $filas = $datos['filas'];
    $total = $datos['total'];
    $pagina = $datos['pagina'];
    $paginas = $datos['paginas'];
    $porPagina = $datos['por_pagina'];

    $desde = $total === 0 ? 0 : (($pagina - 1) * $porPagina) + 1;
    $hasta = min($total, $pagina * $porPagina);

    $cuerpo = '';
    foreach ($filas as $alumno) {
        $url = $base . '?' . http_build_query([
            'alumno' => $alumno['id'],
            'q'      => $busqueda,
            'pagina' => $pagina,
        ]);
        $cuerpo .= '<tr>'
            . '<td>' . e($alumno['matricula']) . '</td>'
            . '<td>' . e(trim(($alumno['apellidos'] ?? '') . ', ' . ($alumno['nombre'] ?? ''), ', ')) . '</td>'
            . '<td>' . e(trim(($alumno['semestre'] ?? '') . '° ' . ($alumno['grupo'] ?? ''))) . '</td>'
            . '<td>' . e($alumno['turno'] ?? '') . '</td>'
            . '<td>' . e($alumno['ciclo'] ?? '') . '</td>'
            . '<td><a class="boton-tabla" href="' . e($url) . '">Ver</a></td>'
            . '</tr>';
    }

    if ($cuerpo === '') {
        $mensaje = $busqueda !== ''
            ? 'Ningún alumno coincide con la búsqueda.'
            : 'Todavía no hay alumnos registrados.';
        $cuerpo = '<tr><td colspan="6" class="panel-vacio">' . e($mensaje) . '</td></tr>';
    }

    $anterior = '';
    if ($pagina > 1) {
        $anterior = '<a class="boton-tabla" href="' . e($base . '?' . http_build_query([
            'q' => $busqueda, 'pagina' => $pagina - 1,
        ])) . '">← Anterior</a>';
    }

    $siguiente = '';
    if ($pagina < $paginas) {
        $siguiente = '<a class="boton-tabla" href="' . e($base . '?' . http_build_query([
            'q' => $busqueda, 'pagina' => $pagina + 1,
        ])) . '">Siguiente →</a>';
    }

    $limpiar = $busqueda !== ''
        ? ' · <a href="' . e($base) . '">Limpiar búsqueda</a>'
        : '';

    return '<div class="contenedor">'
        . '<section class="panel-tarjeta">'
        . '<h2>Alumnos</h2>'
        . '<form method="get" action="' . e($base) . '" class="panel-buscador" role="search">'
        . '<input type="search" name="q" value="' . e($busqueda) . '" '
        . 'placeholder="Buscar por nombre o matrícula" aria-label="Buscar alumno">'
        . '<button type="submit" class="boton-tabla">Buscar</button>'
        . '<span class="panel-conteo">' . (int) $desde . '–' . (int) $hasta . ' de ' . (int) $total . '</span>'
        . '</form>'
        . ($limpiar !== '' ? '<p class="panel-ayuda">' . $limpiar . '</p>' : '')
        . '<div class="tabla-scroll"><table class="tabla-panel">'
        . '<thead><tr><th>Matrícula</th><th>Alumno</th><th>Grupo</th><th>Turno</th><th>Ciclo</th><th></th></tr></thead>'
        . '<tbody>' . $cuerpo . '</tbody></table></div>'
        . '<div class="panel-paginacion">' . $anterior
        . '<span class="panel-conteo">Página ' . (int) $pagina . ' de ' . (int) $paginas . '</span>'
        . $siguiente . '</div>'
        . '</section></div>';
}

function vista_ficha_completa(
    array $ficha,
    array $horario,
    array $boleta,
    array $asistencia,
    ?string $volverUrl = null
): string {
    $volver = $volverUrl !== null
        ? '<a class="boton-volver" href="' . e($volverUrl) . '">← Volver a la lista</a>'
        : '';

    return $volver
        . vista_ficha($ficha)
        . vista_horario($horario)
        . vista_boleta($boleta)
        . vista_asistencia($asistencia);
}

function vista_ficha(array $f): string
{
    $nombre = trim(($f['nombre'] ?? '') . ' ' . ($f['apellidos'] ?? ''));
    $tutor = trim((string) ($f['tutor_nombre'] ?? ''));
    if ($tutor !== '') {
        $tutor .= ' ' . trim((string) ($f['tutor_apellidos'] ?? ''));
        if (!empty($f['tutor_telefono'])) {
            $tutor .= ' · ' . $f['tutor_telefono'];
        }
    }

    $semestre = !empty($f['semestre'])
        ? $f['semestre'] . '° ' . ($f['grupo'] ?? '')
        : '—';

    return '<section class="panel-tarjeta panel-ficha">'
        . '<h2>' . e($nombre) . '</h2>'
        . '<dl class="ficha-datos">'
        . dato('Matrícula', $f['matricula'] ?? '')
        . dato('Ciclo', $f['ciclo'] ?? '')
        . dato('Semestre y grupo', $semestre)
        . dato('Turno', $f['turno'] ?? '')
        . dato('Aula', $f['aula'] ?? '')
        . dato('Estado', $f['estado'] ?? '')
        . dato('Correo', $f['correo'] ?? '')
        . dato('Teléfono', $f['telefono'] ?? '')
        . dato('Domicilio', $f['direccion'] ?? '')
        . dato('Fecha de nacimiento', fecha_mx($f['fecha_nacimiento'] ?? null))
        . dato('Tutor', $tutor)
        . '</dl>'
        . '</section>';
}

function dato(string $etiqueta, $valor): string
{
    $texto = trim((string) ($valor ?? ''));
    return '<div><dt>' . e($etiqueta) . '</dt><dd>' . e($texto !== '' ? $texto : '—') . '</dd></div>';
}

function vista_horario(array $filas): string
{
    $dias = [1 => 'Lunes', 2 => 'Martes', 3 => 'Miércoles', 4 => 'Jueves', 5 => 'Viernes'];

    $cuerpo = '';
    foreach ($filas as $h) {
        $cuerpo .= '<tr>'
            . '<td>' . e($dias[(int) ($h['dia'] ?? 0)] ?? ($h['dia'] ?? '')) . '</td>'
            . '<td>' . e(hora_corta($h['hora_inicio'] ?? '')) . ' – ' . e(hora_corta($h['hora_fin'] ?? '')) . '</td>'
            . '<td>' . e($h['materia'] ?? '') . '</td>'
            . '<td>' . e($h['docente'] ?? '—') . '</td>'
            . '<td>' . e($h['aula'] ?? '—') . '</td>'
            . '</tr>';
    }

    return '<section class="panel-tarjeta"><h2>Horario</h2>'
        . ($cuerpo !== ''
            ? '<div class="tabla-scroll"><table class="tabla-panel">'
                . '<thead><tr><th>Día</th><th>Hora</th><th>Materia</th><th>Docente</th><th>Aula</th></tr></thead>'
                . '<tbody>' . $cuerpo . '</tbody></table></div>'
            : '<p class="panel-vacio">Sin horario registrado.</p>')
        . '</section>';
}

function vista_boleta(array $filas): string
{
    if ($filas === []) {
        return '<section class="panel-tarjeta"><h2>Calificaciones</h2>'
            . '<p class="panel-vacio">Sin calificaciones registradas.</p></section>';
    }

    $periodos = [];
    foreach ($filas as $fila) {
        $periodo = (string) ($fila['periodo'] ?? '');
        $periodos[$periodo][] = $fila;
    }

    $bloques = '';
    foreach ($periodos as $periodo => $materias) {
        $suma = 0.0;
        $contador = 0;
        $cuerpo = '';

        foreach ($materias as $m) {
            if (isset($m['valor']) && is_numeric($m['valor'])) {
                $suma += (float) $m['valor'];
                $contador++;
            }
            $cuerpo .= '<tr>'
                . '<td>' . e($m['materia'] ?? '') . '</td>'
                . '<td>' . e($m['docente'] ?? '—') . '</td>'
                . '<td class="celda-nota">' . e(calificacion($m['valor'] ?? null)) . '</td>'
                . '</tr>';
        }

        $promedio = $contador > 0 ? number_format($suma / $contador, 1, '.', '') : '—';

        $bloques .= '<h3 class="titulo-periodo">' . e($periodo)
            . '<span>Promedio ' . e($promedio) . '</span></h3>'
            . '<div class="tabla-scroll"><table class="tabla-panel">'
            . '<thead><tr><th>Materia</th><th>Docente</th><th>Calificación</th></tr></thead>'
            . '<tbody>' . $cuerpo . '</tbody></table></div>';
    }

    return '<section class="panel-tarjeta"><h2>Calificaciones</h2>' . $bloques . '</section>';
}

function vista_asistencia(array $filas): string
{
    $cuerpo = '';
    foreach ($filas as $a) {
        $total = (int) ($a['total_clases'] ?? 0);
        $presentes = (int) ($a['presentes'] ?? 0);
        $porcentaje = $total > 0 ? (int) round(($presentes / $total) * 100) : 0;

        $cuerpo .= '<tr>'
            . '<td>' . e($a['materia'] ?? '') . '</td>'
            . '<td class="celda-nota">' . $presentes . '</td>'
            . '<td class="celda-nota">' . (int) ($a['faltas'] ?? 0) . '</td>'
            . '<td class="celda-nota">' . (int) ($a['retardos'] ?? 0) . '</td>'
            . '<td class="celda-nota">' . (int) ($a['justificadas'] ?? 0) . '</td>'
            . '<td class="celda-nota">' . $total . '</td>'
            . '<td class="celda-nota">' . $porcentaje . ' %</td>'
            . '</tr>';
    }

    return '<section class="panel-tarjeta"><h2>Asistencias</h2>'
        . ($cuerpo !== ''
            ? '<div class="tabla-scroll"><table class="tabla-panel">'
                . '<thead><tr><th>Materia</th><th>Presentes</th><th>Faltas</th><th>Retardos</th>'
                . '<th>Justificadas</th><th>Total</th><th>Asistencia</th></tr></thead>'
                . '<tbody>' . $cuerpo . '</tbody></table></div>'
            : '<p class="panel-vacio">Sin asistencias registradas.</p>')
        . '</section>';
}

function vista_docente(array $asignaciones): string
{
    $cuerpo = '';
    foreach ($asignaciones as $a) {
        $grupo = is_array($a['grupos'] ?? null) ? $a['grupos'] : [];
        $materia = is_array($a['materias'] ?? null) ? $a['materias'] : [];

        $cuerpo .= '<tr>'
            . '<td>' . e($materia['nombre'] ?? '—') . '</td>'
            . '<td>' . e($materia['clave'] ?? '—') . '</td>'
            . '<td>' . e(trim(($grupo['semestre'] ?? '') . '° ' . ($grupo['nombre'] ?? ''))) . '</td>'
            . '<td>' . e($grupo['turno'] ?? '') . '</td>'
            . '</tr>';
    }

    return '<div class="contenedor"><section class="panel-tarjeta"><h2>Mi carga académica</h2>'
        . ($cuerpo !== ''
            ? '<div class="tabla-scroll"><table class="tabla-panel">'
                . '<thead><tr><th>Materia</th><th>Clave</th><th>Grupo</th><th>Turno</th></tr></thead>'
                . '<tbody>' . $cuerpo . '</tbody></table></div>'
            : '<p class="panel-vacio">Sin materias asignadas.</p>')
        . '</section></div>';
}

function vista_aviso(string $mensaje): string
{
    return '<div class="contenedor"><p class="portal-error" role="alert">' . e($mensaje) . '</p></div>';
}

function vista_kardex(array $filas): string
{
    if ($filas === []) {
        return tarjeta('Kardex', '<p class="panel-vacio">Aún no hay calificaciones registradas.</p>');
    }

    $por_ciclo = [];
    foreach ($filas as $f) {
        $por_ciclo[(string) $f['ciclo'] . '|' . (string) $f['semestre'] . '° ' . (string) $f['grupo']][] = $f;
    }

    $html = '';
    $suma_total = 0.0;
    $n_total = 0;

    foreach ($por_ciclo as $clave => $materias) {
        [$ciclo, $grupo] = explode('|', $clave, 2);
        $cuerpo = '';
        $suma = 0.0;

        foreach ($materias as $m) {
            $prom = (float) $m['promedio'];
            $suma += $prom;
            $cuerpo .= '<tr><td>' . e($m['clave'] ?? '—') . '</td><td>' . e($m['materia']) . '</td>'
                . '<td class="num">' . e(calificacion($m['promedio'])) . '</td>'
                . '<td class="num">' . e((string) $m['evaluaciones']) . '</td></tr>';
        }

        $suma_total += $suma;
        $n_total += count($materias);
        $promedio = number_format($suma / count($materias), 1, '.', '');

        $html .= '<h3 class="kardex-ciclo">Ciclo ' . e($ciclo) . ' · ' . e($grupo) . '</h3>'
            . '<div class="tabla-scroll"><table class="tabla-panel">'
            . '<thead><tr><th>Clave</th><th>Materia</th><th class="num">Promedio</th><th class="num">Evaluaciones</th></tr></thead>'
            . '<tbody>' . $cuerpo . '</tbody>'
            . '<tfoot><tr><th colspan="2">Promedio del semestre</th><th class="num">' . e($promedio) . '</th><th></th></tr></tfoot>'
            . '</table></div>';
    }

    $general = number_format($suma_total / max(1, $n_total), 1, '.', '');

    return tarjeta('Kardex', $html . '<p class="kardex-general">Promedio general: <strong>' . e($general) . '</strong></p>');
}

/** Acciones de administración sobre un alumno (por ahora: restablecer contraseña). */
function vista_acciones_admin(string $alumno_id): string
{
    if (!servicio_listo_vista()) {
        return '';
    }

    return tarjeta('Cuenta de acceso',
        '<form method="post" action="restablecer.php" class="form-en-linea">' . csrf_campo()
        . '<input type="hidden" name="persona" value="' . e($alumno_id) . '">'
        . '<input type="hidden" name="volver" value="panel.php?alumno=' . e($alumno_id) . '">'
        . '<button type="submit" class="boton-tabla">Restablecer contraseña</button>'
        . ' <span class="ayuda-campo">Genera una contraseña temporal nueva.</span></form>');
}

function servicio_listo_vista(): bool
{
    return (string) config('supabase_service_key', '') !== '';
}

/** Pantalla de inicio del alumno: saludo, cifras y últimas calificaciones (diseño Campus Morelos). */
function vista_resumen_alumno(array $ficha, array $boleta): string
{
    $valores = [];
    foreach ($boleta as $f) {
        if (is_numeric($f['valor'] ?? null)) {
            $valores[] = (float) $f['valor'];
        }
    }
    $promedio = $valores !== [] ? number_format(array_sum($valores) / count($valores), 1, '.', '') : '—';
    $materias = count(array_unique(array_map(static fn($f) => (string) ($f['materia'] ?? ''), $boleta)));
    $grupo = trim(($ficha['semestre'] ?? '') . '° ' . ($ficha['grupo'] ?? ''));

    $saludo = '<section class="demo-saludo"><div><h2>¡Hola, ' . e((string) ($ficha['nombre'] ?? '')) . '!</h2>'
        . '<p>Resumen de estudiante · Grupo ' . e($grupo !== '°' ? $grupo : '—') . ' · Matrícula ' . e((string) ($ficha['matricula'] ?? '')) . '</p></div>'
        . '<span class="demo-circulo">' . e((string) ($ficha['semestre'] ?? '·')) . '</span></section>';

    $metricas = '<div class="demo-metricas">'
        . '<article class="demo-metrica"><span>Promedio actual</span><strong>' . e($promedio) . '</strong></article>'
        . '<article class="demo-metrica"><span>Materias con calificación</span><strong>' . e((string) $materias) . '</strong></article>'
        . '<article class="demo-metrica"><span>Ciclo escolar</span><strong class="demo-metrica-periodo">' . e((string) ($ficha['ciclo'] ?? '—')) . '</strong></article>'
        . '</div>';

    $recientes = array_slice(array_reverse($boleta), 0, 4);
    if ($recientes === []) {
        $tabla = '<p class="panel-vacio">Aún no hay calificaciones registradas.</p>';
    } else {
        $filas = '';
        foreach ($recientes as $f) {
            $v = (float) ($f['valor'] ?? 0);
            $filas .= '<tr><td>' . e((string) ($f['materia'] ?? '')) . '</td><td>' . e((string) ($f['periodo'] ?? '')) . '</td>'
                . '<td class="demo-calificacion">' . e(calificacion($f['valor'] ?? null)) . '</td>'
                . '<td><span class="demo-estado' . ($v < 6 ? ' demo-estado-riesgo' : '') . '">' . ($v >= 6 ? 'Acreditada' : 'En riesgo') . '</span></td></tr>';
        }
        $tabla = '<div class="demo-tabla-scroll"><table class="demo-tabla"><thead><tr><th>Materia</th><th>Periodo</th><th>Calificación</th><th>Estado</th></tr></thead><tbody>' . $filas . '</tbody></table></div>';
    }

    return $saludo . $metricas . '<section class="demo-tarjeta"><h2>Calificaciones recientes</h2>' . $tabla . '</section>';
}
