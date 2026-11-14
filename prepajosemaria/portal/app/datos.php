<?php
declare(strict_types=1);

/**
 * Consultas del portal.
 *
 * Todas usan el token del usuario: el RLS decide qué filas llegan.
 * Las vistas ya resuelven los joins; aquí solo se piden columnas y orden.
 */

function datos_alumno(string $token, string $id_alumno): ?array
{
    $respuesta = supabase_consulta('GET', 'vista_alumno_detalle', [
        'select'    => '*',
        'id_alumno' => 'eq.' . $id_alumno,
        'limit'     => 1,
    ], null, $token);

    if ($respuesta['status'] !== 200 || !is_array($respuesta['data']) || $respuesta['data'] === []) {
        if ($respuesta['status'] !== 200) {
            error_log('portal: ficha de alumno: ' . http_mensaje($respuesta));
        }
        return null;
    }

    return $respuesta['data'][0];
}

function datos_horario(string $token, string $id_alumno): array
{
    $respuesta = supabase_consulta('GET', 'vista_horario_alumno', [
        'select'    => '*',
        'id_alumno' => 'eq.' . $id_alumno,
        'order'     => 'dia_semana.asc,hora_inicio.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

function datos_boleta(string $token, string $id_alumno): array
{
    $respuesta = supabase_consulta('GET', 'vista_boleta', [
        'select'    => '*',
        'id_alumno' => 'eq.' . $id_alumno,
        'order'     => 'orden.asc,materia.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

function datos_asistencia(string $token, string $id_alumno): array
{
    $respuesta = supabase_consulta('GET', 'vista_asistencia_resumen', [
        'select'    => '*',
        'id_alumno' => 'eq.' . $id_alumno,
        'order'     => 'materia.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/**
 * Lista paginada de alumnos para administración.
 *
 * @return array{filas:array,total:int,pagina:int,paginas:int,por_pagina:int}
 */
function datos_lista_alumnos(string $token, string $busqueda, int $pagina, int $por_pagina = 25): array
{
    $pagina = max(1, $pagina);
    $por_pagina = max(5, min(100, $por_pagina));

    $consulta = [
        'select' => 'id_alumno,matricula,nombre,apellidos,semestre,grupo,turno,ciclo',
        'order'  => 'apellidos.asc,nombre.asc',
        'limit'  => $por_pagina,
        'offset' => ($pagina - 1) * $por_pagina,
    ];

    $busqueda = trim($busqueda);
    if ($busqueda !== '') {
        // Solo letras, números, espacios, punto y guion: evita romper el filtro.
        $limpia = preg_replace('/[^\p{L}\p{N} .\-]/u', '', $busqueda) ?? '';
        if ($limpia !== '') {
            $consulta['or'] = '(nombre.ilike.*' . $limpia . '*,'
                . 'apellidos.ilike.*' . $limpia . '*,'
                . 'matricula.ilike.*' . $limpia . '*)';
        }
    }

    $respuesta = supabase_consulta(
        'GET',
        'vista_alumno_detalle',
        $consulta,
        null,
        $token,
        false,
        'count=exact'
    );

    $filas = $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];

    if ($respuesta['status'] !== 200) {
        error_log('portal: lista de alumnos: ' . http_mensaje($respuesta));
    }

    $total = count($filas);
    $rango = $respuesta['headers']['content-range'] ?? '';
    if (is_string($rango) && str_contains($rango, '/')) {
        $posible = substr($rango, strpos($rango, '/') + 1);
        if (ctype_digit($posible)) {
            $total = (int) $posible;
        }
    }

    $paginas = max(1, (int) ceil($total / $por_pagina));

    return [
        'filas'      => $filas,
        'total'      => $total,
        'pagina'     => $pagina,
        'paginas'    => $paginas,
        'por_pagina' => $por_pagina,
    ];
}

/** Materias y grupos que imparte un docente. */
function datos_docente_asignaciones(string $token, string $id_persona): array
{
    $respuesta = supabase_consulta('GET', 'asignaciones', [
        'select'     => 'id_asignacion,grupos(semestre,nombre,turno),materias(nombre,clave)',
        'id_docente' => 'eq.' . $id_persona,
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/** Alumnos vinculados a un tutor, con búsqueda opcional. */
function datos_tutor_alumnos(string $token, string $id_persona, string $busqueda = ''): array
{
    $vinculos = supabase_consulta('GET', 'alumno_tutor', [
        'select' => 'id_alumno',
        'id_tutor' => 'eq.' . $id_persona,
    ], null, $token);

    if ($vinculos['status'] !== 200 || !is_array($vinculos['data']) || $vinculos['data'] === []) {
        return [];
    }

    $ids_alumnos = [];
    foreach ($vinculos['data'] as $vinculo) {
        $id_alumno_vinculado = (string) ($vinculo['id_alumno'] ?? '');
        if (es_uuid($id_alumno_vinculado)) {
            $ids_alumnos[] = $id_alumno_vinculado;
        }
    }

    if ($ids_alumnos === []) {
        return [];
    }

    $consulta = [
        'select'    => 'id_alumno,matricula,nombre,apellidos,semestre,grupo,turno,ciclo',
        'id_alumno' => 'in.(' . implode(',', $ids_alumnos) . ')',
        'order'     => 'apellidos.asc,nombre.asc',
    ];

    $busqueda = trim($busqueda);
    if ($busqueda !== '') {
        $limpia = preg_replace('/[^\p{L}\p{N} .\-]/u', '', $busqueda) ?? '';
        if ($limpia !== '') {
            $consulta['or'] = '(nombre.ilike.*' . $limpia . '*,'
                . 'apellidos.ilike.*' . $limpia . '*,'
                . 'matricula.ilike.*' . $limpia . '*)';
        }
    }

    $respuesta = supabase_consulta('GET', 'vista_alumno_detalle', $consulta, null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/** Historial por ciclo (vista_kardex). */
function datos_kardex(string $token, string $id_alumno): array
{
    $respuesta = supabase_consulta('GET', 'vista_kardex', [
        'select'    => '*',
        'id_alumno' => 'eq.' . $id_alumno,
        'order'     => 'ciclo.asc,semestre.asc,materia.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/* ---------------------------- Docentes ------------------------------ */

/** Asignaciones (materia + grupo) de un docente, con el ciclo de cada grupo. */
function datos_cargas_docente(string $token, string $id_persona): array
{
    $respuesta = supabase_consulta('GET', 'asignaciones', [
        'select'     => 'id_asignacion,id_docente,grupos(id_grupo,semestre,nombre,turno,aulas(nombre),id_ciclo_escolar,ciclos_escolares(nombre,activo)),materias(nombre,clave)',
        'id_docente' => 'eq.' . $id_persona,
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

function datos_asignacion(string $token, string $id_asignacion): ?array
{
    $respuesta = supabase_consulta('GET', 'asignaciones', [
        'select'        => 'id_asignacion,id_docente,id_grupo,grupos(id_grupo,semestre,nombre,turno,id_ciclo_escolar,ciclos_escolares(nombre,activo)),materias(nombre,clave)',
        'id_asignacion' => 'eq.' . $id_asignacion,
        'limit'         => 1,
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) && $respuesta['data'] !== [] ? $respuesta['data'][0] : null;
}

/** Alumnos activos de un grupo, ordenados por apellidos. */
function datos_alumnos_grupo(string $token, string $id_grupo): array
{
    $respuesta = supabase_consulta('GET', 'alumno_grupo', [
        'select'   => 'id_alumno,alumnos(matricula,personas(nombre,apellido_paterno,apellido_materno))',
        'id_grupo' => 'eq.' . $id_grupo,
        'activo'   => 'eq.true',
    ], null, $token);

    if ($respuesta['status'] !== 200 || !is_array($respuesta['data'])) {
        return [];
    }

    $alumnos = [];
    foreach ($respuesta['data'] as $fila) {
        $alumno = is_array($fila['alumnos'] ?? null) ? $fila['alumnos'] : [];
        $persona = is_array($alumno['personas'] ?? null) ? $alumno['personas'] : [];
        $alumnos[] = [
            'id_alumno' => (string) $fila['id_alumno'],
            'matricula' => (string) ($alumno['matricula'] ?? ''),
            'nombre'    => (string) ($persona['nombre'] ?? ''),
            'apellidos' => apellidos_de($persona),
        ];
    }

    usort($alumnos, static fn($primero, $segundo) => strcasecmp($primero['apellidos'] . $primero['nombre'], $segundo['apellidos'] . $segundo['nombre']));

    return $alumnos;
}

function datos_periodos(string $token, string $id_ciclo_escolar): array
{
    $respuesta = supabase_consulta('GET', 'periodos_evaluacion', [
        'select'           => 'id_periodo_evaluacion,nombre,orden',
        'id_ciclo_escolar' => 'eq.' . $id_ciclo_escolar,
        'order'            => 'orden.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/** @return array<string,string> id_alumno => calificacion */
function datos_calificaciones_asignacion(string $token, string $id_asignacion, string $id_periodo_evaluacion): array
{
    $respuesta = supabase_consulta('GET', 'calificaciones', [
        'select'                => 'id_alumno,calificacion',
        'id_asignacion'         => 'eq.' . $id_asignacion,
        'id_periodo_evaluacion' => 'eq.' . $id_periodo_evaluacion,
    ], null, $token);

    $mapa = [];
    if ($respuesta['status'] === 200 && is_array($respuesta['data'])) {
        foreach ($respuesta['data'] as $calificacion) {
            $mapa[(string) $calificacion['id_alumno']] = (string) $calificacion['calificacion'];
        }
    }
    return $mapa;
}

/** @return array<string,string> id_alumno => estado */
function datos_asistencias_asignacion(string $token, string $id_asignacion, string $fecha): array
{
    $respuesta = supabase_consulta('GET', 'asistencias', [
        'select'        => 'id_alumno,estado',
        'id_asignacion' => 'eq.' . $id_asignacion,
        'fecha'         => 'eq.' . $fecha,
    ], null, $token);

    $mapa = [];
    if ($respuesta['status'] === 200 && is_array($respuesta['data'])) {
        foreach ($respuesta['data'] as $asistencia) {
            $mapa[(string) $asistencia['id_alumno']] = (string) $asistencia['estado'];
        }
    }
    return $mapa;
}
