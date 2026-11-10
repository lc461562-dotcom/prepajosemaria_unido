/* ==========================================================================
   js/sitio.js  ·  lo cargan todas las páginas
   Contiene: 1) menú de celular  2) portada con carrusel  3) carruseles
             4) pestañas  5) índice de página  6) formulario de contacto
             7) redes sociales  8) transición entre páginas
   Si algo falla aquí, el sitio sigue siendo legible (todo funciona sin JavaScript).
   ========================================================================== */
(function () {
  "use strict";

  var reducir = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* ---- 1) MENÚ DE CELULAR ---- */
  var botonMenu = document.querySelector(".menu-boton");
  var menu = document.querySelector(".menu");
  if (botonMenu && menu) {
    botonMenu.addEventListener("click", function () {
      var abierto = menu.classList.toggle("abierto");
      botonMenu.setAttribute("aria-expanded", abierto);
    });
  }

  /* ---- 1b) ALTO REAL DEL ENCABEZADO ----
     El índice de la página se pega justo debajo del encabezado. Si el alto
     cambia (menú abierto, zoom, pantalla angosta), el índice quedaría tapado;
     por eso se mide el encabezado y se guarda en --alto-encabezado. */
  var encabezado = document.querySelector(".encabezado");
  if (encabezado) {
    var medirEncabezado = function () {
      document.documentElement.style.setProperty("--alto-encabezado", encabezado.offsetHeight + "px");
    };
    medirEncabezado();
    window.addEventListener("resize", medirEncabezado);
    window.addEventListener("load", medirEncabezado);
    if ("ResizeObserver" in window) new ResizeObserver(medirEncabezado).observe(encabezado);
  }

  /* ---- 2) PORTADA CON CARRUSEL (inicio) ---- */
  document.querySelectorAll("[data-portada]").forEach(function (portada) {
    var slides = portada.querySelectorAll(".portada-slide");
    var contenedorPuntos = portada.querySelector(".puntos");
    var actual = 0, temporizador = null;
    var espera = parseInt(portada.getAttribute("data-auto"), 10) || 9000;

    slides.forEach(function (_, i) {
      var b = document.createElement("button");
      b.type = "button";
      b.setAttribute("aria-label", "Ir a la diapositiva " + (i + 1));
      b.addEventListener("click", function () { ir(i); reiniciar(); });
      contenedorPuntos.appendChild(b);
    });

    function ir(n) {
      actual = (n + slides.length) % slides.length;
      slides.forEach(function (s, i) { s.classList.toggle("activo", i === actual); });
      contenedorPuntos.querySelectorAll("button").forEach(function (b, i) {
        b.setAttribute("aria-current", i === actual ? "true" : "false");
      });
    }
    function reiniciar() {
      clearInterval(temporizador);
      if (!reducir) temporizador = setInterval(function () { ir(actual + 1); }, espera);
    }
    portada.querySelector(".anterior").addEventListener("click", function () { ir(actual - 1); reiniciar(); });
    portada.querySelector(".siguiente").addEventListener("click", function () { ir(actual + 1); reiniciar(); });
    portada.addEventListener("mouseenter", function () { clearInterval(temporizador); });
    portada.addEventListener("mouseleave", reiniciar);
    ir(0); reiniciar();
  });

  /* ---- 3) CARRUSELES DE DESLIZAR ----
     Avanzan solos y despacio. Se detienen mientras el mouse está encima
     o mientras alguien usa el teclado. La velocidad se cambia con
     data-auto="8000" (milisegundos) en el HTML. */
  document.querySelectorAll("[data-carrusel]").forEach(function (carrusel) {
    var pista = carrusel.querySelector(".carrusel-pista");
    var ant = carrusel.querySelector(".anterior");
    var sig = carrusel.querySelector(".siguiente");
    var temporizador = null;
    var espera = parseInt(carrusel.getAttribute("data-auto"), 10) || 8000;

    function paso() {
      var primero = pista.firstElementChild;
      return primero ? primero.getBoundingClientRect().width + 20 : 300;
    }
    function estado() {
      var max = pista.scrollWidth - pista.clientWidth - 4;
      if (ant) ant.disabled = pista.scrollLeft <= 4;
      if (sig) sig.disabled = pista.scrollLeft >= max;
    }
    function avanzar() {
      var max = pista.scrollWidth - pista.clientWidth - 4;
      if (pista.scrollLeft >= max - 10) {
        pista.scrollTo({ left: 0, behavior: "smooth" });
      } else {
        pista.scrollBy({ left: paso(), behavior: "smooth" });
      }
    }
    function detener() { clearInterval(temporizador); }
    function iniciar() {
      detener();
      if (!reducir) temporizador = setInterval(avanzar, espera);
    }
    if (ant) ant.addEventListener("click", function () { pista.scrollBy({ left: -paso(), behavior: "smooth" }); iniciar(); });
    if (sig) sig.addEventListener("click", function () { pista.scrollBy({ left: paso(), behavior: "smooth" }); iniciar(); });
    pista.addEventListener("scroll", estado, { passive: true });
    carrusel.addEventListener("mouseenter", detener);
    carrusel.addEventListener("mouseleave", iniciar);
    carrusel.addEventListener("focusin", detener);
    carrusel.addEventListener("focusout", iniciar);
    carrusel.addEventListener("touchstart", detener, { passive: true });
    carrusel.addEventListener("touchend", iniciar, { passive: true });
    window.addEventListener("resize", estado);
    window.addEventListener("load", estado);
    // Las fotos cambian el ancho del carrusel al terminar de cargar: se recalculan las flechas
    pista.querySelectorAll("img").forEach(function (im) { if (!im.complete) im.addEventListener("load", estado); });
    if ("ResizeObserver" in window) {
      var ro = new ResizeObserver(estado);
      Array.prototype.forEach.call(pista.children, function (c) { ro.observe(c); });
    }
    estado();
    iniciar();
  });

  /* ---- 4) PESTAÑAS ---- */
  document.querySelectorAll("[data-tabs]").forEach(function (grupo) {
    var botones = grupo.querySelectorAll(".tabs-lista button");
    var paneles = grupo.querySelectorAll(".tab-panel");
    function mostrar(n) {
      botones.forEach(function (b, i) { b.setAttribute("aria-selected", i === n ? "true" : "false"); });
      paneles.forEach(function (p, i) { p.hidden = i !== n; });
    }
    botones.forEach(function (b, i) {
      b.setAttribute("role", "tab");
      b.addEventListener("click", function () { mostrar(i); });
    });
    mostrar(0);
  });

  /* ---- 5) ÍNDICE DE PÁGINA: marca la sección que estás leyendo ---- */
  var indice = document.querySelector(".indice");
  if (indice && "IntersectionObserver" in window) {
    var enlaces = indice.querySelectorAll("a[href^='#']");
    var secciones = [];
    enlaces.forEach(function (a) {
      var s = document.getElementById(a.getAttribute("href").slice(1));
      if (s) secciones.push({ el: s, a: a });
    });
    var marcar = function () {
      var linea = window.innerHeight * 0.35, elegido = null;
      secciones.forEach(function (x) { if (x.el.getBoundingClientRect().top <= linea) elegido = x; });
      enlaces.forEach(function (a) { a.classList.toggle("activo", !!elegido && a === elegido.a); });
      if (elegido) {
        var a = elegido.a, c = indice.querySelector(".contenedor");
        if (c.scrollWidth > c.clientWidth) c.scrollLeft = a.offsetLeft - c.clientWidth / 2 + a.clientWidth / 2;
      }
    };
    window.addEventListener("scroll", marcar, { passive: true });
    marcar();
  }

  /* ---- 6) FORMULARIO DE CONTACTO: fecha máxima y teléfono de 10 dígitos ---- */
  var formulario = document.getElementById("form-contacto");
  if (formulario) {
    var mensaje = document.getElementById("mensaje-formulario");
    var fecha = document.getElementById("fecha");
    if (fecha) fecha.max = new Date().toLocaleDateString("en-CA");
    // Respuesta de contacto.php (viene en la dirección: ?enviado=1 o ?error=...)
    var consulta = new URLSearchParams(location.search);
    var avisos = {
      datos: "Revisa los datos del formulario: algún campo no es válido.",
      limite: "Recibimos demasiados registros desde tu conexión. Intenta más tarde o llámanos.",
      servidor: "No pudimos guardar tu registro en este momento. Intenta de nuevo o llámanos."
    };
    if (consulta.get("enviado") === "1") {
      mensaje.textContent = "¡Listo! Recibimos tus datos. Un asesor se pondrá en contacto contigo.";
      mensaje.classList.add("form-mensaje-ok");
      mensaje.hidden = false;
    } else if (consulta.get("error") && avisos[consulta.get("error")]) {
      mensaje.textContent = avisos[consulta.get("error")];
      mensaje.hidden = false;
    }
    formulario.addEventListener("submit", function (e) {
      var tel = document.getElementById("telefono").value.trim();
      if (!/^\d{10}$/.test(tel)) {
        e.preventDefault();
        mensaje.textContent = "El teléfono debe tener exactamente 10 dígitos, sin espacios ni guiones.";
        mensaje.hidden = false;
      } else {
        mensaje.hidden = true;
      }
    });
  }

  /* ---- 7) REDES SOCIALES ----
     Las URL se configuran en js/redes.js. Si una está vacía, el icono
     se muestra pero no hace nada. */
  var redes = window.REDES || {};
  document.querySelectorAll(".red-social[data-red]").forEach(function (a) {
    var url = redes[a.getAttribute("data-red")];
    if (url && /^https?:\/\//i.test(url)) {
      a.href = url;
      a.target = "_blank";
      a.rel = "noopener";
    } else {
      a.removeAttribute("target");
      a.removeAttribute("rel");
      a.addEventListener("click", function (e) { e.preventDefault(); });
    }
  });

  /* ---- 8) TRANSICIÓN ENTRE PÁGINAS ----
     Al hacer clic en un enlace interno, el contenido se desvanece (css/estilos.css, sección 4)
     y después se abre la otra página, que aparece con un suave fundido. */
  document.addEventListener("click", function (e) {
    var a = e.target.closest("a");
    if (!a || e.defaultPrevented || e.button !== 0) return;
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    if ((a.target && a.target !== "_self") || a.hasAttribute("download")) return;
    var url;
    try { url = new URL(a.href, location.href); } catch (_) { return; }
    if (url.origin !== location.origin) return;
    if (!/(\.html?|\/)$/.test(url.pathname)) return;      // solo páginas (no PDF ni imágenes)
    if (url.pathname === location.pathname) return;        // enlaces a otra parte de la MISMA página
    if (reducir) return;
    e.preventDefault();
    document.documentElement.classList.add("saliendo");
    setTimeout(function () { location.href = url.href; }, 280);
  });
  // Si el usuario regresa con el botón "atrás", se quita el desvanecido
  window.addEventListener("pageshow", function (e) {
    if (e.persisted) document.documentElement.classList.remove("saliendo");
  });
})();
