<?php
declare(strict_types=1);

/**
 * Importación de alumnos desde Excel (.xlsx) o CSV.
 *
 * Columnas (el orden no importa; matrícula, nombre y apellido paterno son obligatorias):
 *   matricula, nombre, apellido_paterno, apellido_materno, curp, fecha_nacimiento, correo,
 *   telefono, calle, numero, colonia, municipio, estado, cp, semestre, grupo, turno,
 *   tutor_nombre, tutor_apellido_paterno, tutor_apellido_materno, tutor_telefono, parentesco
 * Los archivos anteriores con una sola columna «apellidos» siguen funcionando:
 * se separa en paterno y materno.
 */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';
require __DIR__ . '/app/altas.php';
require __DIR__ . '/app/importador.php';

const IMPORTAR_MAX_FILAS = 100;

[$usuario, $token] = portal_inicio(['administrativo']);

/* ---- Descargas ---- */
if (campo('plantilla', 1, 'get') === '1') {
    header('Content-Type: text/csv; charset=utf-8');
    header('Content-Disposition: attachment; filename="plantilla_alumnos.csv"');
    echo "\xEF\xBB\xBF" . "matricula,nombre,apellido_paterno,apellido_materno,curp,fecha_nacimiento,correo,telefono,calle,numero,colonia,municipio,estado,cp,semestre,grupo,turno,tutor_nombre,tutor_apellido_paterno,tutor_apellido_materno,tutor_telefono,parentesco\r\n"
        . "26-0100,Luis Ángel,Hernández,Soto,,2010-05-14,luis@example.com,2221234567,Calle Hidalgo,12,Centro,Tlatlauquitepec,Puebla,73900,1,A,matutino,Rosa,Soto,Pérez,2231234567,Madre\r\n";
    exit;
}

if (campo('descargar', 1, 'get') === '1') {
    $credenciales_guardadas = $_SESSION['credenciales'] ?? [];
    unset($_SESSION['credenciales']);
    if (!is_array($credenciales_guardadas) || $credenciales_guardadas === []) {
        flash('info', 'Ya no hay credenciales por descargar (solo se guardan unos minutos).');
        redirigir('importar.php');
    }
    header('Content-Type: text/csv; charset=utf-8');
    header('Content-Disposition: attachment; filename="credenciales_alumnos.csv"');
    header('Cache-Control: no-store');
    $archivo_salida = fopen('php://output', 'w');
    fwrite($archivo_salida, "\xEF\xBB\xBF");
    fputcsv($archivo_salida, ['matricula', 'nombre', 'contrasena_temporal'], ',', '"', '');
    foreach ($credenciales_guardadas as $credencial) {
        fputcsv($archivo_salida, $credencial, ',', '"', '');
    }
    fclose($archivo_salida);
    exit;
}

if (!servicio_listo()) {
    portal_render('Importar alumnos', 'importar', aviso_sin_servicio());
}

header('Cache-Control: no-store');
$informe = '';

if (portal_validar_post()) {
    set_time_limit(300);
    $archivo = $_FILES['archivo'] ?? null;

    if (!is_array($archivo) || ($archivo['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK || !is_uploaded_file((string) $archivo['tmp_name'])) {
        flash('error', 'Elige un archivo .xlsx o .csv (máximo 2 MB).');
        redirigir('importar.php');
    }
    if ((int) $archivo['size'] > 2 * 1024 * 1024) {
        flash('error', 'El archivo pesa más de 2 MB.');
        redirigir('importar.php');
    }

    $lectura = leer_tabla((string) $archivo['tmp_name'], (string) $archivo['name']);
    if ($lectura['error'] !== null) {
        flash('error', $lectura['error']);
        redirigir('importar.php');
    }

    $filas = $lectura['filas'];
    if (count($filas) > IMPORTAR_MAX_FILAS) {
        flash('error', 'El archivo trae ' . count($filas) . ' alumnos; el máximo por carga es ' . IMPORTAR_MAX_FILAS . '. Divídelo en varios archivos.');
        redirigir('importar.php');
    }
    foreach (['matricula', 'nombre'] as $obligatoria) {
        if (!array_key_exists($obligatoria, $filas[0])) {
            flash('error', 'Falta la columna «' . $obligatoria . '» en el encabezado.');
            redirigir('importar.php');
        }
    }
    if (!array_key_exists('apellido_paterno', $filas[0]) && !array_key_exists('apellidos', $filas[0])) {
        flash('error', 'Falta la columna «apellido_paterno» (o «apellidos») en el encabezado.');
        redirigir('importar.php');
    }

    // Grupos del ciclo activo: "semestre|nombre|turno" => id_grupo
    $respuesta_grupos = supabase_consulta('GET', 'grupos', [
        'select' => 'id_grupo,semestre,nombre,turno,ciclos_escolares!inner(activo)',
        'ciclos_escolares.activo' => 'eq.true',
    ], null, $token);
    $mapa_grupos = [];
    if ($respuesta_grupos['status'] === 200 && is_array($respuesta_grupos['data'])) {
        foreach ($respuesta_grupos['data'] as $grupo) {
            $mapa_grupos[$grupo['semestre'] . '|' . strtoupper((string) $grupo['nombre']) . '|' . $grupo['turno']] = (string) $grupo['id_grupo'];
        }
    }

    $cuerpo = '';
    $credenciales = [];
    $ok = $con_error = 0;
    $vistas = [];

    foreach ($filas as $indice => $fila) {
        $numero_fila = $indice + 2; // fila en el archivo (1 = encabezado)
        $fila['id_grupo'] = '';
        $semestre = preg_replace('/\D/', '', (string) ($fila['semestre'] ?? '')) ?? '';
        $letra = strtoupper(trim((string) ($fila['grupo'] ?? '')));

        if ($semestre === '' && preg_match('/^(\d)\s*°?\s*([A-Z])$/u', $letra, $partes)) {
            $semestre = $partes[1];
            $letra = $partes[2];
        }

        $error = null;
        if ($letra !== '') {
            $turno = strtolower(trim((string) ($fila['turno'] ?? ''))) ?: 'matutino';
            $clave = $semestre . '|' . $letra . '|' . $turno;
            if (isset($mapa_grupos[$clave])) {
                $fila['id_grupo'] = $mapa_grupos[$clave];
            } else {
                $error = 'No existe el grupo ' . $semestre . '° ' . $letra . ' (' . $turno . ') en el ciclo activo.';
            }
        }

        $matricula = normalizar_matricula((string) ($fila['matricula'] ?? ''));
        if ($error === null && $matricula !== '' && isset($vistas[$matricula])) {
            $error = 'Matrícula repetida en el archivo (fila ' . $vistas[$matricula] . ').';
        }
        $vistas[$matricula] = $numero_fila;

        $resultado = $error === null ? alta_alumno($fila, $usuario) : ['ok' => false, 'error' => $error];
        $nombre = trim((string) ($fila['nombre'] ?? '') . ' '
            . (string) ($fila['apellido_paterno'] ?? $fila['apellidos'] ?? '') . ' ' . (string) ($fila['apellido_materno'] ?? ''));

        if ($resultado['ok']) {
            $ok++;
            $credenciales[] = [$resultado['matricula'], $nombre, $resultado['clave']];
            $cuerpo .= '<tr class="fila-ok"><td>' . $numero_fila . '</td><td>' . escapar($resultado['matricula']) . '</td><td>' . escapar($nombre) . '</td><td>Creado</td><td><code>' . escapar($resultado['clave']) . '</code></td></tr>';
        } else {
            $con_error++;
            $cuerpo .= '<tr class="fila-error"><td>' . $numero_fila . '</td><td>' . escapar($matricula) . '</td><td>' . escapar($nombre) . '</td><td colspan="2">' . escapar((string) $resultado['error']) . '</td></tr>';
        }
    }

    if ($credenciales !== []) {
        $_SESSION['credenciales'] = $credenciales;
    }
    bitacora_registrar($usuario, 'importar_alumnos', 'alumnos', null, ['creados' => $ok, 'errores' => $con_error, 'archivo' => (string) $archivo['name']]);

    $informe = tarjeta('Resultado de la importación',
        '<p><strong>' . $ok . '</strong> creado(s) · <strong>' . $con_error . '</strong> con error.</p>'
        . ($ok > 0 ? '<p class="aviso aviso-info">Las contraseñas temporales solo se muestran ahora. <a href="importar.php?descargar=1">Descargar credenciales (CSV)</a>. Cada alumno deberá cambiarla al entrar.</p>' : '')
        . '<div class="tabla-scroll"><table class="tabla-panel"><thead><tr><th>Fila</th><th>Matrícula</th><th>Alumno</th><th>Estado</th><th>Contraseña temporal</th></tr></thead><tbody>'
        . $cuerpo . '</tbody></table></div>');
}

$ayuda = '<p>Sube un archivo Excel (.xlsx) o CSV con un alumno por fila. Se crea el expediente, la cuenta de acceso (usuario = matrícula) y se asigna al grupo.</p>'
    . '<ul class="lista-ayuda"><li>Obligatorias: <code>matricula</code>, <code>nombre</code>, <code>apellido_paterno</code>.</li>'
    . '<li>Opcionales: <code>apellido_materno</code>, <code>curp</code>, <code>fecha_nacimiento</code> (AAAA-MM-DD), <code>correo</code>, <code>telefono</code>, <code>calle</code>, <code>numero</code>, <code>colonia</code>, <code>municipio</code>, <code>estado</code>, <code>cp</code>, <code>semestre</code>, <code>grupo</code> (letra), <code>turno</code>, <code>tutor_nombre</code>, <code>tutor_apellido_paterno</code>, <code>tutor_apellido_materno</code>, <code>tutor_telefono</code>, <code>parentesco</code>.</li>'
    . '<li>¿Tu archivo trae una sola columna <code>apellidos</code>? También sirve: se separa en paterno y materno (revisa los apellidos compuestos).</li>'
    . '<li>Máximo ' . IMPORTAR_MAX_FILAS . ' alumnos por archivo. Los grupos deben existir en el ciclo activo.</li></ul>'
    . '<p><a class="boton-tabla" href="importar.php?plantilla=1">Descargar plantilla CSV</a></p>'
    . '<form method="post" action="importar.php" enctype="multipart/form-data" class="formulario-portal">' . csrf_campo()
    . '<label for="archivo">Archivo</label><input type="file" id="archivo" name="archivo" accept=".xlsx,.csv" required>'
    . '<button type="submit" class="boton">Importar alumnos</button></form>';

portal_render('Importar alumnos', 'importar', '<div class="contenedor">' . $informe . tarjeta('Importar alumnos desde Excel o CSV', $ayuda) . '</div>');
