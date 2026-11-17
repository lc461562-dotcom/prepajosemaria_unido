<?php
/**
 * Plantilla base del portal.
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
 * El portal no admite estilos ni scripts en línea (ver la cabecera CSP en bootstrap.php).
 */
$usuario = $usuario ?? null;
$body_class = $body_class ?? ($usuario !== null ? 'portal portal-panel' : 'portal portal-acceso');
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
  <meta name="theme-color" content="#0B2545">
  <meta name="robots" content="noindex, nofollow">
  <title><?= escapar($titulo) ?> | Control escolar · Preparatoria José María Morelos y Pavón</title>
  <link rel="icon" href="../img/logos/escudo.png">
  <link rel="stylesheet" href="../css/estilos.css?v=6">
  <link rel="stylesheet" href="../css/portal-app.css?v=9">
  <script src="portal.js?v=6" defer></script>
</head>
<body class="<?= escapar($body_class) ?>">
  <header class="encabezado">
    <div class="contenedor barra">
      <a href="<?= $usuario !== null ? 'panel.php' : '../index.html' ?>" class="marca" aria-label="Preparatoria José María Morelos y Pavón">
        <img src="../img/logos/escudo.png" alt="" width="52" height="52">
        <span><strong>Control escolar</strong><small>Preparatoria José María Morelos y Pavón</small></span>
      </a>
<?php if ($usuario !== null): ?>
      <div class="portal-usuario">
        <span class="portal-usuario-nombre"><?= escapar($nombre_usuario) ?></span>
        <span class="portal-rol"><?= escapar(nombre_rol((string) $usuario['rol'])) ?></span>
        <form method="post" action="salir.php" class="form-salir">
          <?= csrf_campo() ?>
          <button type="submit" class="portal-salir">Cerrar sesión</button>
        </form>
      </div>
<?php else: ?>
      <a href="../index.html" class="portal-volver">← Volver al sitio</a>
<?php endif; ?>
    </div>
  </header>

<?php if ($usuario !== null): ?>
  <main class="portal-cuerpo">
    <nav class="portal-menu" aria-label="Secciones del portal">
      <button class="portal-menu-boton" id="portal-menu-boton" type="button" aria-expanded="false" aria-controls="portal-menu-lista">
        <span>Menú del portal</span><span class="portal-menu-flecha" aria-hidden="true"></span>
      </button>
      <div class="portal-menu-lista" id="portal-menu-lista">
        <?php $grupo_abierto = null; ?>
        <?php foreach ($menu as $clave_menu => $item): ?>
          <?php $grupo_item = $item[3] ?? null; ?>
          <?php if ($grupo_item !== $grupo_abierto): ?>
            <?php if ($grupo_abierto !== null): ?></div><?php endif; ?>
            <?php if ($grupo_item !== null): ?><div class="portal-menu-grupo" role="group" aria-label="<?= escapar($grupo_item) ?>"><span class="portal-menu-grupo-titulo"><?= escapar($grupo_item) ?></span><?php endif; ?>
            <?php $grupo_abierto = $grupo_item; ?>
          <?php endif; ?>
          <a class="portal-menu-enlace<?= ($seccion ?? '') === $clave_menu ? ' activo' : '' ?>"
             href="<?= escapar($item[1]) ?>"<?= ($seccion ?? '') === $clave_menu ? ' aria-current="page"' : '' ?>>
             <span aria-hidden="true"><?= str_starts_with((string) ($item[2] ?? ''), '<') ? $item[2] : escapar($item[2] ?? '•') ?></span><?= escapar($item[0]) ?>
          </a>
        <?php endforeach; ?>
        <?php if ($grupo_abierto !== null): ?></div><?php endif; ?>
      </div>
    </nav>

    <section class="portal-contenido">
      <h1 class="portal-titulo"><?= escapar($titulo) ?></h1>
      <?php foreach ($avisos as $aviso): ?>
        <p class="aviso aviso-<?= escapar($aviso['tipo']) ?>" role="status"><?= escapar($aviso['mensaje']) ?></p>
      <?php endforeach; ?>
      <?= $contenido ?>
    </section>
  </main>
<?php else: ?>
  <main class="portal-acceso-main">
    <?= $contenido ?>
  </main>
<?php endif; ?>

  <footer class="portal-pie">
    <span>© 2026 Preparatoria José María Morelos y Pavón</span>
    <nav aria-label="Avisos legales">
      <a href="../archivos/politicaPrivacidad.pdf" target="_blank" rel="noopener">Aviso de privacidad</a>
      <a href="../archivos/avisoLegal.pdf" target="_blank" rel="noopener">Aviso legal</a>
      <a href="../contacto.html">Soporte</a>
    </nav>
  </footer>
</body>
</html>
