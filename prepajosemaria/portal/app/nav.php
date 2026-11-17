<?php
declare(strict_types=1);

/**
 * Menú lateral por rol.
 *
 * Cada elemento: clave => [etiqueta, url, icono, grupo]. La clave sirve para
 * marcar la sección activa. Los elementos que llevan «grupo» se dibujan juntos
 * en un recuadro con ese título (el expediente del alumno que está en pantalla),
 * para que no se confundan con las opciones generales del menú.
 * Para rediseñar el menú solo se toca este archivo y layout.php.
 *
 * @param string|null $id_alumno      Alumno en pantalla (administración y tutores).
 * @param string      $nombre_alumno  Nombre para el título del recuadro.
 */

function icono_menu(string $nombre): string
{
    $archivos = [
        'resumen' => 'inicio',
        'usuarios' => 'nosotros',
        'usuario' => 'usuario',
        'calendario' => 'reloj',
        'calificaciones' => 'excelencia',
        'asistencia' => 'acta',
        'kardex' => 'certificado',
        'alta' => 'alta',
        'importar' => 'importar',
        'docentes' => 'docentes',
        'grupos' => 'grupos',
        'aspirantes' => 'aspirantes',
        'bitacora' => 'bitacora',
        'clave' => 'clave',
    ];

    $archivo = $archivos[$nombre] ?? $archivos['usuario'];

    return '<img class="icono-blanco" src="../img/iconos/' . $archivo . '.svg" alt="">';
}

function menu_portal(string $rol, ?string $id_alumno = null, string $nombre_alumno = ''): array
{
    // Solo administración y tutores ven el expediente como un recuadro aparte.
    $grupo = $id_alumno !== null ? ($nombre_alumno !== '' ? 'Expediente de ' . $nombre_alumno : 'Expediente del alumno') : null;

    $agregar_alumno = static fn(string $url): string => $id_alumno !== null
        ? $url . (str_contains($url, '?') ? '&' : '?') . 'alumno=' . rawurlencode($id_alumno)
        : $url;

    $clave = ['clave' => ['Cambiar contraseña', 'clave.php', icono_menu('clave')]];

    if ($rol === 'alumno' || $rol === 'tutor' || es_administrativo($rol)) {
        $menu = [];

        if ($rol === 'alumno') {
            $menu['resumen'] = ['Resumen', 'panel.php?s=resumen', icono_menu('resumen')];
        } elseif ($rol === 'tutor') {
            $menu['alumnos'] = ['Mis alumnos', 'panel.php', icono_menu('usuarios')];
        } else {
            $menu['alumnos'] = ['Alumnos', 'panel.php', icono_menu('usuarios')];
        }

        if ($rol === 'alumno' || $id_alumno !== null) {
            $menu += [
                'ficha'           => ['Datos generales', $agregar_alumno('panel.php?s=ficha'), icono_menu('usuario'), $grupo],
                'horario'         => ['Horario', $agregar_alumno('panel.php?s=horario'), icono_menu('calendario'), $grupo],
                'calificaciones'  => ['Calificaciones', $agregar_alumno('panel.php?s=calificaciones'), icono_menu('calificaciones'), $grupo],
                'asistencia'      => ['Asistencias', $agregar_alumno('panel.php?s=asistencia'), icono_menu('asistencia'), $grupo],
                'kardex'          => ['Kardex', $agregar_alumno('panel.php?s=kardex'), icono_menu('kardex'), $grupo],
            ];
        }

        if (es_administrativo($rol)) {
            $menu += [
                'alta'       => ['Alta de alumno', 'alumno_nuevo.php', icono_menu('alta')],
                'importar'   => ['Importar alumnos', 'importar.php', icono_menu('importar')],
                'docentes'   => ['Docentes', 'docentes.php', icono_menu('docentes')],
                'grupos'     => ['Grupos y materias', 'grupos.php', icono_menu('grupos')],
                'aspirantes' => ['Aspirantes', 'aspirantes.php', icono_menu('aspirantes')],
                'bitacora'   => ['Bitácora', 'bitacora.php', icono_menu('bitacora')],
            ];
        }

        return $menu + $clave;
    }

    if ($rol === 'docente') {
        return ['grupos' => ['Mis grupos', 'docente.php', icono_menu('grupos')]] + $clave;
    }

    return $clave;
}
