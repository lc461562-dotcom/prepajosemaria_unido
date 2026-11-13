<?php
declare(strict_types=1);

/** Grupos del plantel: alumnos, materias y docentes asignados (administración). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['administrativo']);

$gid = campo('g', 40, 'get') ?: campo('g', 40);
$gid = es_uuid($gid) ? $gid : '';

function por_ok(array $r): bool
{
    return $r['status'] >= 200 && $r['status'] < 300;
}

/* ---------------------------- Acciones ---------------------------- */
if ($gid !== '' && portal_validar_post()) {
    $accion = campo('accion', 30);
    $volver = 'grupos.php?g=' . rawurlencode($gid);

    if ($accion === 'crear_asignaciones') {
        $g = sb_rest('GET', 'grupos', ['select' => 'semestre', 'id' => 'eq.' . $gid, 'limit' => 1], null, $token);
        $sem = (int) ($g['data'][0]['semestre'] ?? 0);
        $m = sb_rest('GET', 'materias', ['select' => 'id', 'semestre' => 'eq.' . $sem, 'activa' => 'eq.true'], null, $token);

        if ($sem === 0 || $m['status'] !== 200 || empty($m['data'])) {
            flash('error', 'No hay materias activas de ese semestre en el plan de estudios.');
        } else {
            $filas = array_map(static fn($x) => ['grupo_id' => $gid, 'materia_id' => $x['id']], $m['data']);
            $r = sb_rest('POST', 'asignaciones', ['on_conflict' => 'grupo_id,materia_id'], $filas, $token, false,
                'resolution=ignore-duplicates,return=minimal');
            flash(por_ok($r) ? 'ok' : 'error', por_ok($r) ? 'Materias del semestre agregadas al grupo.' : 'No se pudo: ' . http_mensaje($r));
        }
    } elseif ($accion === 'docente') {
        $asig = campo('asignacion', 40);
        $doc = campo('docente', 40);
        if (!es_uuid($asig) || ($doc !== '' && !es_uuid($doc))) {
            flash('error', 'Datos no válidos.');
        } else {
            $r = sb_rest('PATCH', 'asignaciones', ['id' => 'eq.' . $asig, 'grupo_id' => 'eq.' . $gid],
                ['docente_id' => $doc === '' ? null : $doc], $token, false, 'return=minimal');
            flash(por_ok($r) ? 'ok' : 'error', por_ok($r) ? 'Docente actualizado.' : 'No se pudo: ' . http_mensaje($r));
        }
    }
    redirigir($volver);
}

/* ---------------------------- Lista ---------------------------- */
if ($gid === '') {
    $r = sb_rest('GET', 'grupos', [
        'select' => 'id,semestre,nombre,turno,aulas(nombre),ciclos_escolares(nombre,activo),alumno_grupo(count)',
        'order'  => 'ciclo_id.desc,semestre.asc,nombre.asc',
    ], null, $token);

    $filas = '';
    foreach (($r['status'] === 200 && is_array($r['data']) ? $r['data'] : []) as $g) {
        $c = is_array($g['ciclos_escolares'] ?? null) ? $g['ciclos_escolares'] : [];
        $n = (int) ($g['alumno_grupo'][0]['count'] ?? 0);
        $filas .= '<tr><td>' . e($g['semestre'] . '° ' . $g['nombre']) . '</td><td>' . e($g['turno']) . '</td>'
            . '<td>' . e($c['nombre'] ?? '') . (!empty($c['activo']) ? ' <span class="etiqueta-activa">activo</span>' : '') . '</td>'
            . '<td>' . e($g['aulas']['nombre'] ?? '—') . '</td><td class="num">' . $n . '</td>'
            . '<td><a class="boton-tabla" href="grupos.php?g=' . e($g['id']) . '">Abrir</a></td></tr>';
    }

    $tabla = $filas !== ''
        ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Grupo</th><th>Turno</th><th>Ciclo</th><th>Aula</th><th class="num">Alumnos</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
        : '<p class="panel-vacio">No hay grupos. Se crean desde Supabase (ver docs/instalacion.md).</p>';

    portal_render('Grupos y materias', 'grupos', '<div class="contenedor">' . tarjeta('Grupos', $tabla) . '</div>');
}

/* ---------------------------- Detalle ---------------------------- */
$g = sb_rest('GET', 'grupos', [
    'select' => 'id,semestre,nombre,turno,aulas(nombre),ciclos_escolares(nombre,activo)', 'id' => 'eq.' . $gid, 'limit' => 1,
], null, $token);

if ($g['status'] !== 200 || empty($g['data'][0])) {
    flash('error', 'No se encontró el grupo.');
    redirigir('grupos.php');
}
$grupo = $g['data'][0];
$ciclo = is_array($grupo['ciclos_escolares'] ?? null) ? $grupo['ciclos_escolares'] : [];

$docs = sb_rest('GET', 'docentes', ['select' => 'persona_id,personas(nombre,apellido_paterno,apellido_materno)', 'activo' => 'eq.true'], null, $token);
$opciones_doc = ['' => '— Sin docente —'];
foreach (($docs['status'] === 200 && is_array($docs['data']) ? $docs['data'] : []) as $d) {
    $p = is_array($d['personas'] ?? null) ? $d['personas'] : [];
    $opciones_doc[(string) $d['persona_id']] = trim(apellidos_de($p) . ', ' . ($p['nombre'] ?? ''), ', ');
}
asort($opciones_doc);

$as = sb_rest('GET', 'asignaciones', [
    'select' => 'id,docente_id,materias(nombre,clave)', 'grupo_id' => 'eq.' . $gid,
], null, $token);
$asignaciones = $as['status'] === 200 && is_array($as['data']) ? $as['data'] : [];
usort($asignaciones, static fn($a, $b) => strcasecmp((string) ($a['materias']['nombre'] ?? ''), (string) ($b['materias']['nombre'] ?? '')));

$filas = '';
foreach ($asignaciones as $a) {
    $filas .= '<tr><td>' . e($a['materias']['nombre'] ?? '—') . '</td>'
        . '<td><form method="post" action="grupos.php" class="form-en-linea">' . csrf_campo()
        . '<input type="hidden" name="g" value="' . e($gid) . '"><input type="hidden" name="accion" value="docente">'
        . '<input type="hidden" name="asignacion" value="' . e($a['id']) . '">'
        . '<select name="docente" aria-label="Docente de ' . e($a['materias']['nombre'] ?? '') . '">';
    foreach ($opciones_doc as $val => $txt) {
        $filas .= '<option value="' . e((string) $val) . '"' . ((string) $val === (string) ($a['docente_id'] ?? '') ? ' selected' : '') . '>' . e($txt) . '</option>';
    }
    $filas .= '</select> <button type="submit" class="boton-tabla">Guardar</button></form></td>'
        . '<td><a class="boton-tabla" href="captura.php?a=' . e($a['id']) . '">Capturar</a></td></tr>';
}

$materias = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Materia</th><th>Docente</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">El grupo aún no tiene materias.</p>';
$materias .= '<form method="post" action="grupos.php" class="form-en-linea">' . csrf_campo()
    . '<input type="hidden" name="g" value="' . e($gid) . '"><input type="hidden" name="accion" value="crear_asignaciones">'
    . '<button type="submit" class="boton-tabla">Agregar las materias del semestre ' . e((string) $grupo['semestre']) . '</button></form>';

$alumnos = datos_alumnos_grupo($token, $gid);
$lista = '';
foreach ($alumnos as $al) {
    $lista .= '<tr><td>' . e($al['matricula']) . '</td><td>' . e($al['apellidos'] . ', ' . $al['nombre']) . '</td>'
        . '<td><a class="boton-tabla" href="panel.php?alumno=' . e($al['id']) . '">Ver</a></td></tr>';
}
$tabla_al = $lista !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Matrícula</th><th>Alumno</th><th></th></tr></thead><tbody>' . $lista . '</tbody></table></div>'
    : '<p class="panel-vacio">Sin alumnos en este grupo.</p>';

$titulo = $grupo['semestre'] . '° ' . $grupo['nombre'] . ' · ' . $grupo['turno'];
portal_render($titulo, 'grupos', '<div class="contenedor"><a class="boton-volver" href="grupos.php">← Todos los grupos</a>'
    . tarjeta($titulo . ' — ciclo ' . ($ciclo['nombre'] ?? ''), '<p class="panel-contexto">' . count($alumnos) . ' alumnos · aula ' . e($grupo['aulas']['nombre'] ?? '—') . '</p>')
    . tarjeta('Materias y docentes', $materias)
    . tarjeta('Alumnos', $tabla_al) . '</div>');
