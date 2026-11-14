<?php
declare(strict_types=1);

/**
 * Lector de archivos .xlsx y .csv para la importación de alumnos.
 * No necesita librerías: un .xlsx es un ZIP con XML dentro.
 */

/** Nombre de columna normalizado: «Fecha de nacimiento» → fecha_de_nacimiento. */
function columna_normalizada(string $texto): string
{
    $texto = trim(mb_strtolower($texto));
    $texto = strtr($texto, ['á' => 'a', 'é' => 'e', 'í' => 'i', 'ó' => 'o', 'ú' => 'u', 'ü' => 'u', 'ñ' => 'n']);
    return trim(preg_replace('/[^a-z0-9]+/', '_', $texto) ?? '', '_');
}

/** Equivalencias de encabezados que la gente escribe de distintas formas. */
function columna_canonica(string $texto): string
{
    $nombre_normalizado = columna_normalizada($texto);
    $alias = [
        'fecha_de_nacimiento' => 'fecha_nacimiento', 'nacimiento' => 'fecha_nacimiento',
        'apellido' => 'apellidos', 'paterno' => 'apellido_paterno', 'primer_apellido' => 'apellido_paterno', 'materno' => 'apellido_materno', 'segundo_apellido' => 'apellido_materno', 'tutor_paterno' => 'tutor_apellido_paterno', 'tutor_materno' => 'tutor_apellido_materno', 'nombres' => 'nombre', 'correo_electronico' => 'correo', 'email' => 'correo',
        'semestre_grupo' => 'grupo', 'telefono_tutor' => 'tutor_telefono', 'nombre_tutor' => 'tutor_nombre',
        'apellidos_tutor' => 'tutor_apellidos', 'parentesco_tutor' => 'parentesco', 'matricula_alumno' => 'matricula', 'celular' => 'telefono', 'telefono_alumno' => 'telefono', 'codigo_postal' => 'cp', 'c_p' => 'cp', 'numero_exterior' => 'numero', 'domicilio' => 'calle',
    ];
    return $alias[$nombre_normalizado] ?? $nombre_normalizado;
}

/**
 * Lee la primera hoja y devuelve filas asociativas.
 *
 * @return array{filas:array<int,array<string,string>>,error:?string}
 */
function leer_tabla(string $ruta, string $nombre_original): array
{
    $extension = strtolower(pathinfo($nombre_original, PATHINFO_EXTENSION));

    try {
        $matriz = $extension === 'xlsx' ? leer_xlsx($ruta) : ($extension === 'csv' ? leer_csv($ruta) : null);
    } catch (Throwable $excepcion) {
        error_log('portal: importador: ' . $excepcion->getMessage());
        return ['filas' => [], 'error' => 'No se pudo leer el archivo. Verifica que no esté dañado.'];
    }

    if ($matriz === null) {
        return ['filas' => [], 'error' => 'Formato no permitido. Sube un archivo .xlsx o .csv.'];
    }
    if (count($matriz) < 2) {
        return ['filas' => [], 'error' => 'El archivo no tiene datos (necesita encabezados y al menos una fila).'];
    }

    $encabezados = array_map(static fn($encabezado) => columna_canonica((string) $encabezado), array_shift($matriz));
    $filas = [];

    foreach ($matriz as $fila) {
        if (count(array_filter($fila, static fn($valor_celda) => trim((string) $valor_celda) !== '')) === 0) {
            continue; // fila vacía
        }
        $registro = [];
        foreach ($encabezados as $posicion => $columna) {
            if ($columna !== '') {
                $registro[$columna] = trim((string) ($fila[$posicion] ?? ''));
            }
        }
        $filas[] = $registro;
    }

    return ['filas' => $filas, 'error' => null];
}

function leer_csv(string $ruta): array
{
    $texto = (string) file_get_contents($ruta);
    $texto = preg_replace('/^\xEF\xBB\xBF/', '', $texto) ?? $texto;
    if (!mb_check_encoding($texto, 'UTF-8')) {
        $texto = mb_convert_encoding($texto, 'UTF-8', 'Windows-1252');
    }

    $primera = strtok($texto, "\n") ?: '';
    $separador = substr_count($primera, ';') > substr_count($primera, ',') ? ';' : ',';

    $flujo = fopen('php://temp', 'r+');
    fwrite($flujo, $texto);
    rewind($flujo);

    $matriz = [];
    while (($fila = fgetcsv($flujo, 0, $separador, '"', '')) !== false) {
        $matriz[] = $fila;
    }
    fclose($flujo);

    return $matriz;
}

function leer_xlsx(string $ruta): array
{
    $archivo_zip = new ZipArchive();
    if ($archivo_zip->open($ruta) !== true) {
        throw new RuntimeException('No es un .xlsx válido');
    }

    $compartidas = [];
    $contenido_xml = $archivo_zip->getFromName('xl/sharedStrings.xml');
    if ($contenido_xml !== false) {
        $documento_xml = simplexml_load_string($contenido_xml, 'SimpleXMLElement', LIBXML_NONET);
        foreach ($documento_xml->si ?? [] as $cadena) {
            $texto_cadena = '';
            if (isset($cadena->t)) {
                $texto_cadena = (string) $cadena->t;
            } else {
                foreach ($cadena->r ?? [] as $fragmento) {
                    $texto_cadena .= (string) $fragmento->t;
                }
            }
            $compartidas[] = $texto_cadena;
        }
    }

    // Primera hoja según el libro (por si no se llama sheet1).
    $hoja = 'xl/worksheets/sheet1.xml';
    if ($archivo_zip->locateName($hoja) === false) {
        for ($indice = 0; $indice < $archivo_zip->numFiles; $indice++) {
            $nombre_hoja = (string) $archivo_zip->getNameIndex($indice);
            if (preg_match('#^xl/worksheets/[^/]+\.xml$#', $nombre_hoja)) {
                $hoja = $nombre_hoja;
                break;
            }
        }
    }

    $contenido_xml = $archivo_zip->getFromName($hoja);
    $archivo_zip->close();
    if ($contenido_xml === false) {
        throw new RuntimeException('Hoja no encontrada');
    }

    $documento_xml = simplexml_load_string($contenido_xml, 'SimpleXMLElement', LIBXML_NONET);
    $matriz = [];

    foreach ($documento_xml->sheetData->row ?? [] as $renglon) {
        $fila = [];
        foreach ($renglon->c as $celda) {
            $referencia = (string) $celda['r'];
            $letras = preg_replace('/\d+/', '', $referencia) ?? '';
            $numero_columna = 0;
            foreach (str_split($letras) as $letra) {
                $numero_columna = $numero_columna * 26 + (ord($letra) - 64);
            }
            $numero_columna--;

            $tipo = (string) $celda['t'];
            if ($tipo === 's') {
                $valor = $compartidas[(int) $celda->v] ?? '';
            } elseif ($tipo === 'inlineStr') {
                $valor = (string) $celda->is->t;
            } else {
                $valor = (string) $celda->v;
            }
            $fila[$numero_columna] = $valor;
        }
        if ($fila !== []) {
            $max = max(array_keys($fila));
            $completa = [];
            for ($indice = 0; $indice <= $max; $indice++) {
                $completa[$indice] = $fila[$indice] ?? '';
            }
            $matriz[] = $completa;
        }
    }

    return $matriz;
}

/** Si Excel guardó la fecha como número de serie (p. ej. 38200), la pasa a AAAA-MM-DD. */
function fecha_de_excel(string $valor): string
{
    if (preg_match('/^\d{5}(\.0+)?$/', $valor) && (int) $valor > 10000 && (int) $valor < 60000) {
        return gmdate('Y-m-d', ((int) $valor - 25569) * 86400);
    }
    // Acepta también DD/MM/AAAA.
    if (preg_match('#^(\d{1,2})/(\d{1,2})/(\d{4})$#', $valor, $partes_fecha)) {
        return sprintf('%04d-%02d-%02d', (int) $partes_fecha[3], (int) $partes_fecha[2], (int) $partes_fecha[1]);
    }
    return $valor;
}
