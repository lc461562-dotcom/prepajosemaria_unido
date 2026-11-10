<?php
declare(strict_types=1);

/**
 * Panel de consulta: alumno, tutor y administración.
 *
 *   panel.php                       lista (administración/tutor) o datos del alumno
 *   panel.php?s=horario             secciones: ficha, horario, calificaciones,
 *                                   asistencia, kardex
 *   panel.php?alumno=UUID&s=...     para administración y tutores
 *
 * El RLS de Supabase es la última barrera: aunque alguien cambie el UUID de
 * la URL, la base solo devuelve lo que a esa cuenta le toca ver.
 */

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/pagina.php';

[$usuario, $token] = portal_inicio();

$rol = (string) $usuario['rol'];
$personaId = (string) $usuario['persona_id'];
$seccion = campo('s', 20, 'get') ?: ($rol === 'alumno' ? 'resumen' : 'ficha');
$busqueda = campo('q', 80, 'get');
$pagina = max(1, (int) campo('pagina', 6, 'get'));

if (!in_array($rol, ['alumno', 'tutor', 'admin', 'control_escolar'], true)) {
    // El docente tiene su propio panel.
    redirigir($rol === 'docente' ? 'docente.php' : 'clave.php');
}

/* ---- ¿De qué alumno se trata? ---- */
$alumnoId = null;
if ($rol === 'alumno') {
    $alumnoId = es_uuid($personaId) ? $personaId : null;
    if ($alumnoId === null) {
        portal_render('Datos generales', 'ficha', vista_aviso('Tu cuenta no está ligada a un expediente de alumno. Pide apoyo en Control escolar.'));
    }
} else {
    $pedido = campo('alumno', 40, 'get');
    $alumnoId = es_uuid($pedido) ? $pedido : null;
}

/* ---- Sin alumno elegido: lista ---- */
if ($alumnoId === null) {
    if ($rol === 'tutor') {
        $alumnos = datos_tutor_alumnos($token, $personaId, $busqueda);
        $lista = [
            'filas' => $alumnos, 'total' => count($alumnos), 'pagina' => 1, 'paginas' => 1,
            'por_pagina' => max(1, count($alumnos)),
        ];
    } else {
        $lista = datos_lista_alumnos($token, $busqueda, $pagina, 25);
    }

    portal_render(
        $rol === 'tutor' ? 'Mis alumnos' : 'Alumnos',
        'alumnos',
        vista_lista_alumnos($lista, $busqueda)
    );
}

/* ---- Con alumno ---- */
$ficha = datos_alumno($token, $alumnoId);
$menu = menu_portal($rol, $rol === 'alumno' ? null : $alumnoId);

if ($ficha === null) {
    portal_render('Alumno', 'alumnos', vista_aviso('No se encontró el expediente o no tienes permiso para verlo.'), $menu);
}

$volver = '';
if ($rol !== 'alumno') {
    $volver = '<div class="contenedor"><a class="boton-volver" href="panel.php?' . e(http_build_query(['q' => $busqueda, 'pagina' => $pagina])) . '">← Volver a la lista</a></div>';
}

$secciones = [
    'resumen'        => ['Resumen', static fn() => vista_resumen_alumno($ficha, datos_boleta($token, $alumnoId))],
    'ficha'          => ['Datos generales', static fn() => vista_ficha($ficha) . (es_administrativo($rol) ? vista_acciones_admin($alumnoId) : '')],
    'horario'        => ['Horario', static fn() => vista_horario(datos_horario($token, $alumnoId))],
    'calificaciones' => ['Calificaciones', static fn() => vista_boleta(datos_boleta($token, $alumnoId))],
    'asistencia'     => ['Asistencias', static fn() => vista_asistencia(datos_asistencia($token, $alumnoId))],
    'kardex'         => ['Kardex', static fn() => vista_kardex(datos_kardex($token, $alumnoId))],
];

if (!isset($secciones[$seccion]) || ($seccion === 'resumen' && $rol !== 'alumno')) {
    $seccion = $rol === 'alumno' ? 'resumen' : 'ficha';
}

$nombre_alumno = trim(($ficha['nombre'] ?? '') . ' ' . ($ficha['apellidos'] ?? ''));
$encabezado = $rol === 'alumno' ? '' : '<div class="contenedor"><p class="panel-contexto">Alumno: <strong>' . e($nombre_alumno) . '</strong> · ' . e($ficha['matricula'] ?? '') . '</p></div>';

portal_render(
    $secciones[$seccion][0],
    $seccion,
    $volver . $encabezado . '<div class="contenedor">' . $secciones[$seccion][1]() . '</div>',
    $menu
);
