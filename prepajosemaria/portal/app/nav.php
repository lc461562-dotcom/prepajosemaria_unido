<?php
declare(strict_types=1);

/**
 * Menú lateral por rol.
 *
 * Cada elemento: clave => [etiqueta, url]. La clave sirve para marcar la
 * sección activa. Para rediseñar el menú solo se toca este archivo y layout.php.
 *
 * @param string|null $id_alumno  Alumno en pantalla (administración y tutores).
 */
function menu_portal(string $rol, ?string $id_alumno = null): array
{
    $agregar_alumno = static fn(string $url): string => $id_alumno !== null
        ? $url . (str_contains($url, '?') ? '&' : '?') . 'alumno=' . rawurlencode($id_alumno)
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

        if ($rol === 'alumno' || $id_alumno !== null) {
            $menu += [
                'ficha'           => ['Datos generales', $agregar_alumno('panel.php?s=ficha'), '◯'],
                'horario'         => ['Horario', $agregar_alumno('panel.php?s=horario'), '◷'],
                'calificaciones'  => ['Calificaciones', $agregar_alumno('panel.php?s=calificaciones'), '▤'],
                'asistencia'      => ['Asistencias', $agregar_alumno('panel.php?s=asistencia'), '✓'],
                'kardex'          => ['Kardex', $agregar_alumno('panel.php?s=kardex'), '❖'],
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
