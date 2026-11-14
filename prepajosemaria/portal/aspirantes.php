<?php
declare(strict_types=1);

/** Aspirantes que llegan del formulario «Apartar lugar»: seguimiento y conversión a alumno. */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio(['administrativo']);

const ESTADOS_ASPIRANTE = [
    'nuevo' => 'Nuevo', 'contactado' => 'Contactado', 'documentos_pendientes' => 'Documentos pendientes',
    'inscrito' => 'Inscrito', 'descartado' => 'Descartado',
];

$id_aspirante = campo('id_aspirante', 40, 'get') ?: campo('id_aspirante', 40);
$id_aspirante = es_uuid($id_aspirante) ? $id_aspirante : '';

/** Medios de contacto: id_canal_contacto => nombre. */
function opciones_canales(string $token): array
{
    $respuesta = supabase_consulta('GET', 'canales_contacto', ['select' => 'id_canal_contacto,nombre', 'order' => 'nombre.asc'], null, $token);
    $opciones = ['' => '—'];
    foreach (($respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : []) as $canal) {
        $opciones[(string) $canal['id_canal_contacto']] = (string) $canal['nombre'];
    }
    return $opciones;
}

/* ---- Guardar seguimiento ---- */
// El estado y las notas generales van en aspirantes. Cada llamada, mensaje o
// visita se guarda como una fila de seguimientos_aspirante: de ahí salen el
// último contacto y la fecha del próximo (no se guardan dos veces).
if ($id_aspirante !== '' && portal_validar_post()) {
    $estado = campo('estado', 30);
    $estado_anterior = campo('estado_anterior', 30);
    $id_canal_contacto = campo('id_canal_contacto', 6);
    $notas_contacto = campo('notas_contacto', 2000);
    $fecha_proximo_contacto = campo('fecha_proximo_contacto', 10);
    $hay_contacto = $notas_contacto !== '';

    if (!isset(ESTADOS_ASPIRANTE[$estado])
        || ($fecha_proximo_contacto !== '' && !fecha_valida($fecha_proximo_contacto))
        || ($hay_contacto && !ctype_digit($id_canal_contacto))) {
        flash('error', 'Revisa el estado, el medio de contacto y la fecha.');
        redirigir('aspirantes.php?id_aspirante=' . rawurlencode($id_aspirante));
    }

    $respuesta = supabase_consulta('PATCH', 'aspirantes', ['id_aspirante' => 'eq.' . $id_aspirante], [
        'estado' => $estado,
        'notas'  => campo('notas', 2000) ?: null,
    ], $token, false, 'return=minimal');

    if ($respuesta['status'] < 300 && $hay_contacto) {
        $respuesta = supabase_consulta('POST', 'seguimientos_aspirante', [], [[
            'id_aspirante'           => $id_aspirante,
            'id_canal_contacto'      => (int) $id_canal_contacto,
            'notas'                  => $notas_contacto,
            'estado_anterior'        => isset(ESTADOS_ASPIRANTE[$estado_anterior]) ? $estado_anterior : null,
            'estado_nuevo'           => $estado,
            'fecha_proximo_contacto' => $fecha_proximo_contacto ?: null,
            'id_registrado_por'      => $usuario['id_perfil'],
        ]], $token, false, 'return=minimal');
    }

    flash($respuesta['status'] < 300 ? 'ok' : 'error', $respuesta['status'] < 300 ? 'Seguimiento guardado.' : 'No se pudo guardar: ' . http_mensaje($respuesta));
    redirigir('aspirantes.php?id_aspirante=' . rawurlencode($id_aspirante));
}

/* ---- Detalle ---- */
if ($id_aspirante !== '') {
    $respuesta = supabase_consulta('GET', 'vista_aspirantes', ['select' => '*', 'id_aspirante' => 'eq.' . $id_aspirante, 'limit' => 1], null, $token);
    if ($respuesta['status'] !== 200 || empty($respuesta['data'][0])) {
        flash('error', 'No se encontró al aspirante.');
        redirigir('aspirantes.php');
    }
    $aspirante = $respuesta['data'][0];

    $datos = '<dl class="ficha-datos">'
        . dato('Folio', $aspirante['folio'] ?? '') . dato('Registrado', fecha_mx(substr((string) ($aspirante['creado_en'] ?? ''), 0, 10)))
        . dato('Aspirante', trim(($aspirante['nombre'] ?? '') . ' ' . ($aspirante['apellidos'] ?? '')))
        . dato('Teléfono', $aspirante['telefono'] ?? '') . dato('Correo', $aspirante['correo'] ?? '')
        . dato('Fecha de nacimiento', fecha_mx($aspirante['fecha_nacimiento'] ?? null))
        . dato('Ciclo / grado de interés', ($aspirante['ciclo_interes'] ?? '—') . (!empty($aspirante['grado_interes']) ? ' · ' . $aspirante['grado_interes'] . '°' : ''))
        . dato('Colegio de procedencia', $aspirante['colegio'] ?? '')
        . dato('Tutor', trim(($aspirante['tutor_nombre'] ?? '') . (!empty($aspirante['tutor_telefono']) ? ' · ' . $aspirante['tutor_telefono'] : '')))
        . dato('Mensaje', $aspirante['mensaje'] ?? '')
        . '</dl>';

    $form = '<form method="post" action="aspirantes.php" class="formulario-portal">' . csrf_campo()
        . '<input type="hidden" name="id_aspirante" value="' . escapar($id_aspirante) . '">'
        . '<input type="hidden" name="estado_anterior" value="' . escapar((string) ($aspirante['estado'] ?? '')) . '">'
        . select_form('estado', 'Estado', ESTADOS_ASPIRANTE, (string) ($aspirante['estado'] ?? 'nuevo'))
        . '<label for="notas">Notas generales</label><textarea id="notas" name="notas" rows="3" maxlength="2000">' . escapar($aspirante['notas'] ?? '') . '</textarea>'
        . '<h3>Registrar un contacto (opcional)</h3>'
        . select_form('id_canal_contacto', 'Medio de contacto', opciones_canales($token))
        . '<label for="notas_contacto">¿Qué se habló?</label><textarea id="notas_contacto" name="notas_contacto" rows="3" maxlength="2000"></textarea>'
        . campo_form('fecha_proximo_contacto', 'Próximo contacto', '', 'date')
        . '<button type="submit" class="boton">Guardar seguimiento</button></form>';

    $historial = supabase_consulta('GET', 'seguimientos_aspirante', [
        'select'       => 'fecha,notas,estado_nuevo,fecha_proximo_contacto,canales_contacto(nombre)',
        'id_aspirante' => 'eq.' . $id_aspirante,
        'order'        => 'fecha.desc',
    ], null, $token);
    $filas_historial = '';
    foreach (($historial['status'] === 200 && is_array($historial['data']) ? $historial['data'] : []) as $contacto) {
        $filas_historial .= '<tr><td>' . escapar(fecha_mx(substr((string) ($contacto['fecha'] ?? ''), 0, 10))) . '</td>'
            . '<td>' . escapar($contacto['canales_contacto']['nombre'] ?? '—') . '</td>'
            . '<td>' . escapar($contacto['notas'] ?? '') . '</td>'
            . '<td>' . escapar(ESTADOS_ASPIRANTE[$contacto['estado_nuevo'] ?? ''] ?? '—') . '</td>'
            . '<td>' . escapar(fecha_mx($contacto['fecha_proximo_contacto'] ?? null)) . '</td></tr>';
    }
    $tabla_historial = $filas_historial !== ''
        ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Fecha</th><th>Medio</th><th>Notas</th><th>Estado</th><th>Próximo contacto</th></tr></thead><tbody>' . $filas_historial . '</tbody></table></div>'
        : '<p class="panel-vacio">Aún no hay contactos registrados.</p>';

    $convertir = !empty($aspirante['id_alumno'])
        ? '<p><a class="boton-tabla" href="panel.php?alumno=' . escapar($aspirante['id_alumno']) . '">Ver expediente del alumno</a></p>'
        : '<p><a class="boton-tabla" href="alumno_nuevo.php?asp=' . escapar($id_aspirante) . '">Inscribir: crear alumno con estos datos</a></p>';

    portal_render('Aspirante', 'aspirantes', '<div class="contenedor"><a class="boton-volver" href="aspirantes.php">← Aspirantes</a>'
        . tarjeta('Aspirante', $datos . $convertir) . tarjeta('Seguimiento', $form) . tarjeta('Historial de contactos', $tabla_historial) . '</div>');
}

/* ---- Lista ---- */
$filtro = campo('estado', 20, 'get');
$busqueda = campo('q', 60, 'get');
$consulta = ['select' => 'id_aspirante,folio,nombre,apellidos,telefono,grado_interes,estado,fecha_proximo_contacto,creado_en', 'order' => 'creado_en.desc', 'limit' => 200];
if (isset(ESTADOS_ASPIRANTE[$filtro])) {
    $consulta['estado'] = 'eq.' . $filtro;
}
$limpia = preg_replace('/[^\p{L}\p{N} .\-]/u', '', $busqueda) ?? '';
if ($limpia !== '') {
    $consulta['or'] = '(nombre.ilike.*' . $limpia . '*,apellidos.ilike.*' . $limpia . '*,telefono.ilike.*' . $limpia . '*,folio.ilike.*' . $limpia . '*)';
}

$respuesta = supabase_consulta('GET', 'vista_aspirantes', $consulta, null, $token);
$filas = '';
foreach (($respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : []) as $aspirante) {
    $filas .= '<tr><td>' . escapar($aspirante['folio'] ?? '—') . '</td>'
        . '<td>' . escapar(trim(($aspirante['nombre'] ?? '') . ' ' . ($aspirante['apellidos'] ?? ''))) . '</td>'
        . '<td>' . escapar($aspirante['telefono'] ?? '') . '</td><td>' . escapar(($aspirante['grado_interes'] ?? '') !== '' ? $aspirante['grado_interes'] . '°' : '—') . '</td>'
        . '<td><span class="estado estado-' . escapar($aspirante['estado']) . '">' . escapar(ESTADOS_ASPIRANTE[$aspirante['estado']] ?? $aspirante['estado']) . '</span></td>'
        . '<td>' . escapar(fecha_mx($aspirante['fecha_proximo_contacto'] ?? null)) . '</td>'
        . '<td><a class="boton-tabla" href="aspirantes.php?id_aspirante=' . escapar($aspirante['id_aspirante']) . '">Abrir</a></td></tr>';
}

$opciones_estado = ['' => 'Todos'] + ESTADOS_ASPIRANTE;
$barra = '<form method="get" action="aspirantes.php" class="barra-filtro">'
    . '<label for="q">Buscar</label><input type="search" id="q" name="q" value="' . escapar($busqueda) . '" placeholder="Nombre, teléfono o folio">'
    . select_form('estado', 'Estado', $opciones_estado, $filtro) . '<button type="submit" class="boton-tabla">Filtrar</button></form>';

$tabla = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Folio</th><th>Aspirante</th><th>Teléfono</th><th>Grado</th><th>Estado</th><th>Próx. contacto</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">No hay aspirantes con ese criterio.</p>';

portal_render('Aspirantes', 'aspirantes', '<div class="contenedor">' . tarjeta('Aspirantes', $barra . $tabla) . '</div>');
