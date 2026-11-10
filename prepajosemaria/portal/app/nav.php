<?php
declare(strict_types=1);

/**
 * Menú lateral por rol.
 *
 * Cada elemento: clave => [etiqueta, url]. La clave sirve para marcar la
 * sección activa. Para rediseñar el menú solo se toca este archivo y layout.php.
 *
 * @param string|null $alumno_id  Alumno en pantalla (administración y tutores).
 */
function menu_portal(string $rol, ?string $alumno_id = null): array
{
    $con = static fn(string $url): string => $alumno_id !== null
        ? $url . (str_contains($url, '?') ? '&' : '?') . 'alumno=' . rawurlencode($alumno_id)
        : $url;

    $clave = ['clave' => ['Cambiar contraseña', 'clave.php', '⚿']];

    if ($rol === 'alumno' || $rol === 'tutor' || es_administrativo($rol)) {
        $menu = [];

        if ($rol === 'alumno') {
            $menu['resumen'] = ['Resumen', 'panel.php?s=resumen', '▦'];
        } elseif ($rol === 'tutor') {
            $menu['alumnos'] = ['Mis alumnos', 'panel.php', '▦'];
        } else {
            $menu['alumnos'] = ['Alumnos', 'panel.php', '▦'];
        }

        if ($rol === 'alumno' || $alumno_id !== null) {
            $menu += [
                'ficha'           => ['Datos generales', $con('panel.php?s=ficha'), '◯'],
                'horario'         => ['Horario', $con('panel.php?s=horario'), '◷'],
                'calificaciones'  => ['Calificaciones', $con('panel.php?s=calificaciones'), '▤'],
                'asistencia'      => ['Asistencias', $con('panel.php?s=asistencia'), '✓'],
                'kardex'          => ['Kardex', $con('panel.php?s=kardex'), '❖'],
            ];
        }

        if (es_administrativo($rol)) {
            $menu += [
                'alta'       => ['Alta de alumno', 'alumno_nuevo.php', '+'],
                'importar'   => ['Importar alumnos', 'importar.php', '⇪'],
                'docentes'   => ['Docentes', 'docentes.php', '☺'],
                'grupos'     => ['Grupos y materias', 'grupos.php', '▥'],
                'aspirantes' => ['Aspirantes', 'aspirantes.php', '✉'],
                'bitacora'   => ['Bitácora', 'bitacora.php', '☰'],
            ];
        }

        return $menu + $clave;
    }

    if ($rol === 'docente') {
        return ['grupos' => ['Mis grupos', 'docente.php', '▤']] + $clave;
    }

    return $clave;
}
