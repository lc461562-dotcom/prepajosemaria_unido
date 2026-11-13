<?php
declare(strict_types=1);

/** Docentes: lista y alta (administración). */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';
require __DIR__ . '/app/altas.php';

[$usuario, $token] = portal_inicio(['administrativo']);
header('Cache-Control: no-store');

$resultado = '';
$v = ['nombre' => '', 'apellido_paterno' => '', 'apellido_materno' => '', 'correo' => '', 'cedula' => '', 'area' => ''];

if (portal_validar_post()) {
    if (!servicio_listo()) {
        flash('error', 'Falta SUPABASE_SERVICE_KEY en portal/.env.');
        redirigir('docentes.php');
    }
    if (campo('accion', 10) === 'cuenta') {
        $r = es_uuid(campo('persona', 40)) ? cuenta_para_docente(campo('persona', 40), $usuario) : ['ok' => false, 'error' => 'Docente no válido.'];
        if ($r['ok']) {
            $resultado = '<div class="credenciales"><h3>Cuenta creada</h3>'
                . '<p>Usuario: <strong>' . e($r['correo']) . '</strong><br>Contraseña temporal: <strong><code>' . e($r['clave']) . '</code></strong></p>'
                . '<p>Solo se muestra ahora. Deberá cambiarla en su primer acceso.</p></div>';
        } else {
            flash('error', (string) $r['error']);
            redirigir('docentes.php');
        }
    } else {
    foreach ($v as $k => $_) {
        $v[$k] = campo($k, 120);
    }
    $r = alta_docente($v, $usuario);
    if ($r['ok']) {
        $resultado = '<div class="credenciales"><h3>Docente registrado</h3>'
            . '<p>Usuario: <strong>' . e(strtolower($v['correo'])) . '</strong><br>Contraseña temporal: <strong><code>' . e($r['clave']) . '</code></strong></p>'
            . '<p>Solo se muestra ahora. Deberá cambiarla en su primer acceso. Después asígnale materias en «Grupos y materias».</p></div>';
        $v = array_map(static fn() => '', $v);
    } else {
        flash('error', (string) $r['error']);
    }
    }
}

$con_cuenta = [];
$pr = sb_rest('GET', 'perfiles', ['select' => 'persona_id', 'rol' => 'eq.docente'], null, $token);
foreach (($pr['status'] === 200 && is_array($pr['data']) ? $pr['data'] : []) as $x) {
    $con_cuenta[(string) $x['persona_id']] = true;
}

$r = sb_rest('GET', 'docentes', [
    'select' => 'persona_id,cedula,activo,areas(nombre),personas(nombre,apellido_paterno,apellido_materno,correo)',
    'order'  => 'creado_en.asc',
], null, $token);

$filas = '';
foreach (($r['status'] === 200 && is_array($r['data']) ? $r['data'] : []) as $d) {
    $p = is_array($d['personas'] ?? null) ? $d['personas'] : [];
    $filas .= '<tr><td>' . e(trim(apellidos_de($p) . ', ' . ($p['nombre'] ?? ''), ', ')) . '</td>'
        . '<td>' . e($p['correo'] ?? '—') . '</td><td>' . e($d['areas']['nombre'] ?? '—') . '</td>'
        . '<td>' . e($d['cedula'] ?? '—') . '</td>'
        . '<td>' . (!servicio_listo() ? '' : (isset($con_cuenta[(string) $d['persona_id']])
            ? '<form method="post" action="restablecer.php" class="form-en-linea">' . csrf_campo()
              . '<input type="hidden" name="persona" value="' . e($d['persona_id']) . '"><input type="hidden" name="volver" value="docentes.php">'
              . '<button type="submit" class="boton-tabla">Restablecer contraseña</button></form>'
            : '<form method="post" action="docentes.php" class="form-en-linea">' . csrf_campo()
              . '<input type="hidden" name="accion" value="cuenta"><input type="hidden" name="persona" value="' . e($d['persona_id']) . '">'
              . '<button type="submit" class="boton-tabla">Crear cuenta</button></form>')) . '</td></tr>';
}

$lista = $filas !== ''
    ? '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Docente</th><th>Correo (usuario)</th><th>Área</th><th>Cédula</th><th></th></tr></thead><tbody>' . $filas . '</tbody></table></div>'
    : '<p class="panel-vacio">Aún no hay docentes registrados.</p>';

$areas = ['' => '—'];
$ar = sb_rest('GET', 'areas', ['select' => 'nombre', 'order' => 'nombre.asc'], null, $token);
foreach (($ar['status'] === 200 && is_array($ar['data']) ? $ar['data'] : []) as $a) {
    $areas[(string) $a['nombre']] = (string) $a['nombre'];
}

$form = !servicio_listo() ? '<p class="aviso aviso-error">Falta <code>SUPABASE_SERVICE_KEY</code> en <code>portal/.env</code> para dar de alta cuentas.</p>'
    : '<form method="post" action="docentes.php" class="formulario-portal formulario-doble" autocomplete="off">' . csrf_campo()
    . campo_form('nombre', 'Nombre(s) *', $v['nombre'], 'text', 'required maxlength="120"')
    . campo_form('apellido_paterno', 'Apellido paterno *', $v['apellido_paterno'], 'text', 'required maxlength="120"')
    . campo_form('apellido_materno', 'Apellido materno', $v['apellido_materno'], 'text', 'maxlength="120"')
    . campo_form('correo', 'Correo (será su usuario) *', $v['correo'], 'email', 'required maxlength="120"')
    . campo_form('cedula', 'Cédula profesional', $v['cedula'], 'text', 'maxlength="20"')
    . select_form('area', 'Área', $areas, $v['area'])
    . '<button type="submit" class="boton">Registrar docente</button></form>';

portal_render('Docentes', 'docentes', '<div class="contenedor">' . $resultado . tarjeta('Docentes', $lista) . tarjeta('Alta de docente', $form) . '</div>');
