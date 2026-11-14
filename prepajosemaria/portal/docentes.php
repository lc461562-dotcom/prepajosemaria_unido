<?php
declare(strict_types=1);

/** Docentes: lista y alta (administración). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';
require __DIR__ . '/app/altas.php';

[$usuario, $token] = portal_inicio(['administrativo']);
header('Cache-Control: no-store');

$resultado = '';
$valores = ['nombre' => '', 'apellido_paterno' => '', 'apellido_materno' => '', 'correo' => '', 'cedula_profesional' => '', 'area' => ''];

if (portal_validar_post()) {
    if (!servicio_listo()) {
        flash('error', 'Falta SUPABASE_SERVICE_KEY en portal/.env.');
        redirigir('docentes.php');
    }
    if (campo('accion', 10) === 'cuenta') {
        $respuesta = es_uuid(campo('id_docente', 40)) ? cuenta_para_docente(campo('id_docente', 40), $usuario) : ['ok' => false, 'error' => 'Docente no válido.'];
        if ($respuesta['ok']) {
            $resultado = '<div class="credenciales"><h3>Cuenta creada</h3>'
                . '<p>Usuario: <strong>' . escapar($respuesta['correo']) . '</strong><br>Contraseña temporal: <strong><code>' . escapar($respuesta['clave']) . '</code></strong></p>'
                . '<p>Solo se muestra ahora. Deberá cambiarla en su primer acceso.</p></div>';
        } else {
            flash('error', (string) $respuesta['error']);
            redirigir('docentes.php');
        }
    } else {
    foreach ($valores as $nombre_campo => $_) {
        $valores[$nombre_campo] = campo($nombre_campo, 120);
    }
    $respuesta = alta_docente($valores, $usuario);
    if ($respuesta['ok']) {
        $resultado = '<div class="credenciales"><h3>Docente registrado</h3>'
            . '<p>Usuario: <strong>' . escapar(strtolower($valores['correo'])) . '</strong><br>Contraseña temporal: <strong><code>' . escapar($respuesta['clave']) . '</code></strong></p>'
            . '<p>Solo se muestra ahora. Deberá cambiarla en su primer acceso. Después asígnale materias en «Grupos y materias».</p></div>';
        $valores = array_map(static fn() => '', $valores);
    } else {
        flash('error', (string) $respuesta['error']);
    }
    }
}

$con_cuenta = [];
$respuesta_perfiles = supabase_consulta('GET', 'perfiles', ['select' => 'id_persona', 'rol' => 'eq.docente'], null, $token);
foreach (($respuesta_perfiles['status'] === 200 && is_array($respuesta_perfiles['data']) ? $respuesta_perfiles['data'] : []) as $perfil) {
    $con_cuenta[(string) $perfil['id_persona']] = true;
}

$respuesta = supabase_consulta('GET', 'docentes', [
    'select' => 'id_docente,cedula_profesional,activo,areas(nombre),personas(nombre,apellido_paterno,apellido_materno,correo)',
    'order'  => 'creado_en.asc',
], null, $token);

$filas = '';
foreach (($respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : []) as $docente) {
    $persona = is_array($docente['personas'] ?? null) ? $docente['personas'] : [];
    $filas .= '<tr><td>' . escapar(trim(apellidos_de($persona) . ', ' . ($persona['nombre'] ?? ''), ', ')) . '</td>'
        . '<td>' . escapar($persona['correo'] ?? '—') . '</td><td>' . escapar($docente['areas']['nombre'] ?? '—') . '</td>'
        . '<td>' . escapar($docente['cedula_profesional'] ?? '—') . '</td>'
        . '<td>' . (!servicio_listo() ? '' : (isset($con_cuenta[(string) $docente['id_docente']])
            ? '<form method="post" action="restablecer.php" class="form-en-linea">' . csrf_campo()
              . '<input type="hidden" name="id_persona" value="' . escapar($docente['id_docente']) . '"><input type="hidden" name="volver" value="docentes.php">'
              . '<button type="submit" class="boton-tabla">Restablecer contraseña</button></form>'
            : '<form method="post" action="docentes.php" class="form-en-linea">' . csrf_campo()
              . '<input type="hidden" name="accion" value="cuenta"><input type="hidden" name="id_docente" value="' . escapar($docente['id_docente']) . '">'
              . '<button type="submit" class="boton-tabla">Crear cuenta</button></form>')) . '</td></tr>';
}

$lista = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Docente</th><th>Correo (usuario)</th><th>Área</th><th>Cédula</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">Aún no hay docentes registrados.</p>';

$areas = ['' => '—'];
$respuesta_areas = supabase_consulta('GET', 'areas', ['select' => 'nombre', 'order' => 'nombre.asc'], null, $token);
foreach (($respuesta_areas['status'] === 200 && is_array($respuesta_areas['data']) ? $respuesta_areas['data'] : []) as $area) {
    $areas[(string) $area['nombre']] = (string) $area['nombre'];
}

$form = !servicio_listo() ? '<p class="aviso aviso-error">Falta <code>SUPABASE_SERVICE_KEY</code> en <code>portal/.env</code> para dar de alta cuentas.</p>'
    : '<form method="post" action="docentes.php" class="formulario-portal formulario-doble" autocomplete="off">' . csrf_campo()
    . campo_form('nombre', 'Nombre(s) *', $valores['nombre'], 'text', 'required maxlength="120"')
    . campo_form('apellido_paterno', 'Apellido paterno *', $valores['apellido_paterno'], 'text', 'required maxlength="120"')
    . campo_form('apellido_materno', 'Apellido materno', $valores['apellido_materno'], 'text', 'maxlength="120"')
    . campo_form('correo', 'Correo (será su usuario) *', $valores['correo'], 'email', 'required maxlength="120"')
    . campo_form('cedula_profesional', 'Cédula profesional', $valores['cedula_profesional'], 'text', 'maxlength="20"')
    . select_form('area', 'Área', $areas, $valores['area'])
    . '<button type="submit" class="boton">Registrar docente</button></form>';

portal_render('Docentes', 'docentes', '<div class="contenedor">' . $resultado . tarjeta('Docentes', $lista) . tarjeta('Alta de docente', $form) . '</div>');
