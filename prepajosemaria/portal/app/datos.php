<?php
declare(strict_types=1);

/**
 * Consultas del portal.
 *
 * Todas usan el token del usuario: el RLS decide qué filas llegan.
 * Las vistas ya resuelven los joins; aquí solo se piden columnas y orden.
 */

function datos_alumno(string $token, string $alumno_id): ?array
{
    $respuesta = sb_rest('GET', 'vista_alumno_detalle', [
        'select' => '*',
        'id'     => 'eq.' . $alumno_id,
        'limit'  => 1,
    ], null, $token);

    if ($respuesta['status'] !== 200 || !is_array($respuesta['data']) || $respuesta['data'] === []) {
        if ($respuesta['status'] !== 200) {
            error_log('portal: ficha de alumno: ' . http_mensaje($respuesta));
        }
        return null;
    }

    return $respuesta['data'][0];
}

function datos_horario(string $token, string $alumno_id): array
{
    $respuesta = sb_rest('GET', 'vista_horario_alumno', [
        'select' => '*',
        'alumno_id' => 'eq.' . $alumno_id,
        'order'  => 'dia.asc,hora_inicio.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

function datos_boleta(string $token, string $alumno_id): array
{
    $respuesta = sb_rest('GET', 'vista_boleta', [
        'select' => '*',
        'alumno_id' => 'eq.' . $alumno_id,
        'order'  => 'orden.asc,materia.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

function datos_asistencia(string $token, string $alumno_id): array
{
    $respuesta = sb_rest('GET', 'vista_asistencia_resumen', [
        'select' => '*',
        'alumno_id' => 'eq.' . $alumno_id,
        'order'  => 'materia.asc',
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
        'select' => 'id,matricula,nombre,apellidos,semestre,grupo,turno,ciclo',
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

    $respuesta = sb_rest(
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
function datos_docente_asignaciones(string $token, string $persona_id): array
{
    $respuesta = sb_rest('GET', 'asignaciones', [
        'select' => 'id,grupos(semestre,nombre,turno),materias(nombre,clave)',
        'docente_id' => 'eq.' . $persona_id,
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/** Alumnos vinculados a un tutor, con búsqueda opcional. */
function datos_tutor_alumnos(string $token, string $persona_id, string $busqueda = ''): array
{
    $vinculos = sb_rest('GET', 'alumno_tutor', [
        'select' => 'alumno_id',
        'tutor_id' => 'eq.' . $persona_id,
    ], null, $token);

    if ($vinculos['status'] !== 200 || !is_array($vinculos['data']) || $vinculos['data'] === []) {
        return [];
    }

    $ids = [];
    foreach ($vinculos['data'] as $vinculo) {
        $id = (string) ($vinculo['alumno_id'] ?? '');
        if (es_uuid($id)) {
            $ids[] = $id;
        }
    }

    if ($ids === []) {
        return [];
    }

    $consulta = [
        'select' => 'id,matricula,nombre,apellidos,semestre,grupo,turno,ciclo',
        'id'     => 'in.(' . implode(',', $ids) . ')',
        'order'  => 'apellidos.asc,nombre.asc',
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

    $respuesta = sb_rest('GET', 'vista_alumno_detalle', $consulta, null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/** Historial por ciclo (vista_kardex, migración 0009). */
function datos_kardex(string $token, string $alumno_id): array
{
    $respuesta = sb_rest('GET', 'vista_kardex', [
        'select' => '*',
        'alumno_id' => 'eq.' . $alumno_id,
        'order'  => 'ciclo.asc,semestre.asc,materia.asc',
    ], null, $token);

    return $respuesta['status'] === 200 && is_array($respuesta['data']) ? $respuesta['data'] : [];
}

/* ---------------------------- Docentes ------------------------------ */

/** Asignaciones (materia + grupo) de un docente, con el ciclo de cada grupo. */
function datos_cargas_docente(string $token, string $persona_id): array
{
    $r = sb_rest('GET', 'asignaciones', [
        'select'     => 'id,docente_id,grupos(id,semestre,nombre,turno,aulas(nombre),ciclo_id,ciclos_escolares(nombre,activo)),materias(nombre,clave)',
        'docente_id' => 'eq.' . $persona_id,
    ], null, $token);

    return $r['status'] === 200 && is_array($r['data']) ? $r['data'] : [];
}

function datos_asignacion(string $token, string $id): ?array
{
    $r = sb_rest('GET', 'asignaciones', [
        'select' => 'id,docente_id,grupo_id,grupos(id,semestre,nombre,turno,ciclo_id,ciclos_escolares(nombre,activo)),materias(nombre,clave)',
        'id'     => 'eq.' . $id,
        'limit'  => 1,
    ], null, $token);

    return $r['status'] === 200 && is_array($r['data']) && $r['data'] !== [] ? $r['data'][0] : null;
}

/** Alumnos activos de un grupo, ordenados por apellidos. */
function datos_alumnos_grupo(string $token, string $grupo_id): array
{
    $r = sb_rest('GET', 'alumno_grupo', [
        'select'   => 'alumno_id,alumnos(matricula,personas(nombre,apellido_paterno,apellido_materno))',
        'grupo_id' => 'eq.' . $grupo_id,
        'activo'   => 'eq.true',
    ], null, $token);

    if ($r['status'] !== 200 || !is_array($r['data'])) {
        return [];
    }

    $alumnos = [];
    foreach ($r['data'] as $fila) {
        $al = is_array($fila['alumnos'] ?? null) ? $fila['alumnos'] : [];
        $pe = is_array($al['personas'] ?? null) ? $al['personas'] : [];
        $alumnos[] = [
            'id'         => (string) $fila['alumno_id'],
            'matricula'  => (string) ($al['matricula'] ?? ''),
            'nombre'     => (string) ($pe['nombre'] ?? ''),
            'apellidos'  => apellidos_de($pe),
        ];
    }

    usort($alumnos, static fn($a, $b) => strcasecmp($a['apellidos'] . $a['nombre'], $b['apellidos'] . $b['nombre']));

    return $alumnos;
}

function datos_periodos(string $token, string $ciclo_id): array
{
    $r = sb_rest('GET', 'periodos_evaluacion', [
        'select'   => 'id,nombre,orden',
        'ciclo_id' => 'eq.' . $ciclo_id,
        'order'    => 'orden.asc',
    ], null, $token);

    return $r['status'] === 200 && is_array($r['data']) ? $r['data'] : [];
}

/** @return array<string,string> alumno_id => valor */
function datos_calificaciones_asignacion(string $token, string $asignacion_id, string $periodo_id): array
{
    $r = sb_rest('GET', 'calificaciones', [
        'select'        => 'alumno_id,valor',
        'asignacion_id' => 'eq.' . $asignacion_id,
        'periodo_id'    => 'eq.' . $periodo_id,
    ], null, $token);

    $mapa = [];
    if ($r['status'] === 200 && is_array($r['data'])) {
        foreach ($r['data'] as $f) {
            $mapa[(string) $f['alumno_id']] = (string) $f['valor'];
        }
    }
    return $mapa;
}

/** @return array<string,string> alumno_id => estado */
function datos_asistencias_asignacion(string $token, string $asignacion_id, string $fecha): array
{
    $r = sb_rest('GET', 'asistencias', [
        'select'        => 'alumno_id,estado',
        'asignacion_id' => 'eq.' . $asignacion_id,
        'fecha'         => 'eq.' . $fecha,
    ], null, $token);

    $mapa = [];
    if ($r['status'] === 200 && is_array($r['data'])) {
        foreach ($r['data'] as $f) {
            $mapa[(string) $f['alumno_id']] = (string) $f['estado'];
        }
    }
    return $mapa;
}
