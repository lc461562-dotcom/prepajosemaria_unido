/* Portal: 1) mostrar u ocultar la contraseña  2) menú desplegable en celular. */
(function () {
  "use strict";
  document.documentElement.classList.add("js");

  document.addEventListener("DOMContentLoaded", function () {
    /* 1) Contraseña visible / oculta en la pantalla de acceso */
    var boton = document.getElementById("mostrar-clave");
    var campo = document.getElementById("clave");
    if (boton && campo) {
      boton.addEventListener("click", function () {
        var visible = campo.type === "text";
        campo.type = visible ? "password" : "text";
        boton.textContent = visible ? "Mostrar" : "Ocultar";
        boton.setAttribute("aria-pressed", visible ? "false" : "true");
      });
    }

    /* 2) Menú del portal: en pantallas angostas se abre y se cierra con un botón */
    var botonMenu = document.getElementById("portal-menu-boton");
    var lista = document.getElementById("portal-menu-lista");
    if (botonMenu && lista) {
      botonMenu.addEventListener("click", function () {
        var abierto = lista.classList.toggle("abierto");
        botonMenu.setAttribute("aria-expanded", abierto ? "true" : "false");
      });
    }
  });
})();
