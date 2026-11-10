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

/** Borra una persona (y por cascada lo que cuelga de ella). */
function persona_borrar(string $id): void
{
    srv('DELETE', 'personas', ['id' => 'eq.' . $id], null, 'return=minimal');
}

/** Id de un catálogo por nombre (tipos_telefono, parentescos, areas). */
function catalogo_id(string $tabla, string $nombre): ?int
{
    static $cache = [];
    $clave = $tabla . '|' . $nombre;
    if (!array_key_exists($clave, $cache)) {
        $r = srv('GET', $tabla, ['select' => 'id', 'nombre' => 'eq.' . $nombre, 'limit' => 1]);
        $cache[$clave] = srv_ok($r) && !empty($r['data'][0]['id']) ? (int) $r['data'][0]['id'] : null;
    }
    return $cache[$clave];
}

/** Valida los datos de un alumno. Devuelve el error o null. */
function validar_alumno(array $d): ?string
{
    if (!preg_match('/^[A-Za-z0-9._-]{4,20}$/', (string) $d['matricula'])) {
        return 'La matrícula debe tener de 4 a 20 caracteres (letras, números, punto, guion).';
    }
    if ($d['nombre'] === '' || $d['apellidos'] === '') {
        return 'Nombre y apellidos son obligatorios.';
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
    if ($d['telefono'] !== '' && !preg_match('/^\d{10}$/', preg_replace('/\D/', '', $d['telefono']) ?? '')) {
        return 'El teléfono del alumno debe tener 10 dígitos.';
    }
    if ($d['cp'] !== '' && !preg_match('/^\d{5}$/', $d['cp'])) {
        return 'El código postal debe tener 5 dígitos.';
    }
    if ($d['tutor_telefono'] !== '' && !preg_match('/^\d{10}$/', preg_replace('/\D/', '', $d['tutor_telefono']) ?? '')) {
        return 'El teléfono del tutor debe tener 10 dígitos.';
    }
    return null;
}

/** Normaliza los campos de un alumno (de un formulario o de una fila de Excel). */
function alumno_normalizado(array $d): array
{
    $texto = static fn(string $k, int $max = 120): string => mb_substr(trim((string) ($d[$k] ?? '')), 0, $max);

    return [
        'matricula'        => normalizar_matricula($texto('matricula', 30)),
        'nombre'           => $texto('nombre'),
        'apellidos'        => $texto('apellidos'),
        'curp'             => strtoupper(str_replace(' ', '', $texto('curp', 20))),
        'fecha_nacimiento' => function_exists('fecha_de_excel') ? fecha_de_excel($texto('fecha_nacimiento', 12)) : $texto('fecha_nacimiento', 10),
        'correo'           => strtolower($texto('correo')),
        'telefono'         => $texto('telefono', 20),
        'calle'            => $texto('calle'),
        'numero'           => $texto('numero', 20),
        'colonia'          => $texto('colonia'),
        'municipio'        => $texto('municipio'),
        'estado'           => $texto('estado'),
        'cp'               => $texto('cp', 5),
        'grupo_id'         => $texto('grupo_id', 40),
        'tutor_nombre'     => $texto('tutor_nombre'),
        'tutor_apellidos'  => $texto('tutor_apellidos'),
        'tutor_telefono'   => $texto('tutor_telefono', 20),
        'parentesco'       => $texto('parentesco', 30),
    ];
}

/**
 * Da de alta a un alumno completo: persona, alumno, cuenta de acceso, perfil,
 * grupo y tutor. Si algo falla, deshace lo que alcanzó a crear.
 *
 * @return array{ok:bool,error?:string,id?:string,matricula?:string,clave?:string}
 */
function alta_alumno(array $d, array $actor): array
{
    $d = alumno_normalizado($d);

    if (($error = validar_alumno($d)) !== null) {
        return ['ok' => false, 'error' => $error];
    }

    $ciclo = null;
    if ($d['grupo_id'] !== '') {
        if (!es_uuid($d['grupo_id'])) {
            return ['ok' => false, 'error' => 'Grupo no válido.'];
        }
        $g = srv('GET', 'grupos', ['select' => 'id,ciclo_id', 'id' => 'eq.' . $d['grupo_id'], 'limit' => 1]);
        if (!srv_ok($g) || empty($g['data'][0]['ciclo_id'])) {
            return ['ok' => false, 'error' => 'No se encontró el grupo elegido.'];
        }
        $ciclo = (string) $g['data'][0]['ciclo_id'];
    }

    $existe = srv('GET', 'alumnos', ['select' => 'persona_id', 'matricula' => 'eq.' . $d['matricula'], 'limit' => 1]);
    if (srv_ok($existe) && !empty($existe['data'])) {
        return ['ok' => false, 'error' => 'Ya existe un alumno con la matrícula ' . $d['matricula'] . '.'];
    }

    $clave = clave_temporal();
    $correo_acceso = correo_de_alumno($d['matricula']);
    $personas = [];
    $cuenta = null;

    $deshacer = static function (string $error) use (&$personas, &$cuenta): array {
        foreach ($personas as $id) {
            persona_borrar($id);
        }
        if ($cuenta !== null) {
            auth_admin_borrar($cuenta);
        }
        return ['ok' => false, 'error' => $error];
    };

    // 0. Domicilio (opcional)
    $direccion = null;
    if ($d['calle'] !== '') {
        $dr = srv('POST', 'direcciones', [], [array_filter([
            'calle' => $d['calle'], 'numero_exterior' => $d['numero'] ?: null, 'colonia' => $d['colonia'] ?: null,
            'municipio' => $d['municipio'] ?: null, 'estado' => $d['estado'] ?: null, 'codigo_postal' => $d['cp'] ?: null,
        ], static fn($v) => $v !== null)]);
        if (!srv_ok($dr) || empty($dr['data'][0]['id'])) {
            return ['ok' => false, 'error' => 'No se pudo guardar el domicilio: ' . srv_error($dr)];
        }
        $direccion = (string) $dr['data'][0]['id'];
    }

    // 1. Persona
    $p = srv('POST', 'personas', [], [array_filter([
        'direccion_id'     => $direccion,
        'nombre'           => $d['nombre'],
        'apellidos'        => $d['apellidos'],
        'curp'             => $d['curp'] ?: null,
        'fecha_nacimiento' => $d['fecha_nacimiento'] ?: null,
        'correo'           => $d['correo'] ?: null,
    ], static fn($v) => $v !== null)]);
    if (!srv_ok($p) || empty($p['data'][0]['id'])) {
        return ['ok' => false, 'error' => srv_error($p)];
    }
    $persona = (string) $p['data'][0]['id'];
    $personas[] = $persona;

    if ($d['telefono'] !== '') {
        $tipo_tel = catalogo_id('tipos_telefono', 'Celular');
        if ($tipo_tel !== null) {
            srv('POST', 'telefonos', [], [[
                'persona_id' => $persona, 'tipo_telefono_id' => $tipo_tel,
                'numero' => preg_replace('/\D/', '', $d['telefono']), 'es_principal' => true,
            ]], 'return=minimal');
        }
    }

    // 2. Alumno
    $a = srv('POST', 'alumnos', [], [[
        'persona_id'    => $persona,
        'matricula'     => $d['matricula'],
        'correo_acceso' => $correo_acceso,
        'fecha_ingreso' => date('Y-m-d'),
    ]], 'return=minimal');
    if (!srv_ok($a)) {
        return $deshacer(srv_error($a));
    }

    // 3. Cuenta de acceso + perfil
    $c = auth_admin_crear($correo_acceso, $clave);
    if (!$c['ok']) {
        return $deshacer($c['error']);
    }
    $cuenta = $c['id'];

    $pf = srv('POST', 'perfiles', [], [[
        'id' => $cuenta, 'persona_id' => $persona, 'rol' => 'alumno', 'debe_cambiar_password' => true,
    ]], 'return=minimal');
    if (!srv_ok($pf)) {
        return $deshacer(srv_error($pf));
    }

    // 4. Grupo
    if ($ciclo !== null) {
        $ag = srv('POST', 'alumno_grupo', [], [[
            'alumno_id' => $persona, 'grupo_id' => $d['grupo_id'], 'ciclo_id' => $ciclo,
        ]], 'return=minimal');
        if (!srv_ok($ag)) {
            return $deshacer(srv_error($ag));
        }
    }

    // 5. Tutor (opcional; si falla no se pierde el alumno)
    $aviso = null;
    if ($d['tutor_nombre'] !== '' && $d['tutor_apellidos'] !== '') {
        $t = srv('POST', 'personas', [], [['nombre' => $d['tutor_nombre'], 'apellidos' => $d['tutor_apellidos']]]);
        if (srv_ok($t) && !empty($t['data'][0]['id'])) {
            $tutor = (string) $t['data'][0]['id'];
            $ok = srv_ok(srv('POST', 'tutores', [], [['persona_id' => $tutor]], 'return=minimal'));
            $ok = $ok && srv_ok(srv('POST', 'alumno_tutor', [], [array_filter([
                'alumno_id' => $persona, 'tutor_id' => $tutor, 'contacto_principal' => true,
                'parentesco_id' => $d['parentesco'] !== '' ? catalogo_id('parentescos', $d['parentesco']) : null,
            ], static fn($v) => $v !== null)], 'return=minimal'));
            if ($ok && $d['tutor_telefono'] !== '') {
                $tipo = catalogo_id('tipos_telefono', 'Celular');
                if ($tipo !== null) {
                    srv('POST', 'telefonos', [], [[
                        'persona_id' => $tutor, 'tipo_telefono_id' => $tipo,
                        'numero' => preg_replace('/\D/', '', $d['tutor_telefono']), 'es_principal' => true,
                    ]], 'return=minimal');
                }
            }
            if (!$ok) {
                persona_borrar($tutor);
                $aviso = 'El alumno se creó, pero no se pudo registrar al tutor.';
            }
        } else {
            $aviso = 'El alumno se creó, pero no se pudo registrar al tutor.';
        }
    }

    bitacora_registrar($actor, 'alta_alumno', 'alumnos', $persona, ['matricula' => $d['matricula']]);

    return ['ok' => true, 'id' => $persona, 'matricula' => $d['matricula'], 'clave' => $clave, 'aviso' => $aviso];
}

/**
 * Alta de docente con cuenta de acceso (entra con su correo institucional).
 *
 * @return array{ok:bool,error?:string,id?:string,clave?:string}
 */
function alta_docente(array $d, array $actor): array
{
    $nombre = mb_substr(trim((string) ($d['nombre'] ?? '')), 0, 120);
    $apellidos = mb_substr(trim((string) ($d['apellidos'] ?? '')), 0, 120);
    $correo = strtolower(trim((string) ($d['correo'] ?? '')));
    $cedula = mb_substr(trim((string) ($d['cedula'] ?? '')), 0, 20);
    $area = trim((string) ($d['area'] ?? ''));

    if ($nombre === '' || $apellidos === '') {
        return ['ok' => false, 'error' => 'Nombre y apellidos son obligatorios.'];
    }
    if (!filter_var($correo, FILTER_VALIDATE_EMAIL)) {
        return ['ok' => false, 'error' => 'El correo es obligatorio: con él entrará al portal.'];
    }

    $clave = clave_temporal();
    $p = srv('POST', 'personas', [], [['nombre' => $nombre, 'apellidos' => $apellidos, 'correo' => $correo]]);
    if (!srv_ok($p) || empty($p['data'][0]['id'])) {
        return ['ok' => false, 'error' => srv_error($p)];
    }
    $persona = (string) $p['data'][0]['id'];

    $area_id = $area !== '' ? catalogo_id('areas', $area) : null;
    $dc = srv('POST', 'docentes', [], [array_filter([
        'persona_id' => $persona, 'cedula' => $cedula ?: null, 'area_id' => $area_id,
    ], static fn($v) => $v !== null)], 'return=minimal');
    if (!srv_ok($dc)) {
        persona_borrar($persona);
        return ['ok' => false, 'error' => srv_error($dc)];
    }

    $c = auth_admin_crear($correo, $clave);
    if (!$c['ok']) {
        persona_borrar($persona);
        return ['ok' => false, 'error' => $c['error']];
    }

    $pf = srv('POST', 'perfiles', [], [[
        'id' => $c['id'], 'persona_id' => $persona, 'rol' => 'docente', 'debe_cambiar_password' => true,
    ]], 'return=minimal');
    if (!srv_ok($pf)) {
        persona_borrar($persona);
        auth_admin_borrar($c['id']);
        return ['ok' => false, 'error' => srv_error($pf)];
    }

    bitacora_registrar($actor, 'alta_docente', 'docentes', $persona, ['correo' => $correo]);

    return ['ok' => true, 'id' => $persona, 'clave' => $clave];
}

/**
 * Crea la cuenta de acceso de un docente que ya existe como persona
 * (por ejemplo, los docentes de seed_demo.sql). Usa su correo como usuario.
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
