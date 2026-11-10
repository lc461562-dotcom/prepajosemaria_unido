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
 * de 0 a 10; registrado_por lo fija la base.
 */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['docente', 'administrativo']);

$id = campo('a', 40, 'get') ?: campo('a', 40);
if (!es_uuid($id)) {
    redirigir('docente.php');
}

$asig = datos_asignacion($token, $id);
$rol = (string) $usuario['rol'];

if ($asig === null || (!es_administrativo($rol) && ($asig['docente_id'] ?? '') !== $usuario['persona_id'])) {
    flash('error', 'No se encontró esa materia o no está asignada a ti.');
    redirigir('docente.php');
}

$grupo = is_array($asig['grupos'] ?? null) ? $asig['grupos'] : [];
$materia = is_array($asig['materias'] ?? null) ? $asig['materias'] : [];
$ciclo = is_array($grupo['ciclos_escolares'] ?? null) ? $grupo['ciclos_escolares'] : [];
$cicloId = (string) ($grupo['ciclo_id'] ?? '');
$grupoId = (string) ($asig['grupo_id'] ?? '');
$tab = campo('t', 20, 'get') === 'asistencia' ? 'asistencia' : 'calificaciones';
$alumnos = datos_alumnos_grupo($token, $grupoId);
$validos = array_column($alumnos, null, 'id');
$menu = menu_portal($rol);
$volver = es_administrativo($rol) ? 'grupos.php?g=' . rawurlencode($grupoId) : 'docente.php';

if (empty($ciclo['activo'])) {
    flash('info', 'Ese ciclo escolar ya está cerrado: solo se puede consultar.');
    redirigir($volver);
}

$destino = static fn(array $extra = []): string => 'captura.php?' . http_build_query(['a' => $id] + $extra);

/* ---------------------------- Guardar ---------------------------- */
if (portal_validar_post()) {
    $tab = campo('t') === 'asistencia' ? 'asistencia' : 'calificaciones';

    if ($tab === 'calificaciones') {
        $periodoId = campo('periodo', 40);
        $periodos = array_column(datos_periodos($token, $cicloId), null, 'id');
        $entradas = is_array($_POST['cal'] ?? null) ? $_POST['cal'] : [];
        $filas = [];
        $errores = [];

        if (!isset($periodos[$periodoId])) {
            flash('error', 'Elige un periodo válido.');
            redirigir($destino(['t' => $tab]));
        }

        foreach ($entradas as $alumnoId => $valor) {
            if (!is_string($alumnoId) || !isset($validos[$alumnoId]) || !is_string($valor)) {
                continue;
            }
            $valor = str_replace(',', '.', trim($valor));
            if ($valor === '') {
                continue;
            }
            if (!is_numeric($valor) || (float) $valor < 0 || (float) $valor > 10) {
                $errores[] = $validos[$alumnoId]['matricula'];
                continue;
            }
            $filas[] = [
                'alumno_id'     => $alumnoId,
                'asignacion_id' => $id,
                'periodo_id'    => $periodoId,
                'valor'         => round((float) $valor, 2),
            ];
        }

        if ($errores !== []) {
            flash('error', 'Calificación fuera de rango (0 a 10) en: ' . implode(', ', $errores) . '. No se guardó nada.');
        } elseif ($filas === []) {
            flash('info', 'No había calificaciones por guardar.');
        } else {
            $r = sb_rest('POST', 'calificaciones', ['on_conflict' => 'alumno_id,asignacion_id,periodo_id'],
                $filas, $token, false, 'resolution=merge-duplicates,return=minimal');
            if ($r['status'] >= 200 && $r['status'] < 300) {
                flash('ok', count($filas) . ' calificación(es) guardada(s).');
            } else {
                error_log('portal: captura de calificaciones: ' . http_mensaje($r));
                flash('error', 'No se pudo guardar. ' . http_mensaje($r));
            }
        }
        redirigir($destino(['t' => $tab, 'p' => $periodoId]));
    }

    // Asistencia
    $fecha = campo('fecha', 10);
    if (!fecha_valida($fecha) || $fecha > date('Y-m-d')) {
        flash('error', 'Elige una fecha válida (no puede ser futura).');
        redirigir($destino(['t' => $tab]));
    }

    $estados = ['presente', 'falta', 'retardo', 'justificada'];
    $entradas = is_array($_POST['est'] ?? null) ? $_POST['est'] : [];
    $filas = [];
    foreach ($entradas as $alumnoId => $estado) {
        if (is_string($alumnoId) && isset($validos[$alumnoId]) && is_string($estado) && in_array($estado, $estados, true)) {
            $filas[] = ['alumno_id' => $alumnoId, 'asignacion_id' => $id, 'fecha' => $fecha, 'estado' => $estado];
        }
    }

    if ($filas === []) {
        flash('info', 'No había asistencias por guardar.');
    } else {
        $r = sb_rest('POST', 'asistencias', ['on_conflict' => 'alumno_id,asignacion_id,fecha'],
            $filas, $token, false, 'resolution=merge-duplicates,return=minimal');
        if ($r['status'] >= 200 && $r['status'] < 300) {
            flash('ok', 'Asistencia del ' . fecha_mx($fecha) . ' guardada (' . count($filas) . ' alumnos).');
        } else {
            error_log('portal: captura de asistencia: ' . http_mensaje($r));
            flash('error', 'No se pudo guardar. ' . http_mensaje($r));
        }
    }
    redirigir($destino(['t' => $tab, 'f' => $fecha]));
}

/* ---------------------------- Pantalla ---------------------------- */
$titulo = trim(($materia['nombre'] ?? 'Materia') . ' · ' . ($grupo['semestre'] ?? '') . '° ' . ($grupo['nombre'] ?? ''));

$pestanas = '<div class="pestanas">'
    . '<a href="' . e($destino(['t' => 'calificaciones'])) . '"' . ($tab === 'calificaciones' ? ' class="activo"' : '') . '>Calificaciones</a>'
    . '<a href="' . e($destino(['t' => 'asistencia'])) . '"' . ($tab === 'asistencia' ? ' class="activo"' : '') . '>Asistencia</a>'
    . '</div>';

if ($alumnos === []) {
    $cuerpo = '<p class="panel-vacio">Este grupo todavía no tiene alumnos inscritos.</p>';
} elseif ($tab === 'calificaciones') {
    $periodos = datos_periodos($token, $cicloId);
    if ($periodos === []) {
        $cuerpo = '<p class="panel-vacio">El ciclo no tiene periodos de evaluación. Pide a Control escolar que los dé de alta.</p>';
    } else {
        $elegido = campo('p', 40, 'get');
        $ids = array_column($periodos, 'id');
        if (!in_array($elegido, $ids, true)) {
            $elegido = (string) $periodos[0]['id'];
        }
        $actuales = datos_calificaciones_asignacion($token, $id, $elegido);

        $selector = '<form method="get" action="captura.php" class="barra-filtro">'
            . '<input type="hidden" name="a" value="' . e($id) . '"><input type="hidden" name="t" value="calificaciones">'
            . '<label for="p">Periodo</label><select id="p" name="p">';
        foreach ($periodos as $p) {
            $selector .= '<option value="' . e($p['id']) . '"' . ($p['id'] === $elegido ? ' selected' : '') . '>' . e($p['nombre']) . '</option>';
        }
        $selector .= '</select><button type="submit" class="boton-tabla">Ver</button></form>';

        $filas = '';
        foreach ($alumnos as $i => $al) {
            $v = $actuales[$al['id']] ?? '';
            $filas .= '<tr><td>' . ($i + 1) . '</td><td>' . e($al['matricula']) . '</td>'
                . '<td>' . e($al['apellidos'] . ', ' . $al['nombre']) . '</td>'
                . '<td><input class="entrada-calif" type="text" inputmode="decimal" maxlength="5" '
                . 'name="cal[' . e($al['id']) . ']" value="' . e($v === '' ? '' : calificacion($v)) . '" aria-label="Calificación de ' . e($al['nombre']) . '"></td></tr>';
        }

        $cuerpo = $selector
            . '<form method="post" action="captura.php">' . csrf_campo()
            . '<input type="hidden" name="a" value="' . e($id) . '"><input type="hidden" name="t" value="calificaciones">'
            . '<input type="hidden" name="periodo" value="' . e($elegido) . '">'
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
    $actuales = datos_asistencias_asignacion($token, $id, $fecha);
    $etiquetas = ['presente' => 'Presente', 'falta' => 'Falta', 'retardo' => 'Retardo', 'justificada' => 'Justificada'];

    $selector = '<form method="get" action="captura.php" class="barra-filtro">'
        . '<input type="hidden" name="a" value="' . e($id) . '"><input type="hidden" name="t" value="asistencia">'
        . '<label for="f">Fecha</label><input type="date" id="f" name="f" value="' . e($fecha) . '" max="' . e(date('Y-m-d')) . '">'
        . '<button type="submit" class="boton-tabla">Ver</button></form>';

    $filas = '';
    foreach ($alumnos as $i => $al) {
        $actual = $actuales[$al['id']] ?? 'presente';
        $radios = '';
        foreach ($etiquetas as $valor => $texto) {
            $radios .= '<label class="opcion-estado est-' . e($valor) . '"><input type="radio" name="est[' . e($al['id']) . ']" value="' . e($valor) . '"'
                . ($actual === $valor ? ' checked' : '') . '> ' . e($texto) . '</label>';
        }
        $filas .= '<tr><td>' . ($i + 1) . '</td><td>' . e($al['matricula']) . '</td>'
            . '<td>' . e($al['apellidos'] . ', ' . $al['nombre']) . '</td><td class="estados">' . $radios . '</td></tr>';
    }

    $cuerpo = $selector
        . ($actuales === [] ? '<p class="ayuda-campo">Aún no hay asistencia registrada ese día; todos aparecen como presentes.</p>' : '')
        . '<form method="post" action="captura.php">' . csrf_campo()
        . '<input type="hidden" name="a" value="' . e($id) . '"><input type="hidden" name="t" value="asistencia">'
        . '<input type="hidden" name="fecha" value="' . e($fecha) . '">'
        . '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>#</th><th>Matrícula</th><th>Alumno</th><th>Asistencia</th></tr></thead><tbody>'
        . $filas . '</tbody></table></div>'
        . '<button type="submit" class="boton">Guardar asistencia</button></form>';
}

$contenido = '<div class="contenedor"><a class="boton-volver" href="' . e($volver) . '">← Volver</a>'
    . tarjeta($titulo, '<p class="panel-contexto">Ciclo ' . e($ciclo['nombre'] ?? '') . ' · ' . count($alumnos) . ' alumnos</p>' . $pestanas . $cuerpo)
    . '</div>';

portal_render($titulo, 'grupos', $contenido, $menu);
