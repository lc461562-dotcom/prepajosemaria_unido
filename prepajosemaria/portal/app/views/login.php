<?php
/**
 * Pantalla de acceso.
 *
 * Variables: $error (string), $identificador (string)
 */
?>
<form class="acceso-tarjeta" id="formulario-acceso" method="post" action="index.php" aria-labelledby="titulo-acceso" novalidate>
  <img class="acceso-escudo" src="../img/logos/escudo.png" alt="" width="84" height="84">
  <h1 id="titulo-acceso">Inicia sesión</h1>
  <p class="acceso-subtitulo">Alumnos, tutores, docentes y administración</p>

  <?php if ($error !== ''): ?>
    <p class="aviso aviso-error" role="alert"><?= escapar($error) ?></p>
  <?php endif; ?>

  <label for="identificador">Usuario o matrícula</label>
  <input type="text" id="identificador" name="identificador" autocomplete="username"
         spellcheck="false" autocapitalize="none" maxlength="120" required
         placeholder="Ej. 26-0101 o tu correo" value="<?= escapar($identificador) ?>" autofocus>

  <label for="clave">Contraseña</label>
  <div class="acceso-clave">
    <input type="password" id="clave" name="clave" autocomplete="current-password" maxlength="200" required>
    <button class="acceso-mostrar" id="mostrar-clave" type="button" aria-controls="clave" aria-pressed="false">Mostrar</button>
  </div>

  <?= csrf_campo() ?>

  <button type="submit" class="boton">Entrar al portal</button>

  <p class="acceso-ayuda">
    ¿Olvidaste tu contraseña o no tienes cuenta?
    <a href="../contacto.html">Solicítala en Control escolar</a>.
  </p>
</form>
