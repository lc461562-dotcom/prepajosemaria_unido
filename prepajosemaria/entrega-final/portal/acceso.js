/* ==========================================================================
   Archivo: portal/acceso.js
   Inicio de sesión del Control escolar contra Supabase Auth.

   Requiere: js/vendor/supabase-js.min.js, js/supabase-cliente.js
   ========================================================================== */

(function () {
  "use strict";

  var formulario = document.getElementById("formulario-acceso");
  var correo     = document.getElementById("correo");
  var clave      = document.getElementById("clave");
  var boton      = document.getElementById("boton-entrar");
  var cajaError  = document.getElementById("error-acceso");

  function mostrarError(texto) {
    cajaError.textContent = texto;
    cajaError.hidden = false;
  }

  /* Supabase responde en inglés; aquí se traduce lo que la persona puede ver. */
  function mensajeDeError(error) {
    var detalle = (error && error.message) ? error.message : "";

    if (/invalid login credentials/i.test(detalle)) {
      return "Correo o contraseña incorrectos.";
    }
    if (/email not confirmed/i.test(detalle)) {
      return "La cuenta aún no confirma el correo. Pide apoyo en Control escolar.";
    }
    if (/too many requests|rate limit/i.test(detalle)) {
      return "Demasiados intentos seguidos. Espera un minuto y vuelve a probar.";
    }
    if (/failed to fetch|network|load failed/i.test(detalle)) {
      return "No hay conexión con el servidor. Revisa tu internet.";
    }
    return "No se pudo iniciar sesión. Inténtalo de nuevo.";
  }

  function ocupado(activo) {
    boton.disabled = activo;
    boton.textContent = activo ? "Entrando…" : "Iniciar sesión";
  }

  /* Si la sesión sigue abierta, no tiene caso pedir la contraseña otra vez. */
  clienteSupabase.auth.getSession().then(function (resultado) {
    if (resultado.data.session) {
      location.replace("panel.html");
    }
  });

  formulario.addEventListener("submit", async function (evento) {
    evento.preventDefault();
    cajaError.hidden = true;

    if (!formulario.checkValidity()) {
      formulario.reportValidity();
      return;
    }

    ocupado(true);

    var resultado = await clienteSupabase.auth.signInWithPassword({
      email: correo.value.trim(),
      password: clave.value,
    });

    if (resultado.error) {
      mostrarError(mensajeDeError(resultado.error));
      ocupado(false);
      clave.select();
      return;
    }

    location.replace("panel.html");
  });
})();
