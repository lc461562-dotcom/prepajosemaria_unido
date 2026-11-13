<?php
declare(strict_types=1);

/**
 * Lector de archivos .xlsx y .csv para la importación de alumnos.
 * No necesita librerías: un .xlsx es un ZIP con XML dentro.
 */

/** Nombre de columna normalizado: «Fecha de nacimiento» → fecha_de_nacimiento. */
function columna_normalizada(string $t): string
{
    $t = trim(mb_strtolower($t));
    $t = strtr($t, ['á' => 'a', 'é' => 'e', 'í' => 'i', 'ó' => 'o', 'ú' => 'u', 'ü' => 'u', 'ñ' => 'n']);
    return trim(preg_replace('/[^a-z0-9]+/', '_', $t) ?? '', '_');
}

/** Equivalencias de encabezados que la gente escribe de distintas formas. */
function columna_canonica(string $t): string
{
    $n = columna_normalizada($t);
    $alias = [
        'fecha_de_nacimiento' => 'fecha_nacimiento', 'nacimiento' => 'fecha_nacimiento',
        'apellido' => 'apellidos', 'paterno' => 'apellido_paterno', 'primer_apellido' => 'apellido_paterno', 'materno' => 'apellido_materno', 'segundo_apellido' => 'apellido_materno', 'tutor_paterno' => 'tutor_apellido_paterno', 'tutor_materno' => 'tutor_apellido_materno', 'nombres' => 'nombre', 'correo_electronico' => 'correo', 'email' => 'correo',
        'semestre_grupo' => 'grupo', 'telefono_tutor' => 'tutor_telefono', 'nombre_tutor' => 'tutor_nombre',
        'apellidos_tutor' => 'tutor_apellidos', 'parentesco_tutor' => 'parentesco', 'matricula_alumno' => 'matricula', 'celular' => 'telefono', 'telefono_alumno' => 'telefono', 'codigo_postal' => 'cp', 'c_p' => 'cp', 'numero_exterior' => 'numero', 'domicilio' => 'calle',
    ];
    return $alias[$n] ?? $n;
}

/**
 * Lee la primera hoja y devuelve filas asociativas.
 *
 * @return array{filas:array<int,array<string,string>>,error:?string}
 */
function leer_tabla(string $ruta, string $nombre_original): array
{
    $ext = strtolower(pathinfo($nombre_original, PATHINFO_EXTENSION));

    try {
        $matriz = $ext === 'xlsx' ? leer_xlsx($ruta) : ($ext === 'csv' ? leer_csv($ruta) : null);
    } catch (Throwable $t) {
        error_log('portal: importador: ' . $t->getMessage());
        return ['filas' => [], 'error' => 'No se pudo leer el archivo. Verifica que no esté dañado.'];
    }

    if ($matriz === null) {
        return ['filas' => [], 'error' => 'Formato no permitido. Sube un archivo .xlsx o .csv.'];
    }
    if (count($matriz) < 2) {
        return ['filas' => [], 'error' => 'El archivo no tiene datos (necesita encabezados y al menos una fila).'];
    }

    $encabezados = array_map(static fn($c) => columna_canonica((string) $c), array_shift($matriz));
    $filas = [];

    foreach ($matriz as $fila) {
        if (count(array_filter($fila, static fn($v) => trim((string) $v) !== '')) === 0) {
            continue; // fila vacía
        }
        $reg = [];
        foreach ($encabezados as $i => $col) {
            if ($col !== '') {
                $reg[$col] = trim((string) ($fila[$i] ?? ''));
            }
        }
        $filas[] = $reg;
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
    $sep = substr_count($primera, ';') > substr_count($primera, ',') ? ';' : ',';

    $flujo = fopen('php://temp', 'r+');
    fwrite($flujo, $texto);
    rewind($flujo);

    $matriz = [];
    while (($fila = fgetcsv($flujo, 0, $sep, '"', '')) !== false) {
        $matriz[] = $fila;
    }
    fclose($flujo);

    return $matriz;
}

function leer_xlsx(string $ruta): array
{
    $zip = new ZipArchive();
    if ($zip->open($ruta) !== true) {
        throw new RuntimeException('No es un .xlsx válido');
    }

    $compartidas = [];
    $xml = $zip->getFromName('xl/sharedStrings.xml');
    if ($xml !== false) {
        $doc = simplexml_load_string($xml, 'SimpleXMLElement', LIBXML_NONET);
        foreach ($doc->si ?? [] as $si) {
            $t = '';
            if (isset($si->t)) {
                $t = (string) $si->t;
            } else {
                foreach ($si->r ?? [] as $r) {
                    $t .= (string) $r->t;
                }
            }
            $compartidas[] = $t;
        }
    }

    // Primera hoja según el libro (por si no se llama sheet1).
    $hoja = 'xl/worksheets/sheet1.xml';
    if ($zip->locateName($hoja) === false) {
        for ($i = 0; $i < $zip->numFiles; $i++) {
            $n = (string) $zip->getNameIndex($i);
            if (preg_match('#^xl/worksheets/[^/]+\.xml$#', $n)) {
                $hoja = $n;
                break;
            }
        }
    }

    $xml = $zip->getFromName($hoja);
    $zip->close();
    if ($xml === false) {
        throw new RuntimeException('Hoja no encontrada');
    }

    $doc = simplexml_load_string($xml, 'SimpleXMLElement', LIBXML_NONET);
    $matriz = [];

    foreach ($doc->sheetData->row ?? [] as $row) {
        $fila = [];
        foreach ($row->c as $c) {
            $ref = (string) $c['r'];
            $letras = preg_replace('/\d+/', '', $ref) ?? '';
            $col = 0;
            foreach (str_split($letras) as $ch) {
                $col = $col * 26 + (ord($ch) - 64);
            }
            $col--;

            $tipo = (string) $c['t'];
            if ($tipo === 's') {
                $valor = $compartidas[(int) $c->v] ?? '';
            } elseif ($tipo === 'inlineStr') {
                $valor = (string) $c->is->t;
            } else {
                $valor = (string) $c->v;
            }
            $fila[$col] = $valor;
        }
        if ($fila !== []) {
            $max = max(array_keys($fila));
            $completa = [];
            for ($i = 0; $i <= $max; $i++) {
                $completa[$i] = $fila[$i] ?? '';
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
    if (preg_match('#^(\d{1,2})/(\d{1,2})/(\d{4})$#', $valor, $m)) {
        return sprintf('%04d-%02d-%02d', (int) $m[3], (int) $m[2], (int) $m[1]);
    }
    return $valor;
}
