<?php
declare(strict_types=1);

/** Alta de un alumno (administración). Opcionalmente parte de un aspirante. */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';
require __DIR__ . '/app/altas.php';

[$usuario, $token] = portal_inicio(['administrativo']);

if (!servicio_listo()) {
    portal_render('Alta de alumno', 'alta', aviso_sin_servicio());
}

$aspId = campo('asp', 40, 'get') ?: campo('asp', 40);
$aspId = es_uuid($aspId) ? $aspId : '';
$valores = array_fill_keys(['matricula', 'nombre', 'apellidos', 'curp', 'fecha_nacimiento', 'correo', 'telefono', 'calle', 'numero', 'colonia', 'municipio', 'estado', 'cp', 'grupo_id', 'tutor_nombre', 'tutor_apellidos', 'tutor_telefono', 'parentesco'], '');

if ($aspId !== '' && $_SERVER['REQUEST_METHOD'] !== 'POST') {
    $r = sb_rest('GET', 'aspirantes', ['select' => '*', 'id' => 'eq.' . $aspId, 'limit' => 1], null, $token);
    if ($r['status'] === 200 && !empty($r['data'][0])) {
        $a = $r['data'][0];
        $valores['nombre'] = (string) ($a['nombre'] ?? '');
        $valores['apellidos'] = (string) ($a['apellidos'] ?? '');
        $valores['correo'] = (string) ($a['correo'] ?? '');
        $valores['fecha_nacimiento'] = (string) ($a['fecha_nacimiento'] ?? '');
        $valores['tutor_nombre'] = (string) ($a['tutor_nombre'] ?? '');
        $valores['tutor_telefono'] = (string) ($a['tutor_telefono'] ?? '');
    }
}

header('Cache-Control: no-store');
$resultado = '';

if (portal_validar_post()) {
    foreach ($valores as $k => $_) {
        $valores[$k] = campo($k, 120);
    }

    $r = alta_alumno($valores, $usuario);

    if ($r['ok']) {
        if ($aspId !== '') {
            srv('PATCH', 'aspirantes', ['id' => 'eq.' . $aspId], [
                'estado' => 'inscrito', 'persona_id' => $r['id'], 'alumno_id' => $r['id'],
                'convertido_en' => gmdate('c'),
            ], 'return=minimal');
        }
        $resultado = '<div class="credenciales"><h3>Alumno registrado</h3>'
            . '<p>Entrega estos datos al alumno. <strong>La contraseña solo se muestra ahora</strong>; en su primer acceso se le pedirá cambiarla.</p>'
            . '<dl class="ficha-datos">'
            . dato('Matrícula (usuario)', $r['matricula']) . dato('Contraseña temporal', $r['clave'])
            . '</dl>'
            . ($r['aviso'] ? '<p class="aviso aviso-info">' . e($r['aviso']) . '</p>' : '')
            . '<p><a class="boton-tabla" href="panel.php?alumno=' . e($r['id']) . '">Ver expediente</a> '
            . '<a class="boton-tabla" href="alumno_nuevo.php">Registrar otro</a></p></div>';
        $valores = array_map(static fn() => '', $valores);
    } else {
        flash('error', (string) $r['error']);
    }
}

$parentescos = ['' => '—', 'Madre' => 'Madre', 'Padre' => 'Padre', 'Tutor legal' => 'Tutor legal', 'Abuelo/a' => 'Abuelo/a', 'Hermano/a' => 'Hermano/a', 'Otro' => 'Otro'];

$form = '<form method="post" action="alumno_nuevo.php" class="formulario-portal formulario-doble" autocomplete="off">' . csrf_campo()
    . '<input type="hidden" name="asp" value="' . e($aspId) . '">'
    . '<fieldset><legend>Alumno</legend>'
    . campo_form('matricula', 'Matrícula *', $valores['matricula'], 'text', 'required maxlength="20" placeholder="26-0004"')
    . campo_form('nombre', 'Nombre(s) *', $valores['nombre'], 'text', 'required maxlength="120"')
    . campo_form('apellidos', 'Apellidos *', $valores['apellidos'], 'text', 'required maxlength="120"')
    . campo_form('curp', 'CURP', $valores['curp'], 'text', 'maxlength="18" pattern="[A-Za-z]{4}[0-9]{6}[HMXhmx][A-Za-z]{2}[A-Za-z]{3}[A-Za-z0-9][0-9]"')
    . campo_form('fecha_nacimiento', 'Fecha de nacimiento', $valores['fecha_nacimiento'], 'date', 'max="' . e(date('Y-m-d')) . '"')
    . campo_form('correo', 'Correo personal', $valores['correo'], 'email', 'maxlength="120"')
    . campo_form('telefono', 'Teléfono (10 dígitos)', $valores['telefono'], 'tel', 'maxlength="20"')
    . '</fieldset><fieldset><legend>Domicilio (opcional)</legend>'
    . campo_form('calle', 'Calle', $valores['calle'], 'text', 'maxlength="120"')
    . campo_form('numero', 'Número', $valores['numero'], 'text', 'maxlength="20"')
    . campo_form('colonia', 'Colonia', $valores['colonia'], 'text', 'maxlength="120"')
    . campo_form('municipio', 'Municipio', $valores['municipio'], 'text', 'maxlength="120"')
    . campo_form('estado', 'Estado', $valores['estado'], 'text', 'maxlength="120"')
    . campo_form('cp', 'Código postal', $valores['cp'], 'text', 'maxlength="5" pattern="[0-9]{5}"')
    . '</fieldset><fieldset><legend>Escolar</legend>'
    . select_form('grupo_id', 'Grupo (ciclo activo)', opciones_grupos($token), $valores['grupo_id'])
    . '</fieldset><fieldset><legend>Tutor (opcional)</legend>'
    . campo_form('tutor_nombre', 'Nombre(s)', $valores['tutor_nombre'], 'text', 'maxlength="120"')
    . campo_form('tutor_apellidos', 'Apellidos', $valores['tutor_apellidos'], 'text', 'maxlength="120"')
    . campo_form('tutor_telefono', 'Teléfono (10 dígitos)', $valores['tutor_telefono'], 'tel', 'maxlength="20"')
    . select_form('parentesco', 'Parentesco', $parentescos, $valores['parentesco'])
    . '</fieldset>'
    . '<p class="ayuda-campo">Se crea la cuenta del alumno con su matrícula como usuario y una contraseña temporal.</p>'
    . '<button type="submit" class="boton">Registrar alumno</button></form>';

portal_render('Alta de alumno', 'alta', '<div class="contenedor">' . $resultado . tarjeta('Alta de alumno', $form) . '</div>');
