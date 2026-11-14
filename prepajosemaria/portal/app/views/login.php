<?php
/**
 * Pantalla de acceso (diseño de Campus Morelos).
 *
 * Variables: $error (string), $identificador (string)
 */
?>
<div class="portal-acceso-layout">
  <form class="portal-tarjeta control-escolar-form portal-demo-form" id="formulario-acceso" method="post" action="index.php" aria-labelledby="titulo-acceso" novalidate>
    <span class="portal-etiqueta"><span aria-hidden="true"></span> Servicios escolares</span>
    <img class="control-escolar-icono" src="../img/iconos/usuario.svg" alt="">
    <h2 id="titulo-acceso">Inicia sesión</h2>

    <?php if ($error !== ''): ?>
      <p class="portal-error" role="alert"><?= escapar($error) ?></p>
    <?php endif; ?>

    <label for="identificador">Usuario o matrícula</label>
    <input type="text" id="identificador" name="identificador" autocomplete="username"
           spellcheck="false" autocapitalize="none" maxlength="120" required
           placeholder="Ej. 26-0101 o tu correo" value="<?= escapar($identificador) ?>" autofocus>

    <label for="clave">Contraseña</label>
    <div class="portal-clave-wrap">
      <input type="password" id="clave" name="clave" autocomplete="current-password" maxlength="200" required>
      <button class="portal-mostrar-clave" id="mostrar-clave" type="button" aria-controls="clave" aria-pressed="false">Mostrar</button>
    </div>

    <?= csrf_campo() ?>

    <button type="submit" class="boton">Entrar al portal <span aria-hidden="true">→</span></button>

    <p class="portal-demo-aviso">
      ¿Olvidaste tu contraseña o no tienes cuenta?
      <a href="../contacto.html">Solicítala en Control escolar</a>.
    </p>
  </form>
</div>
