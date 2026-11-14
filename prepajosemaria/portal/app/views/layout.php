<?php
/**
 * Plantilla base del portal (estilo del panel de Campus Morelos).
 *
 * Variables esperadas:
 *   $titulo      string
 *   $contenido   string  HTML ya escapado por las vistas
 *   $usuario     array|null
 *   $menu        array   clave => [etiqueta, url, icono]
 *   $seccion     string  clave del menú activa
 *   $avisos      array   mensajes de una sola vista
 *
 * Para rediseñar: esta plantilla + ../css/portal-app.css + app/nav.php (menú).
 */
$usuario = $usuario ?? null;
$body_class = $body_class ?? ($usuario !== null ? 'portal portal-demo-dashboard' : 'portal portal-control-escolar portal-acceso');
$menu = $menu ?? [];
$avisos = $avisos ?? [];
$nombre_usuario = $usuario !== null
    ? (trim(($usuario['nombre'] ?? '') . ' ' . ($usuario['apellidos'] ?? '')) ?: (string) $usuario['email'])
    : '';
?>
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta name="theme-color" content="#0E2B4A">
  <meta name="robots" content="noindex, nofollow">
  <title><?= escapar($titulo) ?> | Campus Morelos</title>
  <link rel="stylesheet" href="../css/estilos.css">
  <link rel="stylesheet" href="../css/portal-app.css">
</head>
<body class="<?= escapar($body_class) ?>">
<?php if ($usuario !== null): ?>
  <main class="demo-contenedor">
    <header class="demo-cabecera">
      <div>
        <h1><?= escapar($titulo) ?></h1>
        <p><?= escapar($nombre_usuario) ?> · Preparatoria José María Morelos y Pavón</p>
      </div>
      <div class="demo-cabecera-acciones">
        <span class="demo-etiqueta"><?= escapar(strtoupper(nombre_rol((string) $usuario['rol']))) ?></span>
        <form method="post" action="salir.php" class="form-salir">
          <?= csrf_campo() ?>
          <button type="submit" class="demo-salir">Cerrar sesión</button>
        </form>
      </div>
    </header>

    <div class="demo-escritorio">
      <nav class="demo-menu" aria-label="Secciones del portal">
        <span class="demo-menu-titulo">MI PORTAL</span>
        <?php foreach ($menu as $clave_menu => $item): ?>
          <a class="demo-menu-boton<?= ($seccion ?? '') === $clave_menu ? ' activo' : '' ?>"
             href="<?= escapar($item[1]) ?>"<?= ($seccion ?? '') === $clave_menu ? ' aria-current="page"' : '' ?>>
            <span aria-hidden="true"><?= escapar($item[2] ?? '•') ?></span><?= escapar($item[0]) ?>
          </a>
        <?php endforeach; ?>
      </nav>

      <section class="demo-contenido">
        <?php foreach ($avisos as $aviso): ?>
          <p class="aviso aviso-<?= escapar($aviso['tipo']) ?>" role="status"><?= escapar($aviso['mensaje']) ?></p>
        <?php endforeach; ?>
        <?= $contenido ?>
      </section>
    </div>
    <p class="demo-pie">
      <a href="../archivos/politicaPrivacidad.pdf" target="_blank" rel="noopener">Aviso de privacidad</a> ·
      <a href="../archivos/avisoLegal.pdf" target="_blank" rel="noopener">Aviso legal</a> ·
      <a href="../contacto.html">Soporte</a>
    </p>
  </main>
<?php else: ?>
  <header class="encabezado campus-header">
    <div class="contenedor barra">
      <a href="../index.html" class="marca campus-marca" aria-label="Campus Morelos, inicio">
        <img src="../img/logos/logo-morelos.jpeg" alt="Logotipo de la Preparatoria José María Morelos y Pavón">
        <span><strong>Campus Morelos</strong><small>Preparatoria José María Morelos y Pavón</small></span>
      </a>
      <a href="../index.html" class="volver">← Volver al sitio</a>
    </div>
  </header>

  <main class="portal-main portal-acceso-main">
    <?= $contenido ?>
  </main>

  <footer class="portal-pie">
    <a href="../archivos/politicaPrivacidad.pdf" target="_blank" rel="noopener">Aviso de privacidad</a> ·
    <a href="../archivos/avisoLegal.pdf" target="_blank" rel="noopener">Aviso legal</a> ·
    <a href="../contacto.html">Soporte</a>
    <span class="portal-copyright">© 2026 Preparatoria José María Morelos y Pavón</span>
  </footer>
  <script src="portal.js"></script>
<?php endif; ?>
</body>
</html>
