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

$id_aspirante = campo('asp', 40, 'get') ?: campo('asp', 40);
$id_aspirante = es_uuid($id_aspirante) ? $id_aspirante : '';
$valores = array_fill_keys(['matricula', 'nombre', 'apellido_paterno', 'apellido_materno', 'curp', 'fecha_nacimiento', 'correo', 'telefono', 'calle', 'numero', 'colonia', 'municipio', 'estado', 'cp', 'id_grupo', 'tutor_nombre', 'tutor_apellido_paterno', 'tutor_apellido_materno', 'tutor_telefono', 'parentesco'], '');

// El aspirante ya es una persona en la base: sus datos se precargan y, al
// guardar, se reutiliza esa misma persona (no se duplica).
$aspirante = null;
if ($id_aspirante !== '') {
    $respuesta = supabase_consulta('GET', 'vista_aspirantes', ['select' => '*', 'id_aspirante' => 'eq.' . $id_aspirante, 'limit' => 1], null, $token);
    $aspirante = $respuesta['status'] === 200 && !empty($respuesta['data'][0]) ? $respuesta['data'][0] : null;
    if ($aspirante === null || !empty($aspirante['id_alumno'])) {
        flash('error', $aspirante === null ? 'No se encontró al aspirante.' : 'Ese aspirante ya es alumno.');
        redirigir('aspirantes.php' . ($aspirante !== null ? '?id_aspirante=' . rawurlencode($id_aspirante) : ''));
    }
    if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
        foreach (['nombre', 'apellido_paterno', 'apellido_materno', 'correo', 'fecha_nacimiento', 'telefono'] as $nombre_campo) {
            $valores[$nombre_campo] = (string) ($aspirante[$nombre_campo] ?? '');
        }
    }
}

header('Cache-Control: no-store');
$resultado = '';

if (portal_validar_post()) {
    foreach ($valores as $nombre_campo => $_) {
        $valores[$nombre_campo] = campo($nombre_campo, 120);
    }

    $respuesta = alta_alumno($valores + ['id_aspirante' => $id_aspirante], $usuario);

    if ($respuesta['ok']) {
        $resultado = '<div class="credenciales"><h3>Alumno registrado</h3>'
            . '<p>Entrega estos datos al alumno. <strong>La contraseña solo se muestra ahora</strong>; en su primer acceso se le pedirá cambiarla.</p>'
            . '<dl class="ficha-datos">'
            . dato('Matrícula (usuario)', $respuesta['matricula']) . dato('Contraseña temporal', $respuesta['clave'])
            . '</dl>'
            . ($respuesta['aviso'] ? '<p class="aviso aviso-info">' . escapar($respuesta['aviso']) . '</p>' : '')
            . '<p><a class="boton-tabla" href="panel.php?alumno=' . escapar($respuesta['id_alumno']) . '">Ver expediente</a> '
            . '<a class="boton-tabla" href="alumno_nuevo.php">Registrar otro</a></p></div>';
        $valores = array_map(static fn() => '', $valores);
    } else {
        flash('error', (string) $respuesta['error']);
    }
}

$parentescos = ['' => '—', 'Madre' => 'Madre', 'Padre' => 'Padre', 'Tutor legal' => 'Tutor legal', 'Abuelo/a' => 'Abuelo/a', 'Hermano/a' => 'Hermano/a', 'Otro' => 'Otro'];

$form = '<form method="post" action="alumno_nuevo.php" class="formulario-portal formulario-doble" autocomplete="off">' . csrf_campo()
    . '<input type="hidden" name="asp" value="' . escapar($id_aspirante) . '">'
    . '<fieldset><legend>Alumno</legend>'
    . campo_form('matricula', 'Matrícula *', $valores['matricula'], 'text', 'required maxlength="20" placeholder="26-0004"')
    . campo_form('nombre', 'Nombre(s) *', $valores['nombre'], 'text', 'required maxlength="120"')
    . campo_form('apellido_paterno', 'Apellido paterno *', $valores['apellido_paterno'], 'text', 'required maxlength="120"')
    . campo_form('apellido_materno', 'Apellido materno', $valores['apellido_materno'], 'text', 'maxlength="120"')
    . campo_form('curp', 'CURP', $valores['curp'], 'text', 'maxlength="18" pattern="[A-Za-z]{4}[0-9]{6}[HMXhmx][A-Za-z]{2}[A-Za-z]{3}[A-Za-z0-9][0-9]"')
    . campo_form('fecha_nacimiento', 'Fecha de nacimiento', $valores['fecha_nacimiento'], 'date', 'max="' . escapar(date('Y-m-d')) . '"')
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
    . select_form('id_grupo', 'Grupo (ciclo activo)', opciones_grupos($token), $valores['id_grupo'])
    . '</fieldset><fieldset><legend>Tutor (opcional)</legend>'
    . (!empty($aspirante['tutor_nombre'])
        ? '<p class="ayuda-campo">El aspirante registró a <strong>' . escapar($aspirante['tutor_nombre']) . '</strong> como tutor: se vinculará automáticamente si dejas estos campos vacíos.</p>'
        : '')
    . campo_form('tutor_nombre', 'Nombre(s)', $valores['tutor_nombre'], 'text', 'maxlength="120"')
    . campo_form('tutor_apellido_paterno', 'Apellido paterno', $valores['tutor_apellido_paterno'], 'text', 'maxlength="120"')
    . campo_form('tutor_apellido_materno', 'Apellido materno', $valores['tutor_apellido_materno'], 'text', 'maxlength="120"')
    . campo_form('tutor_telefono', 'Teléfono (10 dígitos)', $valores['tutor_telefono'], 'tel', 'maxlength="20"')
    . select_form('parentesco', 'Parentesco', $parentescos, $valores['parentesco'])
    . '</fieldset>'
    . '<p class="ayuda-campo">Se crea la cuenta del alumno con su matrícula como usuario y una contraseña temporal.</p>'
    . '<button type="submit" class="boton">Registrar alumno</button></form>';

portal_render('Alta de alumno', 'alta', '<div class="contenedor">' . $resultado . tarjeta('Alta de alumno', $form) . '</div>');
