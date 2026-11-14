<?php
declare(strict_types=1);

/** Grupos del plantel: alumnos, materias y docentes asignados (administración). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['administrativo']);

$id_grupo = campo('g', 40, 'get') ?: campo('g', 40);
$id_grupo = es_uuid($id_grupo) ? $id_grupo : '';

function fue_exitosa(array $respuesta): bool
{
    return $respuesta['status'] >= 200 && $respuesta['status'] < 300;
}

/* ---------------------------- Acciones ---------------------------- */
if ($id_grupo !== '' && portal_validar_post()) {
    $accion = campo('accion', 30);
    $volver = 'grupos.php?g=' . rawurlencode($id_grupo);

    if ($accion === 'crear_asignaciones') {
        $respuesta_grupo = supabase_consulta('GET', 'grupos', ['select' => 'semestre', 'id_grupo' => 'eq.' . $id_grupo, 'limit' => 1], null, $token);
        $semestre = (int) ($respuesta_grupo['data'][0]['semestre'] ?? 0);
        $respuesta_materias = supabase_consulta('GET', 'materias', ['select' => 'id_materia', 'semestre' => 'eq.' . $semestre, 'activa' => 'eq.true'], null, $token);

        if ($semestre === 0 || $respuesta_materias['status'] !== 200 || empty($respuesta_materias['data'])) {
            flash('error', 'No hay materias activas de ese semestre en el plan de estudios.');
        } else {
            $filas = array_map(static fn($materia) => ['id_grupo' => $id_grupo, 'id_materia' => $materia['id_materia']], $respuesta_materias['data']);
            $respuesta = supabase_consulta('POST', 'asignaciones', ['on_conflict' => 'id_grupo,id_materia'], $filas, $token, false,
                'resolution=ignore-duplicates,return=minimal');
            flash(fue_exitosa($respuesta) ? 'ok' : 'error', fue_exitosa($respuesta) ? 'Materias del semestre agregadas al grupo.' : 'No se pudo: ' . http_mensaje($respuesta));
        }
    } elseif ($accion === 'docente') {
        $id_asignacion = campo('asignacion', 40);
        $id_docente = campo('docente', 40);
        if (!es_uuid($id_asignacion) || ($id_docente !== '' && !es_uuid($id_docente))) {
            flash('error', 'Datos no válidos.');
        } else {
            $respuesta = supabase_consulta('PATCH', 'asignaciones', ['id_asignacion' => 'eq.' . $id_asignacion, 'id_grupo' => 'eq.' . $id_grupo],
                ['id_docente' => $id_docente === '' ? null : $id_docente], $token, false, 'return=minimal');
            flash(fue_exitosa($respuesta) ? 'ok' : 'error', fue_exitosa($respuesta) ? 'Docente actualizado.' : 'No se pudo: ' . http_mensaje($respuesta));
        }
    }
    redirigir($volver);
}

/* ---------------------------- Lista ---------------------------- */
if ($id_grupo === '') {
    $respuesta = supabase_consulta('GET', 'grupos', [
        'select' => 'id_grupo,semestre,nombre,turno,aulas(nombre),ciclos_escolares(nombre,activo),alumno_grupo(count)',
        'order'  => 'id_ciclo_escolar.desc,semestre.asc,nombre.asc',
    ], null, $token);

    $filas = '';
    foreach (($respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : []) as $grupo_de_lista) {
        $ciclo_escolar = is_array($grupo_de_lista['ciclos_escolares'] ?? null) ? $grupo_de_lista['ciclos_escolares'] : [];
        $numero_alumnos = (int) ($grupo_de_lista['alumno_grupo'][0]['count'] ?? 0);
        $filas .= '<tr><td>' . escapar($grupo_de_lista['semestre'] . '° ' . $grupo_de_lista['nombre']) . '</td><td>' . escapar($grupo_de_lista['turno']) . '</td>'
            . '<td>' . escapar($ciclo_escolar['nombre'] ?? '') . (!empty($ciclo_escolar['activo']) ? ' <span class="etiqueta-activa">activo</span>' : '') . '</td>'
            . '<td>' . escapar($grupo_de_lista['aulas']['nombre'] ?? '—') . '</td><td class="num">' . $numero_alumnos . '</td>'
            . '<td><a class="boton-tabla" href="grupos.php?g=' . escapar($grupo_de_lista['id_grupo']) . '">Abrir</a></td></tr>';
    }

    $tabla = $filas !== ''
        ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Grupo</th><th>Turno</th><th>Ciclo</th><th>Aula</th><th class="num">Alumnos</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
        : '<p class="panel-vacio">No hay grupos. Se crean desde Supabase (ver docs/instalacion.md).</p>';

    portal_render('Grupos y materias', 'grupos', '<div class="contenedor">' . tarjeta('Grupos', $tabla) . '</div>');
}

/* ---------------------------- Detalle ---------------------------- */
$respuesta_grupo = supabase_consulta('GET', 'grupos', [
    'select' => 'id_grupo,semestre,nombre,turno,aulas(nombre),ciclos_escolares(nombre,activo)', 'id_grupo' => 'eq.' . $id_grupo, 'limit' => 1,
], null, $token);

if ($respuesta_grupo['status'] !== 200 || empty($respuesta_grupo['data'][0])) {
    flash('error', 'No se encontró el grupo.');
    redirigir('grupos.php');
}
$grupo = $respuesta_grupo['data'][0];
$ciclo = is_array($grupo['ciclos_escolares'] ?? null) ? $grupo['ciclos_escolares'] : [];

$respuesta_docentes = supabase_consulta('GET', 'docentes', ['select' => 'id_docente,personas(nombre,apellido_paterno,apellido_materno)', 'activo' => 'eq.true'], null, $token);
$opciones_docentes = ['' => '— Sin docente —'];
foreach (($respuesta_docentes['status'] === 200 && is_array($respuesta_docentes['data']) ? $respuesta_docentes['data'] : []) as $docente) {
    $persona = is_array($docente['personas'] ?? null) ? $docente['personas'] : [];
    $opciones_docentes[(string) $docente['id_docente']] = trim(apellidos_de($persona) . ', ' . ($persona['nombre'] ?? ''), ', ');
}
asort($opciones_docentes);

$respuesta_asignaciones = supabase_consulta('GET', 'asignaciones', [
    'select' => 'id_asignacion,id_docente,materias(nombre,clave)', 'id_grupo' => 'eq.' . $id_grupo,
], null, $token);
$asignaciones = $respuesta_asignaciones['status'] === 200 && is_array($respuesta_asignaciones['data']) ? $respuesta_asignaciones['data'] : [];
usort($asignaciones, static fn($primera, $segunda) => strcasecmp((string) ($primera['materias']['nombre'] ?? ''), (string) ($segunda['materias']['nombre'] ?? '')));

$filas = '';
foreach ($asignaciones as $asignacion) {
    $filas .= '<tr><td>' . escapar($asignacion['materias']['nombre'] ?? '—') . '</td>'
        . '<td><form method="post" action="grupos.php" class="form-en-linea">' . csrf_campo()
        . '<input type="hidden" name="g" value="' . escapar($id_grupo) . '"><input type="hidden" name="accion" value="docente">'
        . '<input type="hidden" name="asignacion" value="' . escapar($asignacion['id_asignacion']) . '">'
        . '<select name="docente" aria-label="Docente de ' . escapar($asignacion['materias']['nombre'] ?? '') . '">';
    foreach ($opciones_docentes as $valor_opcion => $texto_opcion) {
        $filas .= '<option value="' . escapar((string) $valor_opcion) . '"' . ((string) $valor_opcion === (string) ($asignacion['id_docente'] ?? '') ? ' selected' : '') . '>' . escapar($texto_opcion) . '</option>';
    }
    $filas .= '</select> <button type="submit" class="boton-tabla">Guardar</button></form></td>'
        . '<td><a class="boton-tabla" href="captura.php?a=' . escapar($asignacion['id_asignacion']) . '">Capturar</a></td></tr>';
}

$materias = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Materia</th><th>Docente</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">El grupo aún no tiene materias.</p>';
$materias .= '<form method="post" action="grupos.php" class="form-en-linea">' . csrf_campo()
    . '<input type="hidden" name="g" value="' . escapar($id_grupo) . '"><input type="hidden" name="accion" value="crear_asignaciones">'
    . '<button type="submit" class="boton-tabla">Agregar las materias del semestre ' . escapar((string) $grupo['semestre']) . '</button></form>';

$alumnos = datos_alumnos_grupo($token, $id_grupo);
$lista = '';
foreach ($alumnos as $alumno) {
    $lista .= '<tr><td>' . escapar($alumno['matricula']) . '</td><td>' . escapar($alumno['apellidos'] . ', ' . $alumno['nombre']) . '</td>'
        . '<td><a class="boton-tabla" href="panel.php?alumno=' . escapar($alumno['id_alumno']) . '">Ver</a></td></tr>';
}
$tabla_alumnos = $lista !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Matrícula</th><th>Alumno</th><th></th></tr></thead><tbody>' . $lista . '</tbody></table></div>'
    : '<p class="panel-vacio">Sin alumnos en este grupo.</p>';

$titulo = $grupo['semestre'] . '° ' . $grupo['nombre'] . ' · ' . $grupo['turno'];
portal_render($titulo, 'grupos', '<div class="contenedor"><a class="boton-volver" href="grupos.php">← Todos los grupos</a>'
    . tarjeta($titulo . ' — ciclo ' . ($ciclo['nombre'] ?? ''), '<p class="panel-contexto">' . count($alumnos) . ' alumnos · aula ' . escapar($grupo['aulas']['nombre'] ?? '—') . '</p>')
    . tarjeta('Materias y docentes', $materias)
    . tarjeta('Alumnos', $tabla_alumnos) . '</div>');
