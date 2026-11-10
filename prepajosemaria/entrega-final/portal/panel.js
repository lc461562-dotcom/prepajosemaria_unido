/* ==========================================================================
   Archivo: portal/panel.js
   Panel del Control escolar. Lee las vistas de solo lectura:

     vista_alumno_detalle      ficha del alumno
     vista_horario_alumno      horario semanal
     vista_boleta              calificaciones por periodo
     vista_asistencia_resumen  asistencias por materia

   El RLS decide qué filas llegan según el rol de la cuenta:
   el alumno solo ve lo suyo; administración ve a todos.

   Requiere: js/vendor/supabase-js.min.js, js/supabase-cliente.js
   ========================================================================== */

(function () {
  "use strict";

  var DIAS = { 1: "Lunes", 2: "Martes", 3: "Miércoles", 4: "Jueves",
               5: "Viernes", 6: "Sábado", 7: "Domingo" };

  var ROLES = {
    admin: "Administrador",
    control_escolar: "Control escolar",
    docente: "Docente",
    alumno: "Estudiante",
    tutor: "Tutor",
  };

  var vista      = document.getElementById("vista");
  var aviso      = document.getElementById("aviso");
  var cargando   = document.getElementById("cargando");
  var nombreSpan = document.getElementById("usuario-nombre");
  var rolSpan    = document.getElementById("usuario-rol");

  var alumnosEnLista = [];   // para el buscador de administración

  /* ------------------------------------------------------------------ */
  /* Utilidades                                                          */
  /* ------------------------------------------------------------------ */

  function esc(valor) {
    return String(valor === null || valor === undefined ? "" : valor)
      .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
  }

  function hora(texto) {
    return texto ? String(texto).slice(0, 5) : "";
  }

  function calificacion(valor) {
    if (valor === null || valor === undefined) return "—";
    var numero = Number(valor);
    return isNaN(numero) ? esc(valor) : numero.toFixed(1);
  }

  function mostrarAviso(texto) {
    aviso.textContent = texto;
    aviso.hidden = false;
  }

  function terminarCarga() {
    cargando.hidden = true;
  }

  function fecha(f) {
    if (!f) return "—";
    var partes = String(f).split("-");
    if (partes.length !== 3) return esc(f);
    return partes[2] + "/" + partes[1] + "/" + partes[0];
  }

  /* ------------------------------------------------------------------ */
  /* Arranque                                                            */
  /* ------------------------------------------------------------------ */

  document.getElementById("boton-salir").addEventListener("click", async function () {
    await clienteSupabase.auth.signOut();
    location.replace("index.html");
  });

  clienteSupabase.auth.onAuthStateChange(function (evento) {
    if (evento === "SIGNED_OUT") location.replace("index.html");
  });

  (async function iniciar() {
    var sesion = await clienteSupabase.auth.getSession();
    if (!sesion.data.session) {
      location.replace("index.html");
      return;
    }

    var usuario = sesion.data.session.user;

    var respuesta = await clienteSupabase
      .from("perfiles")
      .select("rol, persona_id, personas(nombre, apellidos)")
      .eq("id", usuario.id)
      .maybeSingle();

    if (respuesta.error) {
      terminarCarga();
      mostrarAviso("No se pudo leer tu perfil. Recarga la página o pide apoyo en Control escolar.");
      return;
    }

    if (!respuesta.data) {
      terminarCarga();
      mostrarAviso("La cuenta " + usuario.email +
        " entró correctamente, pero todavía no tiene perfil asignado. Pide apoyo en Control escolar.");
      return;
    }

    var perfil = respuesta.data;
    var persona = perfil.personas || {};

    nombreSpan.textContent =
      ((persona.nombre || "") + " " + (persona.apellidos || "")).trim() || usuario.email;
    rolSpan.textContent = ROLES[perfil.rol] || perfil.rol;
    rolSpan.hidden = false;

    terminarCarga();

    if (perfil.rol === "alumno") {
      await panelAlumno(perfil.persona_id);
    } else if (perfil.rol === "admin" || perfil.rol === "control_escolar") {
      await panelAdministrativo();
    } else if (perfil.rol === "docente") {
      await panelDocente(perfil.persona_id);
    } else if (perfil.rol === "tutor") {
      await panelTutor(perfil.persona_id);
    } else {
      mostrarAviso("El rol de tu cuenta no está reconocido. Pide apoyo en Control escolar.");
    }
  })();

  /* ------------------------------------------------------------------ */
  /* Estudiante: su propia información                                   */
  /* ------------------------------------------------------------------ */

  async function panelAlumno(personaId) {
    if (!personaId) {
      mostrarAviso("Tu cuenta no está ligada a un expediente de alumno. Pide apoyo en Control escolar.");
      return;
    }

    await verAlumno(personaId, false);
  }

  /* ------------------------------------------------------------------ */
  /* Administración: lista de alumnos                                    */
  /* ------------------------------------------------------------------ */

  async function panelAdministrativo() {
    var respuesta = await clienteSupabase
      .from("vista_alumno_detalle")
      .select("id, matricula, nombre, apellidos, semestre, grupo, turno, ciclo")
      .order("apellidos", { ascending: true });

    if (respuesta.error) {
      mostrarAviso("No se pudo cargar la lista de alumnos: " + esc(respuesta.error.message));
      return;
    }

    alumnosEnLista = respuesta.data || [];
    pintarLista("");
  }

  function pintarLista(filtro) {
    vista.innerHTML =
      "<section class=\"panel-tarjeta\">" +
        "<h2>Alumnos</h2>" +
        "<div class=\"panel-buscador\">" +
          "<input type=\"search\" id=\"buscador\" placeholder=\"Buscar por nombre o matrícula\" " +
                 "aria-label=\"Buscar alumno\">" +
          "<span class=\"panel-conteo\" id=\"conteo\"></span>" +
        "</div>" +
        "<div class=\"tabla-scroll\">" +
          "<table class=\"tabla-panel\">" +
            "<thead><tr><th>Matrícula</th><th>Alumno</th><th>Grupo</th><th>Turno</th><th>Ciclo</th><th></th></tr></thead>" +
            "<tbody id=\"cuerpo-lista\"></tbody>" +
          "</table>" +
        "</div>" +
      "</section>";

    var buscador = document.getElementById("buscador");
    buscador.value = filtro || "";
    buscador.addEventListener("input", function () {
      actualizarFilas(buscador.value);
    });
    actualizarFilas(buscador.value);
  }

  /* Solo se repinta el cuerpo de la tabla, así el cursor no salta del buscador. */
  function actualizarFilas(filtro) {
    var texto = (filtro || "").trim().toLowerCase();

    var filas = alumnosEnLista.filter(function (al) {
      if (!texto) return true;
      return (al.matricula + " " + al.nombre + " " + al.apellidos).toLowerCase().indexOf(texto) !== -1;
    });

    var cuerpo = filas.map(function (al) {
      return "<tr>" +
        "<td>" + esc(al.matricula) + "</td>" +
        "<td>" + esc(al.apellidos) + ", " + esc(al.nombre) + "</td>" +
        "<td>" + esc(al.semestre) + "° " + esc(al.grupo) + "</td>" +
        "<td>" + esc(al.turno) + "</td>" +
        "<td>" + esc(al.ciclo) + "</td>" +
        "<td><button type=\"button\" class=\"boton-tabla\" data-ver-alumno=\"" + esc(al.id) + "\">Ver</button></td>" +
        "</tr>";
    }).join("");

    if (!filas.length) {
      cuerpo = "<tr><td colspan=\"6\" class=\"panel-vacio\">" +
        (alumnosEnLista.length ? "Ningún alumno coincide con la búsqueda." : "Todavía no hay alumnos registrados.") +
        "</td></tr>";
    }

    document.getElementById("cuerpo-lista").innerHTML = cuerpo;
    document.getElementById("conteo").textContent = filas.length + " de " + alumnosEnLista.length;
  }

  /* ------------------------------------------------------------------ */
  /* Docente: sus materias y grupos                                      */
  /* ------------------------------------------------------------------ */

  async function panelDocente(personaId) {
    var docente = await clienteSupabase
      .from("docentes")
      .select("persona_id")
      .eq("persona_id", personaId)
      .maybeSingle();

    if (docente.error || !docente.data) {
      mostrarAviso("Tu cuenta no está ligada a un expediente de docente. Pide apoyo en Control escolar.");
      return;
    }

    var respuesta = await clienteSupabase
      .from("asignaciones")
      .select("id, grupos(semestre, nombre, turno), materias(nombre, clave)")
      .eq("docente_id", personaId);

    if (respuesta.error) {
      mostrarAviso("No se pudo cargar tu carga académica.");
      return;
    }

    var filas = (respuesta.data || []).map(function (a) {
      var grupo = a.grupos || {};
      var materia = a.materias || {};
      return "<tr>" +
        "<td>" + esc(materia.nombre) + "</td>" +
        "<td>" + esc(materia.clave || "—") + "</td>" +
        "<td>" + esc(grupo.semestre) + "° " + esc(grupo.nombre) + "</td>" +
        "<td>" + esc(grupo.turno) + "</td>" +
        "</tr>";
    }).join("");

    vista.innerHTML =
      "<section class=\"panel-tarjeta\">" +
        "<h2>Mi carga académica</h2>" +
        "<div class=\"tabla-scroll\">" +
          "<table class=\"tabla-panel\">" +
            "<thead><tr><th>Materia</th><th>Clave</th><th>Grupo</th><th>Turno</th></tr></thead>" +
            "<tbody>" + (filas || "<tr><td colspan=\"4\" class=\"panel-vacio\">Sin materias asignadas.</td></tr>") + "</tbody>" +
          "</table>" +
        "</div>" +
      "</section>";
  }

  /* ------------------------------------------------------------------ */
  /* Tutor: sus alumnos                                                  */
  /* ------------------------------------------------------------------ */

  async function panelTutor(personaId) {
    var tutor = await clienteSupabase
      .from("tutores")
      .select("persona_id")
      .eq("persona_id", personaId)
      .maybeSingle();

    if (tutor.error || !tutor.data) {
      mostrarAviso("Tu cuenta no está ligada a un expediente de tutor. Pide apoyo en Control escolar.");
      return;
    }

    var vinculos = await clienteSupabase
      .from("alumno_tutor")
      .select("alumno_id")
      .eq("tutor_id", personaId);

    var ids = (vinculos.data || []).map(function (v) { return v.alumno_id; });

    if (!ids.length) {
      vista.innerHTML = "<section class=\"panel-tarjeta\"><h2>Mis alumnos</h2>" +
        "<p class=\"panel-vacio\">No hay alumnos vinculados a tu cuenta.</p></section>";
      return;
    }

    var respuesta = await clienteSupabase
      .from("vista_alumno_detalle")
      .select("id, matricula, nombre, apellidos, semestre, grupo, turno, ciclo")
      .in("id", ids)
      .order("apellidos", { ascending: true });

    if (respuesta.error) {
      mostrarAviso("No se pudo cargar la lista de alumnos.");
      return;
    }

    alumnosEnLista = respuesta.data || [];
    pintarLista("");
  }

  /* ------------------------------------------------------------------ */
  /* Detalle de un alumno                                                */
  /* ------------------------------------------------------------------ */

  async function verAlumno(alumnoId, conVolver) {
    vista.innerHTML = "<p class=\"panel-cargando\">Cargando expediente…</p>";

    var respuestas = await Promise.all([
      clienteSupabase.from("vista_alumno_detalle").select("*").eq("id", alumnoId).maybeSingle(),
      clienteSupabase.from("vista_horario_alumno").select("*").eq("alumno_id", alumnoId).order("dia").order("hora_inicio"),
      clienteSupabase.from("vista_boleta").select("*").eq("alumno_id", alumnoId).order("orden"),
      clienteSupabase.from("vista_asistencia_resumen").select("*").eq("alumno_id", alumnoId).order("materia"),
    ]);

    var ficha      = respuestas[0].data;
    var horario    = respuestas[1].data || [];
    var boleta     = respuestas[2].data || [];
    var asistencia = respuestas[3].data || [];

    if (!ficha) {
      vista.innerHTML = "<section class=\"panel-tarjeta\"><p class=\"panel-vacio\">" +
        "No se encontró el expediente o no tienes permiso para verlo.</p></section>";
      return;
    }

    vista.innerHTML =
      (conVolver ? "<button type=\"button\" class=\"boton-volver\" id=\"volver-lista\">← Volver a la lista</button>" : "") +
      tarjetaFicha(ficha) +
      tarjetaHorario(horario) +
      tarjetaBoleta(boleta) +
      tarjetaAsistencia(asistencia);

    if (conVolver) {
      document.getElementById("volver-lista").addEventListener("click", function () {
        pintarLista("");
      });
    }
  }

  function tarjetaFicha(f) {
    var nombreCompleto = f.nombre + " " + f.apellidos;
    var tutor = f.tutor_nombre
      ? f.tutor_nombre + " " + (f.tutor_apellidos || "") + (f.tutor_telefono ? " · " + f.tutor_telefono : "")
      : "—";

    return "<section class=\"panel-tarjeta panel-ficha\">" +
      "<h2>" + esc(nombreCompleto) + "</h2>" +
      "<dl class=\"ficha-datos\">" +
        dato("Matrícula", f.matricula) +
        dato("Ciclo", f.ciclo) +
        dato("Semestre y grupo", (f.semestre ? f.semestre + "° " + f.grupo : "—")) +
        dato("Turno", f.turno) +
        dato("Aula", f.aula) +
        dato("Estado", f.estado) +
        dato("Correo", f.correo) +
        dato("Teléfono", f.telefono) +
        dato("Fecha de nacimiento", fecha(f.fecha_nacimiento)) +
        dato("Tutor", tutor) +
      "</dl>" +
    "</section>";
  }

  function dato(etiqueta, valor) {
    return "<div><dt>" + esc(etiqueta) + "</dt><dd>" + esc(valor || "—") + "</dd></div>";
  }

  function tarjetaHorario(filas) {
    var cuerpo = filas.map(function (h) {
      return "<tr>" +
        "<td>" + esc(DIAS[h.dia] || h.dia) + "</td>" +
        "<td>" + esc(hora(h.hora_inicio)) + " – " + esc(hora(h.hora_fin)) + "</td>" +
        "<td>" + esc(h.materia) + "</td>" +
        "<td>" + esc(h.docente || "—") + "</td>" +
        "<td>" + esc(h.aula || "—") + "</td>" +
        "</tr>";
    }).join("");

    return "<section class=\"panel-tarjeta\">" +
      "<h2>Horario</h2>" +
      (filas.length
        ? "<div class=\"tabla-scroll\"><table class=\"tabla-panel\">" +
            "<thead><tr><th>Día</th><th>Hora</th><th>Materia</th><th>Docente</th><th>Aula</th></tr></thead>" +
            "<tbody>" + cuerpo + "</tbody></table></div>"
        : "<p class=\"panel-vacio\">Sin horario registrado.</p>") +
    "</section>";
  }

  function tarjetaBoleta(filas) {
    if (!filas.length) {
      return "<section class=\"panel-tarjeta\"><h2>Calificaciones</h2>" +
        "<p class=\"panel-vacio\">Sin calificaciones registradas.</p></section>";
    }

    /* Se agrupa por periodo conservando el orden que manda la vista. */
    var periodos = [];
    var porPeriodo = {};

    filas.forEach(function (c) {
      if (!porPeriodo[c.periodo]) {
        porPeriodo[c.periodo] = [];
        periodos.push(c.periodo);
      }
      porPeriodo[c.periodo].push(c);
    });

    var bloques = periodos.map(function (periodo) {
      var materias = porPeriodo[periodo];
      var suma = 0;
      var contador = 0;

      var cuerpo = materias.map(function (c) {
        if (c.valor !== null && c.valor !== undefined) {
          suma += Number(c.valor);
          contador++;
        }
        return "<tr>" +
          "<td>" + esc(c.materia) + "</td>" +
          "<td>" + esc(c.docente || "—") + "</td>" +
          "<td class=\"celda-nota\">" + calificacion(c.valor) + "</td>" +
          "</tr>";
      }).join("");

      var promedio = contador ? (suma / contador).toFixed(1) : "—";

      return "<h3 class=\"titulo-periodo\">" + esc(periodo) +
        "<span>Promedio " + promedio + "</span></h3>" +
        "<div class=\"tabla-scroll\"><table class=\"tabla-panel\">" +
          "<thead><tr><th>Materia</th><th>Docente</th><th>Calificación</th></tr></thead>" +
          "<tbody>" + cuerpo + "</tbody></table></div>";
    }).join("");

    return "<section class=\"panel-tarjeta\"><h2>Calificaciones</h2>" + bloques + "</section>";
  }

  function tarjetaAsistencia(filas) {
    var cuerpo = filas.map(function (a) {
      var total = Number(a.total_clases) || 0;
      var presentes = Number(a.presentes) || 0;
      var porcentaje = total ? Math.round((presentes / total) * 100) : 0;
      return "<tr>" +
        "<td>" + esc(a.materia) + "</td>" +
        "<td class=\"celda-nota\">" + presentes + "</td>" +
        "<td class=\"celda-nota\">" + (Number(a.faltas) || 0) + "</td>" +
        "<td class=\"celda-nota\">" + (Number(a.retardos) || 0) + "</td>" +
        "<td class=\"celda-nota\">" + (Number(a.justificadas) || 0) + "</td>" +
        "<td class=\"celda-nota\">" + total + "</td>" +
        "<td class=\"celda-nota\">" + porcentaje + " %</td>" +
        "</tr>";
    }).join("");

    return "<section class=\"panel-tarjeta\">" +
      "<h2>Asistencias</h2>" +
      (filas.length
        ? "<div class=\"tabla-scroll\"><table class=\"tabla-panel\">" +
            "<thead><tr><th>Materia</th><th>Presentes</th><th>Faltas</th><th>Retardos</th>" +
            "<th>Justificadas</th><th>Total</th><th>Asistencia</th></tr></thead>" +
            "<tbody>" + cuerpo + "</tbody></table></div>"
        : "<p class=\"panel-vacio\">Sin asistencias registradas.</p>") +
    "</section>";
  }

  /* ------------------------------------------------------------------ */
  /* Clics dentro de la vista                                            */
  /* ------------------------------------------------------------------ */

  vista.addEventListener("click", function (evento) {
    var boton = evento.target.closest("[data-ver-alumno]");
    if (!boton) return;
    verAlumno(boton.getAttribute("data-ver-alumno"), true);
  });
})();
