<?php
declare(strict_types=1);

/** Aspirantes que llegan del formulario «Apartar lugar»: seguimiento y conversión a alumno. */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['administrativo']);

const ESTADOS_ASPIRANTE = [
    'nuevo' => 'Nuevo', 'contactado' => 'Contactado', 'documentos' => 'Entregó documentos',
    'inscrito' => 'Inscrito', 'descartado' => 'Descartado',
];

$id = campo('id', 40, 'get') ?: campo('id', 40);
$id = es_uuid($id) ? $id : '';

/* ---- Guardar seguimiento ---- */
if ($id !== '' && portal_validar_post()) {
    $estado = campo('estado', 20);
    $ultimo = campo('ultimo_contacto_en', 10);
    $proximo = campo('proximo_contacto_en', 10);

    if (!isset(ESTADOS_ASPIRANTE[$estado]) || ($ultimo !== '' && !fecha_valida($ultimo)) || ($proximo !== '' && !fecha_valida($proximo))) {
        flash('error', 'Revisa el estado y las fechas.');
    } else {
        $r = sb_rest('PATCH', 'aspirantes', ['id' => 'eq.' . $id], [
            'estado'              => $estado,
            'notas'               => campo('notas', 2000) ?: null,
            'ultimo_contacto_en'  => $ultimo ?: null,
            'proximo_contacto_en' => $proximo ?: null,
        ], $token, false, 'return=minimal');
        flash($r['status'] < 300 ? 'ok' : 'error', $r['status'] < 300 ? 'Seguimiento guardado.' : 'No se pudo guardar: ' . http_mensaje($r));
    }
    redirigir('aspirantes.php?id=' . rawurlencode($id));
}

/* ---- Detalle ---- */
if ($id !== '') {
    $r = sb_rest('GET', 'vista_aspirantes', ['select' => '*', 'id' => 'eq.' . $id, 'limit' => 1], null, $token);
    if ($r['status'] !== 200 || empty($r['data'][0])) {
        flash('error', 'No se encontró al aspirante.');
        redirigir('aspirantes.php');
    }
    $a = $r['data'][0];

    $datos = '<dl class="ficha-datos">'
        . dato('Folio', $a['folio'] ?? '') . dato('Registrado', fecha_mx(substr((string) ($a['creado_en'] ?? ''), 0, 10)))
        . dato('Aspirante', trim(($a['nombre'] ?? '') . ' ' . ($a['apellidos'] ?? '')))
        . dato('Teléfono', $a['telefono'] ?? '') . dato('Correo', $a['correo'] ?? '')
        . dato('Fecha de nacimiento', fecha_mx($a['fecha_nacimiento'] ?? null))
        . dato('Ciclo / grado de interés', ($a['ciclo_interes'] ?? '—') . (!empty($a['grado_interes']) ? ' · ' . $a['grado_interes'] . '°' : ''))
        . dato('Colegio de procedencia', $a['colegio'] ?? '')
        . dato('Tutor', trim(($a['tutor_nombre'] ?? '') . (!empty($a['tutor_telefono']) ? ' · ' . $a['tutor_telefono'] : '')))
        . dato('Mensaje', $a['mensaje'] ?? '')
        . '</dl>';

    $form = '<form method="post" action="aspirantes.php" class="formulario-portal">' . csrf_campo()
        . '<input type="hidden" name="id" value="' . e($id) . '">'
        . select_form('estado', 'Estado', ESTADOS_ASPIRANTE, (string) ($a['estado'] ?? 'nuevo'))
        . campo_form('ultimo_contacto_en', 'Último contacto', (string) ($a['ultimo_contacto_en'] ?? ''), 'date')
        . campo_form('proximo_contacto_en', 'Próximo contacto', (string) ($a['proximo_contacto_en'] ?? ''), 'date')
        . '<label for="notas">Notas</label><textarea id="notas" name="notas" rows="4" maxlength="2000">' . e($a['notas'] ?? '') . '</textarea>'
        . '<button type="submit" class="boton">Guardar seguimiento</button></form>';

    $convertir = !empty($a['alumno_id'])
        ? '<p><a class="boton-tabla" href="panel.php?alumno=' . e($a['alumno_id']) . '">Ver expediente del alumno</a></p>'
        : '<p><a class="boton-tabla" href="alumno_nuevo.php?asp=' . e($id) . '">Inscribir: crear alumno con estos datos</a></p>';

    portal_render('Aspirante', 'aspirantes', '<div class="contenedor"><a class="boton-volver" href="aspirantes.php">← Aspirantes</a>'
        . tarjeta('Aspirante', $datos . $convertir) . tarjeta('Seguimiento', $form) . '</div>');
}

/* ---- Lista ---- */
$filtro = campo('estado', 20, 'get');
$busqueda = campo('q', 60, 'get');
$consulta = ['select' => 'id,folio,nombre,apellidos,telefono,grado_interes,estado,proximo_contacto_en,creado_en', 'order' => 'creado_en.desc', 'limit' => 200];
if (isset(ESTADOS_ASPIRANTE[$filtro])) {
    $consulta['estado'] = 'eq.' . $filtro;
}
$limpia = preg_replace('/[^\p{L}\p{N} .\-]/u', '', $busqueda) ?? '';
if ($limpia !== '') {
    $consulta['or'] = '(nombre.ilike.*' . $limpia . '*,apellidos.ilike.*' . $limpia . '*,telefono.ilike.*' . $limpia . '*,folio.ilike.*' . $limpia . '*)';
}

$r = sb_rest('GET', 'vista_aspirantes', $consulta, null, $token);
$filas = '';
foreach (($r['status'] === 200 && is_array($r['data']) ? $r['data'] : []) as $a) {
    $filas .= '<tr><td>' . e($a['folio'] ?? '—') . '</td>'
        . '<td>' . e(trim(($a['nombre'] ?? '') . ' ' . ($a['apellidos'] ?? ''))) . '</td>'
        . '<td>' . e($a['telefono'] ?? '') . '</td><td>' . e(($a['grado_interes'] ?? '') !== '' ? $a['grado_interes'] . '°' : '—') . '</td>'
        . '<td><span class="estado estado-' . e($a['estado']) . '">' . e(ESTADOS_ASPIRANTE[$a['estado']] ?? $a['estado']) . '</span></td>'
        . '<td>' . e(fecha_mx($a['proximo_contacto_en'] ?? null)) . '</td>'
        . '<td><a class="boton-tabla" href="aspirantes.php?id=' . e($a['id']) . '">Abrir</a></td></tr>';
}

$opc = ['' => 'Todos'] + ESTADOS_ASPIRANTE;
$barra = '<form method="get" action="aspirantes.php" class="barra-filtro">'
    . '<label for="q">Buscar</label><input type="search" id="q" name="q" value="' . e($busqueda) . '" placeholder="Nombre, teléfono o folio">'
    . select_form('estado', 'Estado', $opc, $filtro) . '<button type="submit" class="boton-tabla">Filtrar</button></form>';

$tabla = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Folio</th><th>Aspirante</th><th>Teléfono</th><th>Grado</th><th>Estado</th><th>Próx. contacto</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">No hay aspirantes con ese criterio.</p>';

portal_render('Aspirantes', 'aspirantes', '<div class="contenedor">' . tarjeta('Aspirantes', $barra . $tabla) . '</div>');
