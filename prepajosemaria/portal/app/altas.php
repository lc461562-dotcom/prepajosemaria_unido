<?php
declare(strict_types=1);

/**
 * Altas de cuentas y personas (solo administración).
 *
 * Estas operaciones usan la llave de servidor (SUPABASE_SERVICE_KEY): crear
 * una cuenta de acceso en Supabase Auth no se puede hacer con la sesión de un
 * usuario normal. Por eso SIEMPRE se llama primero a portal_inicio(['administrativo']).
 */

function servicio_listo(): bool
{
    return (string) config('supabase_service_key', '') !== '';
}

function supabase_consulta_servidor(string $metodo, string $tabla, array $consulta = [], ?array $cuerpo = null, ?string $prefer = null): array
{
    return supabase_consulta($metodo, $tabla, $consulta, $cuerpo, null, true, $prefer);
}

function respuesta_exitosa(array $respuesta): bool
{
    return $respuesta['status'] >= 200 && $respuesta['status'] < 300;
}

/** Mensaje entendible de un error de la base. */
function mensaje_de_error_base(array $respuesta): string
{
    $codigo = is_array($respuesta['data'] ?? null) ? (string) ($respuesta['data']['code'] ?? '') : '';
    $texto = http_mensaje($respuesta);

    if ($codigo === '23505') {
        if (stripos($texto, 'matricula') !== false) {
            return 'Ya existe un alumno con esa matrícula.';
        }
        if (stripos($texto, 'curp') !== false) {
            return 'Ya existe una persona con esa CURP.';
        }
        if (stripos($texto, 'grupo activo') !== false) {
            return 'El alumno ya tiene un grupo activo en ese ciclo.';
        }
        if (stripos($texto, 'perfiles') !== false) {
            return 'Esa persona ya tiene una cuenta de acceso.';
        }
        return 'Ya existe un registro con esos datos.';
    }
    return $texto;
}

/** Registra la acción en la bitácora (no interrumpe el flujo si falla). */
function bitacora_registrar(array $usuario, string $accion, ?string $tabla = null, ?string $registro = null, array $datos = []): void
{
    $respuesta = supabase_consulta_servidor('POST', 'bitacora', [], [[
        'id_perfil'            => $usuario['id_perfil'],
        'correo_perfil'        => $usuario['email'],
        'accion'               => $accion,
        'tabla_afectada'       => $tabla,
        'id_registro_afectado' => $registro,
        'datos'                => $datos === [] ? null : $datos,
    ]], 'return=minimal');

    if (!respuesta_exitosa($respuesta)) {
        error_log('portal: bitácora: ' . http_mensaje($respuesta));
    }
}

/** Crea una cuenta en Supabase Auth ya confirmada. Su id será el id_perfil. */
function crear_cuenta(string $correo, string $clave): array
{
    $respuesta = http_json('POST', supabase_direccion('/auth/v1/admin/users'), [
        'apikey: ' . config('supabase_service_key'),
        'Authorization: Bearer ' . config('supabase_service_key'),
        'Content-Type: application/json',
    ], ['email' => $correo, 'password' => $clave, 'email_confirm' => true]);

    if (in_array($respuesta['status'], [200, 201], true) && !empty($respuesta['data']['id'])) {
        return ['ok' => true, 'id_perfil' => (string) $respuesta['data']['id']];
    }

    $texto = http_mensaje($respuesta);
    if (stripos($texto, 'already') !== false || stripos($texto, 'registered') !== false) {
        $texto = 'Ya existe una cuenta con el correo ' . $correo . '.';
    }
    return ['ok' => false, 'error' => $texto];
}

function borrar_cuenta(string $id_perfil): void
{
    http_json('DELETE', supabase_direccion('/auth/v1/admin/users/' . rawurlencode($id_perfil)), [
        'apikey: ' . config('supabase_service_key'),
        'Authorization: Bearer ' . config('supabase_service_key'),
    ]);
}

/** Cambia la contraseña de una cuenta (restablecer). */
function cambiar_contrasena_cuenta(string $id_perfil, string $clave): bool
{
    $respuesta = http_json('PUT', supabase_direccion('/auth/v1/admin/users/' . rawurlencode($id_perfil)), [
        'apikey: ' . config('supabase_service_key'),
        'Authorization: Bearer ' . config('supabase_service_key'),
        'Content-Type: application/json',
    ], ['password' => $clave]);

    return $respuesta['status'] === 200;
}

/** Llama a una función de la base (POST /rest/v1/rpc/…) con la llave de servidor. */
function llamar_funcion_base(string $funcion, array $parametros): array
{
    return supabase_consulta_servidor('POST', 'rpc/' . $funcion, [], $parametros);
}

/**
 * Separa «Ramírez Hernández» en paterno y materno. Mantiene juntas las
 * partículas: «De la Cruz Pérez» → «De la Cruz» / «Pérez». Es la misma regla
 * que separar_apellidos() de la base; sirve para archivos que traen una sola
 * columna «apellidos».
 *
 * @return array{0:string,1:string}
 */
function separar_apellidos(string $apellidos): array
{
    $particulas = ['de', 'del', 'la', 'las', 'los', 'y', 'san', 'santa', 'van', 'von', 'da', 'di', 'mc', 'mac'];
    $grupos = [];
    $actual = '';
    foreach (preg_split('/\s+/u', trim($apellidos)) ?: [] as $palabra) {
        if ($palabra === '') {
            continue;
        }
        $actual = $actual === '' ? $palabra : $actual . ' ' . $palabra;
        if (!in_array(mb_strtolower($palabra), $particulas, true)) {
            $grupos[] = $actual;
            $actual = '';
        }
    }
    if ($actual !== '') {
        $grupos[] = $actual;
    }
    return [$grupos[0] ?? '', implode(' ', array_slice($grupos, 1))];
}

/** Valida los datos de un alumno. Devuelve el error o null. */
function validar_alumno(array $datos): ?string
{
    if (!preg_match('/^[A-Za-z0-9._-]{4,20}$/', (string) $datos['matricula'])) {
        return 'La matrícula debe tener de 4 a 20 caracteres (letras, números, punto, guion).';
    }
    if ($datos['nombre'] === '' || $datos['apellido_paterno'] === '') {
        return 'Nombre y apellido paterno son obligatorios.';
    }
    if ($datos['curp'] !== '' && !preg_match('/^[A-Z]{4}\d{6}[HMX][A-Z]{2}[A-Z]{3}[A-Z0-9]\d$/', $datos['curp'])) {
        return 'La CURP no tiene un formato válido (18 caracteres).';
    }
    if ($datos['fecha_nacimiento'] !== '' && (!fecha_valida($datos['fecha_nacimiento']) || $datos['fecha_nacimiento'] > date('Y-m-d'))) {
        return 'La fecha de nacimiento no es válida (usa AAAA-MM-DD).';
    }
    if ($datos['correo'] !== '' && !filter_var($datos['correo'], FILTER_VALIDATE_EMAIL)) {
        return 'El correo personal no es válido.';
    }
    if ($datos['telefono'] !== '' && !preg_match('/^\d{10}$/', $datos['telefono'])) {
        return 'El teléfono del alumno debe tener 10 dígitos.';
    }
    if ($datos['cp'] !== '' && !preg_match('/^\d{5}$/', $datos['cp'])) {
        return 'El código postal debe tener 5 dígitos.';
    }
    if ($datos['id_grupo'] !== '' && !es_uuid($datos['id_grupo'])) {
        return 'Grupo no válido.';
    }
    if ($datos['tutor_nombre'] !== '' && $datos['tutor_apellido_paterno'] === '') {
        return 'Escribe también el apellido paterno del tutor.';
    }
    if ($datos['tutor_telefono'] !== '' && !preg_match('/^\d{10}$/', $datos['tutor_telefono'])) {
        return 'El teléfono del tutor debe tener 10 dígitos.';
    }
    return null;
}

/** Normaliza los campos de un alumno (de un formulario o de una fila de Excel). */
function alumno_normalizado(array $datos): array
{
    $texto = static fn(string $nombre_campo, int $max = 120): string => mb_substr(trim((string) ($datos[$nombre_campo] ?? '')), 0, $max);
    $digitos = static fn(string $nombre_campo): string => preg_replace('/\D/', '', $texto($nombre_campo, 20)) ?? '';

    // Archivos viejos traen una sola columna «apellidos»: se separa.
    $paterno = $texto('apellido_paterno');
    $materno = $texto('apellido_materno');
    if ($paterno === '' && $texto('apellidos') !== '') {
        [$paterno, $materno] = separar_apellidos($texto('apellidos'));
    }
    $tutor_paterno = $texto('tutor_apellido_paterno');
    $tutor_materno = $texto('tutor_apellido_materno');
    if ($tutor_paterno === '' && $texto('tutor_apellidos') !== '') {
        [$tutor_paterno, $tutor_materno] = separar_apellidos($texto('tutor_apellidos'));
    }

    return [
        'matricula'              => normalizar_matricula($texto('matricula', 30)),
        'nombre'                 => $texto('nombre'),
        'apellido_paterno'       => $paterno,
        'apellido_materno'       => $materno,
        'curp'                   => strtoupper(str_replace(' ', '', $texto('curp', 20))),
        'fecha_nacimiento'       => function_exists('fecha_de_excel') ? fecha_de_excel($texto('fecha_nacimiento', 12)) : $texto('fecha_nacimiento', 10),
        'correo'                 => strtolower($texto('correo')),
        'telefono'               => $digitos('telefono'),
        'calle'                  => $texto('calle'),
        'numero'                 => $texto('numero', 20),
        'colonia'                => $texto('colonia'),
        'municipio'              => $texto('municipio'),
        'estado'                 => $texto('estado'),
        'cp'                     => $texto('cp', 5),
        'id_grupo'               => $texto('id_grupo', 40),
        'tutor_nombre'           => $texto('tutor_nombre'),
        'tutor_apellido_paterno' => $tutor_paterno,
        'tutor_apellido_materno' => $tutor_materno,
        'tutor_telefono'         => $digitos('tutor_telefono'),
        'parentesco'             => $texto('parentesco', 30),
        'id_aspirante'           => es_uuid($texto('id_aspirante', 40)) ? $texto('id_aspirante', 40) : '',
    ];
}

/**
 * Da de alta a un alumno completo: cuenta de acceso y, en un solo paso dentro
 * de la base (registrar_alumno), persona, domicilio, teléfono, alumno, perfil,
 * grupo y tutor. Si la base rechaza algo, no queda nada a medias: solo hay que
 * borrar la cuenta que se acababa de crear.
 *
 * Si $datos['id_aspirante'] viene lleno, se reutiliza la persona del aspirante.
 *
 * @return array{ok:bool,error?:string,id_alumno?:string,matricula?:string,clave?:string,aviso?:?string}
 */
function alta_alumno(array $datos, array $actor): array
{
    $datos = alumno_normalizado($datos);

    if (($error = validar_alumno($datos)) !== null) {
        return ['ok' => false, 'error' => $error];
    }

    $existe = supabase_consulta_servidor('GET', 'alumnos', ['select' => 'id_alumno', 'matricula' => 'eq.' . $datos['matricula'], 'limit' => 1]);
    if (respuesta_exitosa($existe) && !empty($existe['data'])) {
        return ['ok' => false, 'error' => 'Ya existe un alumno con la matrícula ' . $datos['matricula'] . '.'];
    }

    $clave = clave_temporal();
    $cuenta = crear_cuenta(correo_de_alumno($datos['matricula']), $clave);
    if (!$cuenta['ok']) {
        return ['ok' => false, 'error' => $cuenta['error']];
    }

    $parametros = array_filter($datos, static fn($valor) => $valor !== '');
    $parametros['id_perfil'] = $cuenta['id_perfil'];
    $parametros['id_registrado_por'] = $actor['id_perfil'] ?? null;

    $respuesta = llamar_funcion_base('registrar_alumno', ['p' => $parametros]);
    if (!respuesta_exitosa($respuesta) || !is_string($respuesta['data'] ?? null)) {
        borrar_cuenta($cuenta['id_perfil']);
        return ['ok' => false, 'error' => mensaje_de_error_base($respuesta)];
    }
    $id_alumno = $respuesta['data'];

    bitacora_registrar($actor, 'alta_alumno', 'alumnos', $id_alumno, array_filter([
        'matricula' => $datos['matricula'], 'id_aspirante' => $datos['id_aspirante'] ?: null,
    ]));

    return ['ok' => true, 'id_alumno' => $id_alumno, 'matricula' => $datos['matricula'], 'clave' => $clave, 'aviso' => null];
}

/**
 * Alta de docente con cuenta de acceso (entra con su correo institucional).
 *
 * @return array{ok:bool,error?:string,id_docente?:string,clave?:string}
 */
function alta_docente(array $datos, array $actor): array
{
    $nombre = mb_substr(trim((string) ($datos['nombre'] ?? '')), 0, 120);
    $paterno = mb_substr(trim((string) ($datos['apellido_paterno'] ?? '')), 0, 120);
    $materno = mb_substr(trim((string) ($datos['apellido_materno'] ?? '')), 0, 120);
    $correo = strtolower(trim((string) ($datos['correo'] ?? '')));
    $cedula = mb_substr(trim((string) ($datos['cedula_profesional'] ?? '')), 0, 20);
    $area = trim((string) ($datos['area'] ?? ''));

    if ($nombre === '' || $paterno === '') {
        return ['ok' => false, 'error' => 'Nombre y apellido paterno son obligatorios.'];
    }
    if (!filter_var($correo, FILTER_VALIDATE_EMAIL)) {
        return ['ok' => false, 'error' => 'El correo es obligatorio: con él entrará al portal.'];
    }

    $clave = clave_temporal();
    $cuenta = crear_cuenta($correo, $clave);
    if (!$cuenta['ok']) {
        return ['ok' => false, 'error' => $cuenta['error']];
    }

    $respuesta = llamar_funcion_base('registrar_docente', ['p' => array_filter([
        'id_perfil' => $cuenta['id_perfil'], 'nombre' => $nombre, 'apellido_paterno' => $paterno, 'apellido_materno' => $materno,
        'correo' => $correo, 'cedula_profesional' => $cedula, 'area' => $area,
    ], static fn($valor) => $valor !== '')]);
    if (!respuesta_exitosa($respuesta) || !is_string($respuesta['data'] ?? null)) {
        borrar_cuenta($cuenta['id_perfil']);
        return ['ok' => false, 'error' => mensaje_de_error_base($respuesta)];
    }

    bitacora_registrar($actor, 'alta_docente', 'docentes', $respuesta['data'], ['correo' => $correo]);

    return ['ok' => true, 'id_docente' => $respuesta['data'], 'clave' => $clave];
}

/**
 * Crea la cuenta de acceso de un docente que ya existe como persona
 * (por ejemplo, los docentes de 04_datos_ejemplo.sql). Usa su correo como usuario.
 *
 * @return array{ok:bool,error?:string,correo?:string,clave?:string}
 */
function cuenta_para_docente(string $id_docente, array $actor): array
{
    $respuesta = supabase_consulta_servidor('GET', 'docentes', ['select' => 'id_docente,personas(correo)', 'id_docente' => 'eq.' . $id_docente, 'limit' => 1]);
    if (!respuesta_exitosa($respuesta) || empty($respuesta['data'][0])) {
        return ['ok' => false, 'error' => 'No se encontró al docente.'];
    }
    $correo = strtolower(trim((string) ($respuesta['data'][0]['personas']['correo'] ?? '')));
    if (!filter_var($correo, FILTER_VALIDATE_EMAIL)) {
        return ['ok' => false, 'error' => 'El docente no tiene un correo válido registrado.'];
    }

    $existe = supabase_consulta_servidor('GET', 'perfiles', ['select' => 'id_perfil', 'id_persona' => 'eq.' . $id_docente, 'limit' => 1]);
    if (respuesta_exitosa($existe) && !empty($existe['data'])) {
        return ['ok' => false, 'error' => 'Ese docente ya tiene cuenta.'];
    }

    $clave = clave_temporal();
    $cuenta = crear_cuenta($correo, $clave);
    if (!$cuenta['ok']) {
        return ['ok' => false, 'error' => $cuenta['error']];
    }

    $respuesta_perfil = supabase_consulta_servidor('POST', 'perfiles', [], [[
        'id_perfil' => $cuenta['id_perfil'], 'id_persona' => $id_docente, 'rol' => 'docente', 'debe_cambiar_contrasena' => true,
    ]], 'return=minimal');
    if (!respuesta_exitosa($respuesta_perfil)) {
        borrar_cuenta($cuenta['id_perfil']);
        return ['ok' => false, 'error' => mensaje_de_error_base($respuesta_perfil)];
    }

    bitacora_registrar($actor, 'cuenta_docente', 'perfiles', $cuenta['id_perfil'], ['correo' => $correo]);

    return ['ok' => true, 'correo' => $correo, 'clave' => $clave];
}
