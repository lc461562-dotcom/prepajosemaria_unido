<?php
declare(strict_types=1);

/**
 * Cliente HTTP mínimo sobre cURL.
 *
 * Devuelve siempre la misma forma:
 *   ['status' => int, 'data' => mixed, 'error' => ?string, 'headers' => array]
 *
 * No lanza excepciones: quien llama decide qué mostrar. Los detalles técnicos
 * se registran con error_log() y al usuario se le da un mensaje genérico.
 */
function http_json(
    string $metodo,
    string $url,
    array $cabeceras = [],
    ?array $cuerpo = null,
    int $tiempo_espera = 15
): array {
    if (!function_exists('curl_init')) {
        return [
            'status'  => 0,
            'data'    => null,
            'error'   => 'La extensión cURL de PHP no está activa.',
            'headers' => [],
        ];
    }

    $respuesta_cabeceras = [];
    $conexion_curl = curl_init($url);

    if ($conexion_curl === false) {
        return ['status' => 0, 'data' => null, 'error' => 'No se pudo iniciar cURL.', 'headers' => []];
    }

    curl_setopt_array($conexion_curl, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CUSTOMREQUEST  => $metodo,
        CURLOPT_CONNECTTIMEOUT => 5,
        CURLOPT_TIMEOUT        => $tiempo_espera,
        CURLOPT_FOLLOWLOCATION => false,
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_SSL_VERIFYHOST => 2,
        CURLOPT_HTTPHEADER     => $cabeceras,
        CURLOPT_HEADERFUNCTION => static function ($manejador, string $linea) use (&$respuesta_cabeceras): int {
            $largo = strlen($linea);

            // Una nueva línea de estado (por si hay redirecciones) reinicia el mapa.
            if (preg_match('#^HTTP/\S+\s+\d{3}#', $linea)) {
                $respuesta_cabeceras = [];
                return $largo;
            }

            $posicion = strpos($linea, ':');
            if ($posicion !== false) {
                $clave = strtolower(trim(substr($linea, 0, $posicion)));
                $valor = trim(substr($linea, $posicion + 1));
                if ($clave !== '') {
                    $respuesta_cabeceras[$clave] = isset($respuesta_cabeceras[$clave])
                        ? $respuesta_cabeceras[$clave] . ', ' . $valor
                        : $valor;
                }
            }

            return $largo;
        },
    ]);

    // Certificados de confianza propios (XAMPP en Windows suele no traerlos configurados).
    // La verificación SSL NUNCA se desactiva: solo se indica dónde están los certificados.
    $certificados = function_exists('config') ? (string) config('ca_bundle', '') : '';
    if ($certificados !== '' && is_file($certificados)) {
        curl_setopt($conexion_curl, CURLOPT_CAINFO, $certificados);
    }

    if ($cuerpo !== null) {
        $cuerpo_json = json_encode($cuerpo, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        if ($cuerpo_json === false) {
            return ['status' => 0, 'data' => null, 'error' => 'No se pudo codificar el cuerpo JSON.', 'headers' => []];
        }
        curl_setopt($conexion_curl, CURLOPT_POSTFIELDS, $cuerpo_json);
    }

    $texto  = curl_exec($conexion_curl);
    $codigo_estado = (int) curl_getinfo($conexion_curl, CURLINFO_RESPONSE_CODE);
    $numero_error  = curl_errno($conexion_curl);
    $error  = $numero_error ? curl_error($conexion_curl) : null;


    if ($texto === false) {
        return ['status' => 0, 'data' => null, 'error' => $error ?: 'Fallo de red.', 'headers' => []];
    }

    $datos = null;
    if ($texto !== '') {
        $datos = json_decode($texto, true);
        if (json_last_error() !== JSON_ERROR_NONE) {
            $datos = $texto; // texto plano: el llamador decide
        }
    }

    return [
        'status'  => $codigo_estado,
        'data'    => $datos,
        'error'   => $codigo_estado >= 400 ? ($error ?: 'HTTP ' . $codigo_estado) : $error,
        'headers' => $respuesta_cabeceras,
    ];
}

/** Extrae el mensaje más útil de una respuesta de Supabase. */
function http_mensaje(array $respuesta): string
{
    $datos = $respuesta['data'] ?? null;

    if (is_array($datos)) {
        foreach (['msg', 'message', 'error_description', 'error', 'hint', 'details'] as $clave) {
            if (!empty($datos[$clave]) && is_string($datos[$clave])) {
                return $datos[$clave];
            }
        }
    }

    if (is_string($datos) && $datos !== '') {
        return $datos;
    }

    return (string) ($respuesta['error'] ?? 'Error desconocido');
}
