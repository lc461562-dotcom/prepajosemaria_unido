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
    $por_pagina = $datos['por_pagina'];

    $desde = $total === 0 ? 0 : (($pagina - 1) * $por_pagina) + 1;
    $hasta = min($total, $pagina * $por_pagina);

    $cuerpo = '';
    foreach ($filas as $alumno) {
        $url = $base . '?' . http_build_query([
            'alumno' => $alumno['id_alumno'],
            'q'      => $busqueda,
            'pagina' => $pagina,
        ]);
        $cuerpo .= '<tr>'
            . '<td>' . escapar($alumno['matricula']) . '</td>'
            . '<td>' . escapar(trim(($alumno['apellidos'] ?? '') . ', ' . ($alumno['nombre'] ?? ''), ', ')) . '</td>'
            . '<td>' . escapar(trim(($alumno['semestre'] ?? '') . '° ' . ($alumno['grupo'] ?? ''))) . '</td>'
            . '<td>' . escapar($alumno['turno'] ?? '') . '</td>'
            . '<td>' . escapar($alumno['ciclo'] ?? '') . '</td>'
            . '<td><a class="boton-tabla" href="' . escapar($url) . '">Ver</a></td>'
            . '</tr>';
    }

    if ($cuerpo === '') {
        $mensaje = $busqueda !== ''
            ? 'Ningún alumno coincide con la búsqueda.'
            : 'Todavía no hay alumnos registrados.';
        $cuerpo = '<tr><td colspan="6" class="panel-vacio">' . escapar($mensaje) . '</td></tr>';
    }

    $anterior = '';
    if ($pagina > 1) {
        $anterior = '<a class="boton-tabla" href="' . escapar($base . '?' . http_build_query([
            'q' => $busqueda, 'pagina' => $pagina - 1,
        ])) . '">← Anterior</a>';
    }

    $siguiente = '';
    if ($pagina < $paginas) {
        $siguiente = '<a class="boton-tabla" href="' . escapar($base . '?' . http_build_query([
            'q' => $busqueda, 'pagina' => $pagina + 1,
        ])) . '">Siguiente →</a>';
    }

    $limpiar = $busqueda !== ''
        ? ' · <a href="' . escapar($base) . '">Limpiar búsqueda</a>'
        : '';

    return '<div class="contenedor">'
        . '<section class="panel-tarjeta">'
        . '<h2>Alumnos</h2>'
        . '<form method="get" action="' . escapar($base) . '" class="panel-buscador" role="search">'
        . '<input type="search" name="q" value="' . escapar($busqueda) . '" '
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
    ?string $url_volver = null
): string {
    $volver = $url_volver !== null
        ? '<a class="boton-volver" href="' . escapar($url_volver) . '">← Volver a la lista</a>'
        : '';

    return $volver
        . vista_ficha($ficha)
        . vista_horario($horario)
        . vista_boleta($boleta)
        . vista_asistencia($asistencia);
}

function vista_ficha(array $ficha): string
{
    $nombre = trim(($ficha['nombre'] ?? '') . ' ' . ($ficha['apellidos'] ?? ''));
    $tutor = trim((string) ($ficha['tutor_nombre'] ?? ''));
    if ($tutor !== '') {
        $tutor .= ' ' . trim((string) ($ficha['tutor_apellidos'] ?? ''));
        if (!empty($ficha['tutor_telefono'])) {
            $tutor .= ' · ' . $ficha['tutor_telefono'];
        }
    }

    $semestre = !empty($ficha['semestre'])
        ? $ficha['semestre'] . '° ' . ($ficha['grupo'] ?? '')
        : '—';

    return '<section class="panel-tarjeta panel-ficha">'
        . '<h2>' . escapar($nombre) . '</h2>'
        . '<dl class="ficha-datos">'
        . dato('Matrícula', $ficha['matricula'] ?? '')
        . dato('Ciclo', $ficha['ciclo'] ?? '')
        . dato('Semestre y grupo', $semestre)
        . dato('Turno', $ficha['turno'] ?? '')
        . dato('Aula', $ficha['aula'] ?? '')
        . dato('Estado', $ficha['estado'] ?? '')
        . dato('Correo', $ficha['correo'] ?? '')
        . dato('Teléfono', $ficha['telefono'] ?? '')
        . dato('Domicilio', $ficha['direccion'] ?? '')
        . dato('Fecha de nacimiento', fecha_mx($ficha['fecha_nacimiento'] ?? null))
        . dato('Tutor', $tutor)
        . '</dl>'
        . '</section>';
}

function dato(string $etiqueta, $valor): string
{
    $texto = trim((string) ($valor ?? ''));
    return '<div><dt>' . escapar($etiqueta) . '</dt><dd>' . escapar($texto !== '' ? $texto : '—') . '</dd></div>';
}

function vista_horario(array $filas): string
{
    $dias = [1 => 'Lunes', 2 => 'Martes', 3 => 'Miércoles', 4 => 'Jueves', 5 => 'Viernes'];

    $cuerpo = '';
    foreach ($filas as $clase) {
        $cuerpo .= '<tr>'
            . '<td>' . escapar($dias[(int) ($clase['dia_semana'] ?? 0)] ?? ($clase['dia_semana'] ?? '')) . '</td>'
            . '<td>' . escapar(hora_corta($clase['hora_inicio'] ?? '')) . ' – ' . escapar(hora_corta($clase['hora_fin'] ?? '')) . '</td>'
            . '<td>' . escapar($clase['materia'] ?? '') . '</td>'
            . '<td>' . escapar($clase['docente'] ?? '—') . '</td>'
            . '<td>' . escapar($clase['aula'] ?? '—') . '</td>'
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

        foreach ($materias as $materia) {
            if (isset($materia['calificacion']) && is_numeric($materia['calificacion'])) {
                $suma += (float) $materia['calificacion'];
                $contador++;
            }
            $cuerpo .= '<tr>'
                . '<td>' . escapar($materia['materia'] ?? '') . '</td>'
                . '<td>' . escapar($materia['docente'] ?? '—') . '</td>'
                . '<td class="celda-nota">' . escapar(calificacion($materia['calificacion'] ?? null)) . '</td>'
                . '</tr>';
        }

        $promedio = $contador > 0 ? number_format($suma / $contador, 1, '.', '') : '—';

        $bloques .= '<h3 class="titulo-periodo">' . escapar($periodo)
            . '<span>Promedio ' . escapar($promedio) . '</span></h3>'
            . '<div class="tabla-scroll"><table class="tabla-panel">'
            . '<thead><tr><th>Materia</th><th>Docente</th><th>Calificación</th></tr></thead>'
            . '<tbody>' . $cuerpo . '</tbody></table></div>';
    }

    return '<section class="panel-tarjeta"><h2>Calificaciones</h2>' . $bloques . '</section>';
}

function vista_asistencia(array $filas): string
{
    $cuerpo = '';
    foreach ($filas as $asistencia) {
        $total = (int) ($asistencia['total_clases'] ?? 0);
        $presentes = (int) ($asistencia['presentes'] ?? 0);
        $porcentaje = $total > 0 ? (int) round(($presentes / $total) * 100) : 0;

        $cuerpo .= '<tr>'
            . '<td>' . escapar($asistencia['materia'] ?? '') . '</td>'
            . '<td class="celda-nota">' . $presentes . '</td>'
            . '<td class="celda-nota">' . (int) ($asistencia['faltas'] ?? 0) . '</td>'
            . '<td class="celda-nota">' . (int) ($asistencia['retardos'] ?? 0) . '</td>'
            . '<td class="celda-nota">' . (int) ($asistencia['justificadas'] ?? 0) . '</td>'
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
    foreach ($asignaciones as $asignacion) {
        $grupo = is_array($asignacion['grupos'] ?? null) ? $asignacion['grupos'] : [];
        $materia = is_array($asignacion['materias'] ?? null) ? $asignacion['materias'] : [];

        $cuerpo .= '<tr>'
            . '<td>' . escapar($materia['nombre'] ?? '—') . '</td>'
            . '<td>' . escapar($materia['clave'] ?? '—') . '</td>'
            . '<td>' . escapar(trim(($grupo['semestre'] ?? '') . '° ' . ($grupo['nombre'] ?? ''))) . '</td>'
            . '<td>' . escapar($grupo['turno'] ?? '') . '</td>'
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
    return '<div class="contenedor"><p class="portal-error" role="alert">' . escapar($mensaje) . '</p></div>';
}

function vista_kardex(array $filas): string
{
    if ($filas === []) {
        return tarjeta('Kardex', '<p class="panel-vacio">Aún no hay calificaciones registradas.</p>');
    }

    $por_ciclo = [];
    foreach ($filas as $fila) {
        $por_ciclo[(string) $fila['ciclo'] . '|' . (string) $fila['semestre'] . '° ' . (string) $fila['grupo']][] = $fila;
    }

    $html = '';
    $suma_total = 0.0;
    $total_materias = 0;

    foreach ($por_ciclo as $clave => $materias) {
        [$ciclo, $grupo] = explode('|', $clave, 2);
        $cuerpo = '';
        $suma = 0.0;

        foreach ($materias as $materia) {
            $promedio_materia = (float) $materia['promedio'];
            $suma += $promedio_materia;
            $cuerpo .= '<tr><td>' . escapar($materia['clave'] ?? '—') . '</td><td>' . escapar($materia['materia']) . '</td>'
                . '<td class="num">' . escapar(calificacion($materia['promedio'])) . '</td>'
                . '<td class="num">' . escapar((string) $materia['evaluaciones']) . '</td></tr>';
        }

        $suma_total += $suma;
        $total_materias += count($materias);
        $promedio = number_format($suma / count($materias), 1, '.', '');

        $html .= '<h3 class="kardex-ciclo">Ciclo ' . escapar($ciclo) . ' · ' . escapar($grupo) . '</h3>'
            . '<div class="tabla-scroll"><table class="tabla-panel">'
            . '<thead><tr><th>Clave</th><th>Materia</th><th class="num">Promedio</th><th class="num">Evaluaciones</th></tr></thead>'
            . '<tbody>' . $cuerpo . '</tbody>'
            . '<tfoot><tr><th colspan="2">Promedio del semestre</th><th class="num">' . escapar($promedio) . '</th><th></th></tr></tfoot>'
            . '</table></div>';
    }

    $general = number_format($suma_total / max(1, $total_materias), 1, '.', '');

    return tarjeta('Kardex', $html . '<p class="kardex-general">Promedio general: <strong>' . escapar($general) . '</strong></p>');
}

/** Acciones de administración sobre un alumno (por ahora: restablecer contraseña). */
function vista_acciones_admin(string $id_alumno): string
{
    if (!servicio_listo_vista()) {
        return '';
    }

    return tarjeta('Cuenta de acceso',
        '<form method="post" action="restablecer.php" class="form-en-linea">' . csrf_campo()
        . '<input type="hidden" name="id_persona" value="' . escapar($id_alumno) . '">'
        . '<input type="hidden" name="volver" value="panel.php?alumno=' . escapar($id_alumno) . '">'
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
    foreach ($boleta as $fila) {
        if (is_numeric($fila['calificacion'] ?? null)) {
            $valores[] = (float) $fila['calificacion'];
        }
    }
    $promedio = $valores !== [] ? number_format(array_sum($valores) / count($valores), 1, '.', '') : '—';
    $materias = count(array_unique(array_map(static fn($fila) => (string) ($fila['materia'] ?? ''), $boleta)));
    $grupo = trim(($ficha['semestre'] ?? '') . '° ' . ($ficha['grupo'] ?? ''));

    $saludo = '<section class="demo-saludo"><div><h2>¡Hola, ' . escapar((string) ($ficha['nombre'] ?? '')) . '!</h2>'
        . '<p>Resumen de estudiante · Grupo ' . escapar($grupo !== '°' ? $grupo : '—') . ' · Matrícula ' . escapar((string) ($ficha['matricula'] ?? '')) . '</p></div>'
        . '<span class="demo-circulo">' . escapar((string) ($ficha['semestre'] ?? '·')) . '</span></section>';

    $metricas = '<div class="demo-metricas">'
        . '<article class="demo-metrica"><span>Promedio actual</span><strong>' . escapar($promedio) . '</strong></article>'
        . '<article class="demo-metrica"><span>Materias con calificación</span><strong>' . escapar((string) $materias) . '</strong></article>'
        . '<article class="demo-metrica"><span>Ciclo escolar</span><strong class="demo-metrica-periodo">' . escapar((string) ($ficha['ciclo'] ?? '—')) . '</strong></article>'
        . '</div>';

    $recientes = array_slice(array_reverse($boleta), 0, 4);
    if ($recientes === []) {
        $tabla = '<p class="panel-vacio">Aún no hay calificaciones registradas.</p>';
    } else {
        $filas = '';
        foreach ($recientes as $fila) {
            $valor_calificacion = (float) ($fila['calificacion'] ?? 0);
            $filas .= '<tr><td>' . escapar((string) ($fila['materia'] ?? '')) . '</td><td>' . escapar((string) ($fila['periodo'] ?? '')) . '</td>'
                . '<td class="demo-calificacion">' . escapar(calificacion($fila['calificacion'] ?? null)) . '</td>'
                . '<td><span class="demo-estado' . ($valor_calificacion < 6 ? ' demo-estado-riesgo' : '') . '">' . ($valor_calificacion >= 6 ? 'Acreditada' : 'En riesgo') . '</span></td></tr>';
        }
        $tabla = '<div class="demo-tabla-scroll"><table class="demo-tabla"><thead><tr><th>Materia</th><th>Periodo</th><th>Calificación</th><th>Estado</th></tr></thead><tbody>' . $filas . '</tbody></table></div>';
    }

    return $saludo . $metricas . '<section class="demo-tarjeta"><h2>Calificaciones recientes</h2>' . $tabla . '</section>';
}
