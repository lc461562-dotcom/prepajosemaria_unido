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

function srv(string $metodo, string $tabla, array $consulta = [], ?array $cuerpo = null, ?string $prefer = null): array
{
    return sb_rest($metodo, $tabla, $consulta, $cuerpo, null, true, $prefer);
}

function srv_ok(array $r): bool
{
    return $r['status'] >= 200 && $r['status'] < 300;
}

/** Mensaje entendible de un error de la base. */
function srv_error(array $r): string
{
    $codigo = is_array($r['data'] ?? null) ? (string) ($r['data']['code'] ?? '') : '';
    $texto = http_mensaje($r);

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
    $r = srv('POST', 'bitacora', [], [[
        'actor_id'     => $usuario['id'],
        'actor_correo' => $usuario['email'],
        'accion'       => $accion,
        'tabla'        => $tabla,
        'registro_id'  => $registro,
        'datos'        => $datos === [] ? null : $datos,
    ]], 'return=minimal');

    if (!srv_ok($r)) {
        error_log('portal: bitácora: ' . http_mensaje($r));
    }
}

/** Crea una cuenta en Supabase Auth ya confirmada. */
function auth_admin_crear(string $correo, string $clave): array
{
    $r = http_json('POST', sb_url('/auth/v1/admin/users'), [
        'apikey: ' . config('supabase_service_key'),
        'Authorization: Bearer ' . config('supabase_service_key'),
        'Content-Type: application/json',
    ], ['email' => $correo, 'password' => $clave, 'email_confirm' => true]);

    if (in_array($r['status'], [200, 201], true) && !empty($r['data']['id'])) {
        return ['ok' => true, 'id' => (string) $r['data']['id']];
    }

    $texto = http_mensaje($r);
    if (stripos($texto, 'already') !== false || stripos($texto, 'registered') !== false) {
        $texto = 'Ya existe una cuenta con el correo ' . $correo . '.';
    }
    return ['ok' => false, 'error' => $texto];
}

function auth_admin_borrar(string $id): void
{
    http_json('DELETE', sb_url('/auth/v1/admin/users/' . rawurlencode($id)), [
        'apikey: ' . config('supabase_service_key'),
        'Authorization: Bearer ' . config('supabase_service_key'),
    ]);
}

/** Cambia la contraseña de una cuenta (restablecer). */
function auth_admin_clave(string $id, string $clave): bool
{
    $r = http_json('PUT', sb_url('/auth/v1/admin/users/' . rawurlencode($id)), [
        'apikey: ' . config('supabase_service_key'),
        'Authorization: Bearer ' . config('supabase_service_key'),
        'Content-Type: application/json',
    ], ['password' => $clave]);

    return $r['status'] === 200;
}

/** Llama a una función de la base (POST /rest/v1/rpc/…) con la llave de servidor. */
function srv_rpc(string $funcion, array $parametros): array
{
    return srv('POST', 'rpc/' . $funcion, [], $parametros);
}

/**
 * Separa «Ramírez Hernández» en paterno y materno. Mantiene juntas las
 * partículas: «De la Cruz Pérez» → «De la Cruz» / «Pérez». Es la misma regla
 * que usó la migración 0010; sirve para archivos que traen una sola columna
 * «apellidos».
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
function validar_alumno(array $d): ?string
{
    if (!preg_match('/^[A-Za-z0-9._-]{4,20}$/', (string) $d['matricula'])) {
        return 'La matrícula debe tener de 4 a 20 caracteres (letras, números, punto, guion).';
    }
    if ($d['nombre'] === '' || $d['apellido_paterno'] === '') {
        return 'Nombre y apellido paterno son obligatorios.';
    }
    if ($d['curp'] !== '' && !preg_match('/^[A-Z]{4}\d{6}[HMX][A-Z]{2}[A-Z]{3}[A-Z0-9]\d$/', $d['curp'])) {
        return 'La CURP no tiene un formato válido (18 caracteres).';
    }
    if ($d['fecha_nacimiento'] !== '' && (!fecha_valida($d['fecha_nacimiento']) || $d['fecha_nacimiento'] > date('Y-m-d'))) {
        return 'La fecha de nacimiento no es válida (usa AAAA-MM-DD).';
    }
    if ($d['correo'] !== '' && !filter_var($d['correo'], FILTER_VALIDATE_EMAIL)) {
        return 'El correo personal no es válido.';
    }
    if ($d['telefono'] !== '' && !preg_match('/^\d{10}$/', $d['telefono'])) {
        return 'El teléfono del alumno debe tener 10 dígitos.';
    }
    if ($d['cp'] !== '' && !preg_match('/^\d{5}$/', $d['cp'])) {
        return 'El código postal debe tener 5 dígitos.';
    }
    if ($d['grupo_id'] !== '' && !es_uuid($d['grupo_id'])) {
        return 'Grupo no válido.';
    }
    if ($d['tutor_nombre'] !== '' && $d['tutor_apellido_paterno'] === '') {
        return 'Escribe también el apellido paterno del tutor.';
    }
    if ($d['tutor_telefono'] !== '' && !preg_match('/^\d{10}$/', $d['tutor_telefono'])) {
        return 'El teléfono del tutor debe tener 10 dígitos.';
    }
    return null;
}

/** Normaliza los campos de un alumno (de un formulario o de una fila de Excel). */
function alumno_normalizado(array $d): array
{
    $texto = static fn(string $k, int $max = 120): string => mb_substr(trim((string) ($d[$k] ?? '')), 0, $max);
    $digitos = static fn(string $k): string => preg_replace('/\D/', '', $texto($k, 20)) ?? '';

    // Archivos viejos traen una sola columna «apellidos»: se separa.
    $paterno = $texto('apellido_paterno');
    $materno = $texto('apellido_materno');
    if ($paterno === '' && $texto('apellidos') !== '') {
        [$paterno, $materno] = separar_apellidos($texto('apellidos'));
    }
    $t_paterno = $texto('tutor_apellido_paterno');
    $t_materno = $texto('tutor_apellido_materno');
    if ($t_paterno === '' && $texto('tutor_apellidos') !== '') {
        [$t_paterno, $t_materno] = separar_apellidos($texto('tutor_apellidos'));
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
        'grupo_id'               => $texto('grupo_id', 40),
        'tutor_nombre'           => $texto('tutor_nombre'),
        'tutor_apellido_paterno' => $t_paterno,
        'tutor_apellido_materno' => $t_materno,
        'tutor_telefono'         => $digitos('tutor_telefono'),
        'parentesco'             => $texto('parentesco', 30),
        'aspirante_id'           => es_uuid($texto('aspirante_id', 40)) ? $texto('aspirante_id', 40) : '',
    ];
}

/**
 * Da de alta a un alumno completo: cuenta de acceso y, en un solo paso dentro
 * de la base (registrar_alumno), persona, domicilio, teléfono, alumno, perfil,
 * grupo y tutor. Si la base rechaza algo, no queda nada a medias: solo hay que
 * borrar la cuenta que se acababa de crear.
 *
 * Si $d['aspirante_id'] viene lleno, se reutiliza la persona del aspirante.
 *
 * @return array{ok:bool,error?:string,id?:string,matricula?:string,clave?:string,aviso?:?string}
 */
function alta_alumno(array $d, array $actor): array
{
    $d = alumno_normalizado($d);

    if (($error = validar_alumno($d)) !== null) {
        return ['ok' => false, 'error' => $error];
    }

    $existe = srv('GET', 'alumnos', ['select' => 'persona_id', 'matricula' => 'eq.' . $d['matricula'], 'limit' => 1]);
    if (srv_ok($existe) && !empty($existe['data'])) {
        return ['ok' => false, 'error' => 'Ya existe un alumno con la matrícula ' . $d['matricula'] . '.'];
    }

    $clave = clave_temporal();
    $c = auth_admin_crear(correo_de_alumno($d['matricula']), $clave);
    if (!$c['ok']) {
        return ['ok' => false, 'error' => $c['error']];
    }

    $parametros = array_filter($d, static fn($v) => $v !== '');
    $parametros['perfil_id'] = $c['id'];
    $parametros['registrado_por'] = $actor['id'] ?? null;

    $r = srv_rpc('registrar_alumno', ['p' => $parametros]);
    if (!srv_ok($r) || !is_string($r['data'] ?? null)) {
        auth_admin_borrar($c['id']);
        return ['ok' => false, 'error' => srv_error($r)];
    }
    $persona = $r['data'];

    bitacora_registrar($actor, 'alta_alumno', 'alumnos', $persona, array_filter([
        'matricula' => $d['matricula'], 'aspirante_id' => $d['aspirante_id'] ?: null,
    ]));

    return ['ok' => true, 'id' => $persona, 'matricula' => $d['matricula'], 'clave' => $clave, 'aviso' => null];
}

/**
 * Alta de docente con cuenta de acceso (entra con su correo institucional).
 *
 * @return array{ok:bool,error?:string,id?:string,clave?:string}
 */
function alta_docente(array $d, array $actor): array
{
    $nombre = mb_substr(trim((string) ($d['nombre'] ?? '')), 0, 120);
    $paterno = mb_substr(trim((string) ($d['apellido_paterno'] ?? '')), 0, 120);
    $materno = mb_substr(trim((string) ($d['apellido_materno'] ?? '')), 0, 120);
    $correo = strtolower(trim((string) ($d['correo'] ?? '')));
    $cedula = mb_substr(trim((string) ($d['cedula'] ?? '')), 0, 20);
    $area = trim((string) ($d['area'] ?? ''));

    if ($nombre === '' || $paterno === '') {
        return ['ok' => false, 'error' => 'Nombre y apellido paterno son obligatorios.'];
    }
    if (!filter_var($correo, FILTER_VALIDATE_EMAIL)) {
        return ['ok' => false, 'error' => 'El correo es obligatorio: con él entrará al portal.'];
    }

    $clave = clave_temporal();
    $c = auth_admin_crear($correo, $clave);
    if (!$c['ok']) {
        return ['ok' => false, 'error' => $c['error']];
    }

    $r = srv_rpc('registrar_docente', ['p' => array_filter([
        'perfil_id' => $c['id'], 'nombre' => $nombre, 'apellido_paterno' => $paterno, 'apellido_materno' => $materno,
        'correo' => $correo, 'cedula' => $cedula, 'area' => $area,
    ], static fn($v) => $v !== '')]);
    if (!srv_ok($r) || !is_string($r['data'] ?? null)) {
        auth_admin_borrar($c['id']);
        return ['ok' => false, 'error' => srv_error($r)];
    }

    bitacora_registrar($actor, 'alta_docente', 'docentes', $r['data'], ['correo' => $correo]);

    return ['ok' => true, 'id' => $r['data'], 'clave' => $clave];
}

/**
 * Crea la cuenta de acceso de un docente que ya existe como persona
 * (por ejemplo, los docentes de 03_datos_ejemplo.sql). Usa su correo como usuario.
 *
 * @return array{ok:bool,error?:string,correo?:string,clave?:string}
 */
function cuenta_para_docente(string $persona_id, array $actor): array
{
    $r = srv('GET', 'docentes', ['select' => 'persona_id,personas(correo)', 'persona_id' => 'eq.' . $persona_id, 'limit' => 1]);
    if (!srv_ok($r) || empty($r['data'][0])) {
        return ['ok' => false, 'error' => 'No se encontró al docente.'];
    }
    $correo = strtolower(trim((string) ($r['data'][0]['personas']['correo'] ?? '')));
    if (!filter_var($correo, FILTER_VALIDATE_EMAIL)) {
        return ['ok' => false, 'error' => 'El docente no tiene un correo válido registrado.'];
    }

    $existe = srv('GET', 'perfiles', ['select' => 'id', 'persona_id' => 'eq.' . $persona_id, 'limit' => 1]);
    if (srv_ok($existe) && !empty($existe['data'])) {
        return ['ok' => false, 'error' => 'Ese docente ya tiene cuenta.'];
    }

    $clave = clave_temporal();
    $c = auth_admin_crear($correo, $clave);
    if (!$c['ok']) {
        return ['ok' => false, 'error' => $c['error']];
    }

    $pf = srv('POST', 'perfiles', [], [[
        'id' => $c['id'], 'persona_id' => $persona_id, 'rol' => 'docente', 'debe_cambiar_password' => true,
    ]], 'return=minimal');
    if (!srv_ok($pf)) {
        auth_admin_borrar($c['id']);
        return ['ok' => false, 'error' => srv_error($pf)];
    }

    bitacora_registrar($actor, 'cuenta_docente', 'perfiles', $c['id'], ['correo' => $correo]);

    return ['ok' => true, 'correo' => $correo, 'clave' => $clave];
}
