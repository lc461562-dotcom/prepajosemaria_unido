<?php
declare(strict_types=1);

/**
 * Lee un archivo .env con el formato CLAVE=valor.
 *
 * No usa putenv(): la configuración vive en un arreglo y se pasa al resto
 * del portal. Así no se filtran variables al entorno del servidor.
 *
 * @return array<string,string>
 */
function cargar_env(string $archivo): array
{
    if (!is_file($archivo) || !is_readable($archivo)) {
        return [];
    }

    $datos = [];
    $lineas = file($archivo, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);

    foreach ($lineas as $linea) {
        $linea = trim($linea);

        if ($linea === '' || str_starts_with($linea, '#')) {
            continue;
        }

        if (str_starts_with($linea, 'export ')) {
            $linea = trim(substr($linea, 7));
        }

        $posicion = strpos($linea, '=');
        if ($posicion === false) {
            continue;
        }

        $clave = trim(substr($linea, 0, $posicion));
        $valor = trim(substr($linea, $posicion + 1));

        if ($clave === '') {
            continue;
        }

        // Quita comillas simples o dobles que envuelvan todo el valor.
        $largo = strlen($valor);
        if ($largo >= 2) {
            $primero = $valor[0];
            $ultimo  = $valor[$largo - 1];
            if (($primero === '"' && $ultimo === '"') || ($primero === "'" && $ultimo === "'")) {
                $valor = substr($valor, 1, -1);
            }
        }

        $datos[$clave] = $valor;
    }

    return $datos;
}
