/* Portal: mostrar u ocultar la contraseña en la pantalla de acceso. */
(function () {
  "use strict";
  var boton = document.getElementById("mostrar-clave");
  var campo = document.getElementById("clave");
  if (!boton || !campo) return;
  boton.addEventListener("click", function () {
    var visible = campo.type === "text";
    campo.type = visible ? "password" : "text";
    boton.textContent = visible ? "Mostrar" : "Ocultar";
    boton.setAttribute("aria-pressed", visible ? "false" : "true");
  });
})();
