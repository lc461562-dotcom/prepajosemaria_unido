<?php
declare(strict_types=1);

/**
 * Captura de calificaciones y asistencias de UNA asignación (materia + grupo).
 *
 *   captura.php?a=UUID&t=calificaciones&p=PERIODO
 *   captura.php?a=UUID&t=asistencia&f=AAAA-MM-DD
 *
 * Reglas (las vuelve a imponer la base con RLS y triggers): el docente solo
 * captura en sus propias asignaciones y a alumnos del grupo; la calificación va
 * de 0 a 10; id_registrado_por lo fija la base.
 */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['docente', 'administrativo']);

$id_asignacion = campo('a', 40, 'get') ?: campo('a', 40);
if (!es_uuid($id_asignacion)) {
    redirigir('docente.php');
}

$asignacion = datos_asignacion($token, $id_asignacion);
$rol = (string) $usuario['rol'];

if ($asignacion === null || (!es_administrativo($rol) && ($asignacion['id_docente'] ?? '') !== $usuario['id_persona'])) {
    flash('error', 'No se encontró esa materia o no está asignada a ti.');
    redirigir('docente.php');
}

$grupo = is_array($asignacion['grupos'] ?? null) ? $asignacion['grupos'] : [];
$materia = is_array($asignacion['materias'] ?? null) ? $asignacion['materias'] : [];
$ciclo = is_array($grupo['ciclos_escolares'] ?? null) ? $grupo['ciclos_escolares'] : [];
$id_ciclo_escolar = (string) ($grupo['id_ciclo_escolar'] ?? '');
$id_grupo = (string) ($asignacion['id_grupo'] ?? '');
$pestana_activa = campo('t', 20, 'get') === 'asistencia' ? 'asistencia' : 'calificaciones';
$alumnos = datos_alumnos_grupo($token, $id_grupo);
$validos = array_column($alumnos, null, 'id_alumno');
$menu = menu_portal($rol);
$volver = es_administrativo($rol) ? 'grupos.php?g=' . rawurlencode($id_grupo) : 'docente.php';

if (empty($ciclo['activo'])) {
    flash('info', 'Ese ciclo escolar ya está cerrado: solo se puede consultar.');
    redirigir($volver);
}

$destino = static fn(array $extra = []): string => 'captura.php?' . http_build_query(['a' => $id_asignacion] + $extra);

/* ---------------------------- Guardar ---------------------------- */
if (portal_validar_post()) {
    $pestana_activa = campo('t') === 'asistencia' ? 'asistencia' : 'calificaciones';

    if ($pestana_activa === 'calificaciones') {
        $id_periodo_evaluacion = campo('periodo', 40);
        $periodos = array_column(datos_periodos($token, $id_ciclo_escolar), null, 'id_periodo_evaluacion');
        $entradas = is_array($_POST['cal'] ?? null) ? $_POST['cal'] : [];
        $filas = [];
        $errores = [];

        if (!isset($periodos[$id_periodo_evaluacion])) {
            flash('error', 'Elige un periodo válido.');
            redirigir($destino(['t' => $pestana_activa]));
        }

        foreach ($entradas as $id_alumno => $valor) {
            if (!is_string($id_alumno) || !isset($validos[$id_alumno]) || !is_string($valor)) {
                continue;
            }
            $valor = str_replace(',', '.', trim($valor));
            if ($valor === '') {
                continue;
            }
            if (!is_numeric($valor) || (float) $valor < 0 || (float) $valor > 10) {
                $errores[] = $validos[$id_alumno]['matricula'];
                continue;
            }
            $filas[] = [
                'id_alumno'             => $id_alumno,
                'id_asignacion'         => $id_asignacion,
                'id_periodo_evaluacion' => $id_periodo_evaluacion,
                'calificacion'          => round((float) $valor, 2),
            ];
        }

        if ($errores !== []) {
            flash('error', 'Calificación fuera de rango (0 a 10) en: ' . implode(', ', $errores) . '. No se guardó nada.');
        } elseif ($filas === []) {
            flash('info', 'No había calificaciones por guardar.');
        } else {
            $respuesta = supabase_consulta('POST', 'calificaciones', ['on_conflict' => 'id_alumno,id_asignacion,id_periodo_evaluacion'],
                $filas, $token, false, 'resolution=merge-duplicates,return=minimal');
            if ($respuesta['status'] >= 200 && $respuesta['status'] < 300) {
                flash('ok', count($filas) . ' calificación(es) guardada(s).');
            } else {
                error_log('portal: captura de calificaciones: ' . http_mensaje($respuesta));
                flash('error', 'No se pudo guardar. ' . http_mensaje($respuesta));
            }
        }
        redirigir($destino(['t' => $pestana_activa, 'p' => $id_periodo_evaluacion]));
    }

    // Asistencia
    $fecha = campo('fecha', 10);
    if (!fecha_valida($fecha) || $fecha > date('Y-m-d')) {
        flash('error', 'Elige una fecha válida (no puede ser futura).');
        redirigir($destino(['t' => $pestana_activa]));
    }

    $estados = ['presente', 'falta', 'retardo', 'justificada'];
    $entradas = is_array($_POST['est'] ?? null) ? $_POST['est'] : [];
    $filas = [];
    foreach ($entradas as $id_alumno => $estado) {
        if (is_string($id_alumno) && isset($validos[$id_alumno]) && is_string($estado) && in_array($estado, $estados, true)) {
            $filas[] = ['id_alumno' => $id_alumno, 'id_asignacion' => $id_asignacion, 'fecha' => $fecha, 'estado' => $estado];
        }
    }

    if ($filas === []) {
        flash('info', 'No había asistencias por guardar.');
    } else {
        $respuesta = supabase_consulta('POST', 'asistencias', ['on_conflict' => 'id_alumno,id_asignacion,fecha'],
            $filas, $token, false, 'resolution=merge-duplicates,return=minimal');
        if ($respuesta['status'] >= 200 && $respuesta['status'] < 300) {
            flash('ok', 'Asistencia del ' . fecha_mx($fecha) . ' guardada (' . count($filas) . ' alumnos).');
        } else {
            error_log('portal: captura de asistencia: ' . http_mensaje($respuesta));
            flash('error', 'No se pudo guardar. ' . http_mensaje($respuesta));
        }
    }
    redirigir($destino(['t' => $pestana_activa, 'f' => $fecha]));
}

/* ---------------------------- Pantalla ---------------------------- */
$titulo = trim(($materia['nombre'] ?? 'Materia') . ' · ' . ($grupo['semestre'] ?? '') . '° ' . ($grupo['nombre'] ?? ''));

$pestanas = '<div class="pestanas">'
    . '<a href="' . escapar($destino(['t' => 'calificaciones'])) . '"' . ($pestana_activa === 'calificaciones' ? ' class="activo"' : '') . '>Calificaciones</a>'
    . '<a href="' . escapar($destino(['t' => 'asistencia'])) . '"' . ($pestana_activa === 'asistencia' ? ' class="activo"' : '') . '>Asistencia</a>'
    . '</div>';

if ($alumnos === []) {
    $cuerpo = '<p class="panel-vacio">Este grupo todavía no tiene alumnos inscritos.</p>';
} elseif ($pestana_activa === 'calificaciones') {
    $periodos = datos_periodos($token, $id_ciclo_escolar);
    if ($periodos === []) {
        $cuerpo = '<p class="panel-vacio">El ciclo no tiene periodos de evaluación. Pide a Control escolar que los dé de alta.</p>';
    } else {
        $elegido = campo('p', 40, 'get');
        $ids_periodos = array_column($periodos, 'id_periodo_evaluacion');
        if (!in_array($elegido, $ids_periodos, true)) {
            $elegido = (string) $periodos[0]['id_periodo_evaluacion'];
        }
        $actuales = datos_calificaciones_asignacion($token, $id_asignacion, $elegido);

        $selector = '<form method="get" action="captura.php" class="barra-filtro">'
            . '<input type="hidden" name="a" value="' . escapar($id_asignacion) . '"><input type="hidden" name="t" value="calificaciones">'
            . '<label for="p">Periodo</label><select id="p" name="p">';
        foreach ($periodos as $periodo) {
            $selector .= '<option value="' . escapar($periodo['id_periodo_evaluacion']) . '"' . ($periodo['id_periodo_evaluacion'] === $elegido ? ' selected' : '') . '>' . escapar($periodo['nombre']) . '</option>';
        }
        $selector .= '</select><button type="submit" class="boton-tabla">Ver</button></form>';

        $filas = '';
        foreach ($alumnos as $indice => $alumno) {
            $calificacion_actual = $actuales[$alumno['id_alumno']] ?? '';
            $filas .= '<tr><td>' . ($indice + 1) . '</td><td>' . escapar($alumno['matricula']) . '</td>'
                . '<td>' . escapar($alumno['apellidos'] . ', ' . $alumno['nombre']) . '</td>'
                . '<td><input class="entrada-calif" type="text" inputmode="decimal" maxlength="5" '
                . 'name="cal[' . escapar($alumno['id_alumno']) . ']" value="' . escapar($calificacion_actual === '' ? '' : calificacion($calificacion_actual)) . '" aria-label="Calificación de ' . escapar($alumno['nombre']) . '"></td></tr>';
        }

        $cuerpo = $selector
            . '<form method="post" action="captura.php">' . csrf_campo()
            . '<input type="hidden" name="a" value="' . escapar($id_asignacion) . '"><input type="hidden" name="t" value="calificaciones">'
            . '<input type="hidden" name="periodo" value="' . escapar($elegido) . '">'
            . '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>#</th><th>Matrícula</th><th>Alumno</th><th>Calificación (0–10)</th></tr></thead><tbody>'
            . $filas . '</tbody></table></div>'
            . '<p class="ayuda-campo">Deja vacío a quien aún no tenga calificación. Al guardar de nuevo se actualizan las ya capturadas.</p>'
            . '<button type="submit" class="boton">Guardar calificaciones</button></form>';
    }
} else {
    $fecha = campo('f', 10, 'get');
    if (!fecha_valida($fecha) || $fecha > date('Y-m-d')) {
        $fecha = date('Y-m-d');
    }
    $actuales = datos_asistencias_asignacion($token, $id_asignacion, $fecha);
    $etiquetas = ['presente' => 'Presente', 'falta' => 'Falta', 'retardo' => 'Retardo', 'justificada' => 'Justificada'];

    $selector = '<form method="get" action="captura.php" class="barra-filtro">'
        . '<input type="hidden" name="a" value="' . escapar($id_asignacion) . '"><input type="hidden" name="t" value="asistencia">'
        . '<label for="f">Fecha</label><input type="date" id="f" name="f" value="' . escapar($fecha) . '" max="' . escapar(date('Y-m-d')) . '">'
        . '<button type="submit" class="boton-tabla">Ver</button></form>';

    $filas = '';
    foreach ($alumnos as $indice => $alumno) {
        $actual = $actuales[$alumno['id_alumno']] ?? 'presente';
        $radios = '';
        foreach ($etiquetas as $valor => $texto) {
            $radios .= '<label class="opcion-estado est-' . escapar($valor) . '"><input type="radio" name="est[' . escapar($alumno['id_alumno']) . ']" value="' . escapar($valor) . '"'
                . ($actual === $valor ? ' checked' : '') . '> ' . escapar($texto) . '</label>';
        }
        $filas .= '<tr><td>' . ($indice + 1) . '</td><td>' . escapar($alumno['matricula']) . '</td>'
            . '<td>' . escapar($alumno['apellidos'] . ', ' . $alumno['nombre']) . '</td><td class="estados">' . $radios . '</td></tr>';
    }

    $cuerpo = $selector
        . ($actuales === [] ? '<p class="ayuda-campo">Aún no hay asistencia registrada ese día; todos aparecen como presentes.</p>' : '')
        . '<form method="post" action="captura.php">' . csrf_campo()
        . '<input type="hidden" name="a" value="' . escapar($id_asignacion) . '"><input type="hidden" name="t" value="asistencia">'
        . '<input type="hidden" name="fecha" value="' . escapar($fecha) . '">'
        . '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>#</th><th>Matrícula</th><th>Alumno</th><th>Asistencia</th></tr></thead><tbody>'
        . $filas . '</tbody></table></div>'
        . '<button type="submit" class="boton">Guardar asistencia</button></form>';
}

$contenido = '<div class="contenedor"><a class="boton-volver" href="' . escapar($volver) . '">← Volver</a>'
    . tarjeta($titulo, '<p class="panel-contexto">Ciclo ' . escapar($ciclo['nombre'] ?? '') . ' · ' . count($alumnos) . ' alumnos</p>' . $pestanas . $cuerpo)
    . '</div>';

portal_render($titulo, 'grupos', $contenido, $menu);
