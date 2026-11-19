/* ==========================================================================
   js/sitio.js  ·  lo cargan todas las páginas
   Contiene: 1) menú de celular  2) portada con carrusel  3) carruseles
             4) pestañas  5) índice de página  6) formulario de contacto
             7) redes sociales  8) pregunta de contacto  9) calendario de aspirantes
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
      botonMenu.setAttribute("aria-label", abierto ? "Cerrar menú" : "Abrir menú");
    });
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && menu.classList.contains("abierto")) botonMenu.click();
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
    var botones = grupo.querySelectorAll(":scope > .tabs-lista button");
    var paneles = grupo.querySelectorAll(":scope > .tab-panel");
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
     Las URL se configuran en js/redes.js. Si una está vacía, su icono se oculta. */
  var redes = window.REDES || {};
  document.querySelectorAll(".red-social[data-red]").forEach(function (a) {
    var url = redes[a.getAttribute("data-red")];
    if (url && /^https?:\/\//i.test(url)) {
      a.href = url;
      a.target = "_blank";
      a.rel = "noopener";
    } else {
      a.hidden = true;
    }
  });

  /* ---- 8) PREGUNTA ABIERTA DE CONTACTO ---- */
  document.querySelectorAll("[data-faq-pregunta]").forEach(function (formPregunta) {
    formPregunta.addEventListener("submit", function (evento) {
      evento.preventDefault();
      var campoPregunta = formPregunta.querySelector("textarea");
      var pregunta = campoPregunta.value.trim();
      if (!pregunta) {
        campoPregunta.focus();
        return;
      }
      var avisoPregunta = formPregunta.querySelector(".faq-pregunta-aviso");
      avisoPregunta.textContent = "Tu pregunta será respondida en breve.";
      avisoPregunta.hidden = false;
      var mensaje = encodeURIComponent("Hola, tengo esta pregunta: " + pregunta);
      window.open("https://wa.me/522336882057?text=" + mensaje, "_blank", "noopener,noreferrer");
    });
  });

  /* ---- 9) CALENDARIO DE FECHAS PARA ASPIRANTES ---- */
  var calendario = document.querySelector("[data-calendario]");
  if (calendario) {
    var fechaCalendario = new Date(2028, 0, 1);
    var tituloCalendario = calendario.querySelector("[data-mes-titulo]");
    var diasCalendario = calendario.querySelector("[data-dias-calendario]");
    var botonMesAnterior = calendario.querySelector("[data-mes-anterior]");
    var botonMesSiguiente = calendario.querySelector("[data-mes-siguiente]");

    function dibujarCalendario() {
      var anio = fechaCalendario.getFullYear();
      var mes = fechaCalendario.getMonth();
      var nombreMes = new Intl.DateTimeFormat("es-MX", { month: "long", year: "numeric" }).format(fechaCalendario);
      tituloCalendario.textContent = nombreMes.charAt(0).toLocaleUpperCase("es-MX") + nombreMes.slice(1);
      tituloCalendario.setAttribute("aria-label", nombreMes);
      diasCalendario.setAttribute("aria-label", "Días de " + nombreMes);
      diasCalendario.replaceChildren();

      var espaciosIniciales = (new Date(anio, mes, 1).getDay() + 6) % 7;
      var totalDias = new Date(anio, mes + 1, 0).getDate();
      for (var espacio = 0; espacio < espaciosIniciales; espacio++) {
        var vacio = document.createElement("span");
        vacio.setAttribute("aria-hidden", "true");
        diasCalendario.appendChild(vacio);
      }
      for (var dia = 1; dia <= totalDias; dia++) {
        var celda = document.createElement("span");
        var fechaDia = new Date(anio, mes, dia);
        celda.setAttribute("role", "gridcell");
        celda.setAttribute("aria-label", fechaDia.toLocaleDateString("es-MX", { weekday: "long", day: "numeric", month: "long", year: "numeric" }));
        celda.textContent = dia;
        diasCalendario.appendChild(celda);
      }
    }

    botonMesAnterior.addEventListener("click", function () {
      fechaCalendario.setMonth(fechaCalendario.getMonth() - 1);
      dibujarCalendario();
    });
    botonMesSiguiente.addEventListener("click", function () {
      fechaCalendario.setMonth(fechaCalendario.getMonth() + 1);
      dibujarCalendario();
    });
    dibujarCalendario();
  }

  /* ---- 10) BOTÓN FLOTANTE DE REDES SOCIALES ---- */
  var redesFlotantes = window.REDES_FLOTANTES || {};
  var elementosRedes = [
    ["whatsapp", "WhatsApp", "img/redes/minimal/whatsapp.svg"],
    ["facebook", "Facebook", "img/redes/minimal/facebook.svg"],
    ["telefono", "Teléfono", "img/redes/minimal/telefono.svg"],
    ["gmail", "Gmail", "img/redes/minimal/gmail.svg"]
  ];
  var flotante = document.createElement("div");
  flotante.className = "flotante-redes";
  var listaFlotante = document.createElement("ul");
  listaFlotante.className = "flotante-lista";
  listaFlotante.id = "redes-flotantes";
  elementosRedes.forEach(function (item) {
    var url = redesFlotantes[item[0]];
    if (!url) return;
    var li = document.createElement("li");
    var enlace = document.createElement("a");
    enlace.href = url;
    enlace.className = "red-social-flotante";
    enlace.setAttribute("aria-label", item[1]);
    if (url === "#") {
      enlace.addEventListener("click", function (evento) { evento.preventDefault(); });
    } else if (/^https?:\/\//i.test(url)) {
      enlace.target = "_blank";
      enlace.rel = "noopener";
    }
    var icono = document.createElement("img");
    icono.className = "icono-blanco";
    icono.src = item[2];
    icono.alt = "";
    enlace.appendChild(icono);
    li.appendChild(enlace);
    listaFlotante.appendChild(li);
  });
  var botonFlotante = document.createElement("button");
  botonFlotante.type = "button";
  botonFlotante.className = "flotante-boton";
  botonFlotante.setAttribute("aria-label", "Mostrar redes sociales");
  botonFlotante.setAttribute("aria-expanded", "false");
  botonFlotante.setAttribute("aria-controls", "redes-flotantes");
  var iconoBoton = document.createElement("img");
  iconoBoton.className = "icono-blanco";
  iconoBoton.src = "img/redes/minimal/sociales.svg";
  iconoBoton.alt = "";
  botonFlotante.appendChild(iconoBoton);
  botonFlotante.addEventListener("click", function () {
    var abierto = flotante.classList.toggle("abierto");
    botonFlotante.setAttribute("aria-expanded", abierto ? "true" : "false");
    botonFlotante.setAttribute("aria-label", abierto ? "Ocultar redes sociales" : "Mostrar redes sociales");
  });
  flotante.appendChild(listaFlotante);
  flotante.appendChild(botonFlotante);
  document.body.appendChild(flotante);
})();
