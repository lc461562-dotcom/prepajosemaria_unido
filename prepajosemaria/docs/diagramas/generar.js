/* ============================================================================
   Genera los diagramas del modelo de datos.

   Requiere Node.js y el paquete @viz-js/viz (Graphviz compilado a WebAssembly):

       npm install @viz-js/viz
       node docs/diagramas/generar.js

   Escribe los .dot y los .svg en esta misma carpeta. Los PNG se generan
   aparte con ImageMagick:

       magick -density 110 er-personas.svg   -background white -alpha remove -trim +repage -bordercolor white -border 24 er-personas.png
       magick -density 110 er-academico.svg  -background white -alpha remove -trim +repage -bordercolor white -border 24 er-academico.png
       magick -density 120 er-evaluacion.svg -background white -alpha remove -trim +repage -bordercolor white -border 24 er-evaluacion.png
       magick -density 90  tablas.svg        -background white -alpha remove -trim +repage -bordercolor white -border 24 tablas.png

   Los .dot son la fuente editable: si cambia el modelo, se ajustan aquí y se
   vuelve a ejecutar.
   ============================================================================ */

const fs = require("fs");
const path = require("path");
const { instance } = require("@viz-js/viz");

const SALIDA = __dirname;
const F = "Liberation Sans";

const C = {
  azul: "#0E2B4A",
  azulMedio: "#2076A8",
  suave: "#51657A",
  linea: "#8FA6BC",
  dorado: "#B8860B",
  entidad: "#E6F5FA",
  relacion: "#F7E8C6",
  atributo: "#FFFFFF",
  externa: "#F2F4F6",
};

/* --------------------------------------------------------------------------
   1. DIAGRAMAS DE CHEN (entidad-relación)
   -------------------------------------------------------------------------- */

const MODULOS = [
  {
    archivo: "er-personas",
    titulo: "Modelo entidad-relación · Personas y contacto",
    entidades: {
      PERSONA: { atributos: ["id", "nombre", "apellidos", "curp", "fecha_nacimiento", "correo"] },
      DIRECCION: { atributos: ["id", "calle", "num_exterior", "num_interior", "colonia", "municipio", "estado", "codigo_postal", "referencias"] },
      TELEFONO: { atributos: ["id", "numero", "es_principal"] },
      GENERO: { atributos: ["id", "nombre"] },
      TIPO_TELEFONO: { atributos: ["id", "nombre"] },
      PARENTESCO: { atributos: ["id", "nombre"] },
      ALUMNO: { atributos: ["persona_id", "matricula", "fecha_ingreso", "estado", "foto_path"] },
      DOCENTE: { atributos: ["persona_id", "cedula", "activo"] },
      TUTOR: { atributos: ["persona_id", "ocupacion"] },
      PERFIL: { atributos: ["id", "rol", "activo", "ultimo_acceso"] },
      ESCUELA: { titulo: "ESCUELA_SECUNDARIA", atributos: ["id", "nombre", "municipio"] },
      AREA: { atributos: ["id", "nombre"] },
    },
    relaciones: [
      { nombre: "vive en", a: "PERSONA", b: "DIRECCION", cardA: "N", cardB: "1" },
      { nombre: "tiene", a: "PERSONA", b: "TELEFONO", cardA: "1", cardB: "N" },
      { nombre: "es de tipo", a: "TELEFONO", b: "TIPO_TELEFONO", cardA: "N", cardB: "1" },
      { nombre: "se identifica", a: "PERSONA", b: "GENERO", cardA: "N", cardB: "1" },
      { nombre: "es un", a: "ALUMNO", b: "PERSONA", cardA: "1", cardB: "1" },
      { nombre: "es un", a: "DOCENTE", b: "PERSONA", cardA: "1", cardB: "1" },
      { nombre: "es un", a: "TUTOR", b: "PERSONA", cardA: "1", cardB: "1" },
      { nombre: "accede", a: "PERFIL", b: "PERSONA", cardA: "1", cardB: "1" },
      { nombre: "proviene de", a: "ALUMNO", b: "ESCUELA", cardA: "N", cardB: "1" },
      { nombre: "se especializa", a: "DOCENTE", b: "AREA", cardA: "N", cardB: "1" },
      {
        nombre: "tutoría", a: "ALUMNO", b: "TUTOR", cardA: "N", cardB: "N",
        atributos: ["contacto_principal", "puede_ver_calificaciones"],
        tercero: { entidad: "PARENTESCO", card: "1" },
      },
    ],
  },
  {
    archivo: "er-academico",
    titulo: "Modelo entidad-relación · Estructura académica",
    entidades: {
      CICLO: { titulo: "CICLO_ESCOLAR", atributos: ["id", "nombre", "fecha_inicio", "fecha_fin", "activo"] },
      PLAN: { titulo: "PLAN_ESTUDIO", atributos: ["id", "nombre", "clave", "anio", "vigente"] },
      MATERIA: { atributos: ["id", "clave", "nombre", "semestre", "horas_semana", "creditos", "tipo", "activa"] },
      GRUPO: { atributos: ["id", "semestre", "nombre", "turno", "aula", "capacidad", "activo"] },
      ASIGNACION: { atributos: ["id"] },
      HORARIO: { atributos: ["id", "dia", "hora_inicio", "hora_fin", "aula"] },
      ALUMNO_GRUPO: { atributos: ["id", "fecha_alta", "activo"] },
      ALUMNO: { externa: true },
      DOCENTE: { externa: true },
    },
    relaciones: [
      { nombre: "abre", a: "CICLO", b: "GRUPO", cardA: "1", cardB: "N" },
      { nombre: "incluye", a: "PLAN", b: "MATERIA", cardA: "1", cardB: "N" },
      { nombre: "se cursa en", a: "MATERIA", b: "ASIGNACION", cardA: "1", cardB: "N" },
      { nombre: "agrupa", a: "GRUPO", b: "ASIGNACION", cardA: "1", cardB: "N" },
      { nombre: "imparte", a: "DOCENTE", b: "ASIGNACION", cardA: "1", cardB: "N" },
      { nombre: "se agenda", a: "ASIGNACION", b: "HORARIO", cardA: "1", cardB: "N" },
      { nombre: "inscribe", a: "ALUMNO", b: "ALUMNO_GRUPO", cardA: "1", cardB: "N" },
      { nombre: "recibe", a: "GRUPO", b: "ALUMNO_GRUPO", cardA: "1", cardB: "N" },
      { nombre: "rige", a: "CICLO", b: "ALUMNO_GRUPO", cardA: "1", cardB: "N" },
      { nombre: "tutor de", a: "DOCENTE", b: "GRUPO", cardA: "1", cardB: "N" },
    ],
  },
  {
    archivo: "er-evaluacion",
    titulo: "Modelo entidad-relación · Evaluación y asistencia",
    entidades: {
      PERIODO: { titulo: "PERIODO_EVALUACION", atributos: ["id", "nombre", "tipo", "orden", "fecha_inicio", "fecha_fin"] },
      CALIFICACION: { atributos: ["id", "valor", "comentario", "creado_en"] },
      ASISTENCIA: { atributos: ["id", "fecha", "estado", "observacion", "creado_en"] },
      CICLO: { titulo: "CICLO_ESCOLAR", externa: true },
      ALUMNO: { externa: true },
      ASIGNACION: { externa: true },
      PERFIL: { externa: true },
    },
    relaciones: [
      { nombre: "define", a: "CICLO", b: "PERIODO", cardA: "1", cardB: "N" },
      { nombre: "evalúa", a: "ASIGNACION", b: "CALIFICACION", cardA: "1", cardB: "N" },
      { nombre: "obtiene", a: "ALUMNO", b: "CALIFICACION", cardA: "1", cardB: "N" },
      { nombre: "agrupa", a: "PERIODO", b: "CALIFICACION", cardA: "1", cardB: "N" },
      { nombre: "captura", a: "PERFIL", b: "CALIFICACION", cardA: "1", cardB: "N" },
      { nombre: "pasa lista", a: "ASIGNACION", b: "ASISTENCIA", cardA: "1", cardB: "N" },
      { nombre: "acumula", a: "ALUMNO", b: "ASISTENCIA", cardA: "1", cardB: "N" },
      { nombre: "captura", a: "PERFIL", b: "ASISTENCIA", cardA: "1", cardB: "N" },
    ],
  },
];

function etiquetaGrafo(titulo, subtitulo) {
  return `<TABLE BORDER="0" CELLBORDER="0" CELLSPACING="0" CELLPADDING="1">
    <TR><TD ALIGN="LEFT"><FONT POINT-SIZE="22" COLOR="${C.azul}"><B>${titulo}</B></FONT></TD></TR>
    <TR><TD ALIGN="LEFT"><FONT POINT-SIZE="10" COLOR="${C.suave}">${subtitulo}</FONT></TD></TR>
  </TABLE>`;
}

function dotChen(mod) {
  const nodos = [];
  const aristas = [];
  let r = 0;

  for (const [id, e] of Object.entries(mod.entidades)) {
    const titulo = e.titulo || id;
    if (e.externa) {
      nodos.push(`  ${id} [label="${titulo}", shape=box, style="rounded,dashed,filled", fillcolor="${C.externa}", color="${C.suave}", fontcolor="${C.suave}", penwidth=1.1];`);
      continue;
    }
    nodos.push(`  ${id} [label="${titulo}", shape=box, style="rounded,filled", fillcolor="${C.entidad}", color="${C.azulMedio}", penwidth=1.4, fontsize=13];`);
    for (const a of e.atributos) {
      const aid = `${id}__${a}`;
      nodos.push(`  ${aid} [label="${a}", shape=ellipse, style="filled", fillcolor="${C.atributo}", color="#BFD6E6", fontsize=9.5, penwidth=0.9];`);
      aristas.push(`  ${id} -- ${aid} [dir=none, color="${C.linea}", penwidth=0.8, len=0.7];`);
    }
  }

  for (const rel of mod.relaciones) {
    const rid = `R${r++}`;
    nodos.push(`  ${rid} [label="${rel.nombre}", shape=diamond, style="filled", fillcolor="${C.relacion}", color="${C.dorado}", fontsize=9.5, penwidth=1.1, margin="0.02,0.01"];`);
    aristas.push(`  ${rel.a} -- ${rid} [dir=none, color="${C.suave}", penwidth=1.2, len=1.5, taillabel="${rel.cardA}", labeldistance=1.8, fontsize=9, fontcolor="${C.azul}"];`);
    aristas.push(`  ${rid} -- ${rel.b} [dir=none, color="${C.suave}", penwidth=1.2, len=1.5, headlabel="${rel.cardB}", labeldistance=1.8, fontsize=9, fontcolor="${C.azul}"];`);
    if (rel.tercero) {
      aristas.push(`  ${rid} -- ${rel.tercero.entidad} [dir=none, color="${C.suave}", penwidth=1.2, len=1.2, headlabel="${rel.tercero.card}", labeldistance=1.8, fontsize=9, fontcolor="${C.azul}"];`);
    }
    for (const a of rel.atributos || []) {
      const aid = `${rid}__${a}`;
      nodos.push(`  ${aid} [label="${a}", shape=ellipse, style="filled", fillcolor="${C.atributo}", color="#BFD6E6", fontsize=9, penwidth=0.9];`);
      aristas.push(`  ${rid} -- ${aid} [dir=none, color="${C.linea}", penwidth=0.8, len=0.7, style=dashed];`);
    }
  }

  return `graph CHEN {
  graph [overlap=false, splines=true, sep="+22", esep="+12", pad=0.3, bgcolor="white",
         fontname="${F}", label=<
${etiquetaGrafo(mod.titulo,
  "Rectángulo = entidad · Óvalo = atributo · Rombo = relación · Letra = cardinalidad")}
         >, labelloc=t, labeljust=l, fontcolor="${C.azul}"];
  node  [fontname="${F}", fontsize=10];
  edge  [fontname="${F}"];
${nodos.join("\n")}
${aristas.join("\n")}
}`;
}

/* --------------------------------------------------------------------------
   2. MODELO FÍSICO (tablas, columnas y llaves)
   -------------------------------------------------------------------------- */

// [nombre, tipo, llave]
const T = (nombre, columnas) => ({ nombre, columnas });

const TABLAS = [
  T("generos", [["id", "smallint", "PK"], ["nombre", "text", "UK"]]),
  T("tipos_telefono", [["id", "smallint", "PK"], ["nombre", "text", "UK"]]),
  T("parentescos", [["id", "smallint", "PK"], ["nombre", "text", "UK"]]),
  T("areas", [["id", "smallint", "PK"], ["nombre", "text", "UK"]]),
  T("escuelas_secundaria", [["id", "smallint", "PK"], ["nombre", "text", "UK"], ["municipio", "text", ""]]),
  T("direcciones", [
    ["id", "uuid", "PK"], ["calle", "text", ""], ["numero_exterior", "text", ""],
    ["numero_interior", "text", ""], ["colonia", "text", ""], ["municipio", "text", ""],
    ["estado", "text", ""], ["codigo_postal", "char(5)", ""], ["referencias", "text", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("personas", [
    ["id", "uuid", "PK"], ["nombre", "text", ""], ["apellidos", "text", ""],
    ["curp", "text", "UK"], ["fecha_nacimiento", "date", ""], ["genero_id", "smallint", "FK"],
    ["correo", "text", ""], ["direccion_id", "uuid", "FK"],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("telefonos", [
    ["id", "uuid", "PK"], ["persona_id", "uuid", "FK"], ["tipo_telefono_id", "smallint", "FK"],
    ["numero", "text", ""], ["es_principal", "bool", ""], ["creado_en", "timestamptz", ""],
  ]),
  T("perfiles", [
    ["id", "uuid", "PK"], ["persona_id", "uuid", "FK UK"], ["rol", "enum", ""],
    ["activo", "bool", ""], ["ultimo_acceso", "timestamptz", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("alumnos", [
    ["persona_id", "uuid", "PK FK"], ["matricula", "text", "UK"],
    ["escuela_secundaria_id", "smallint", "FK"], ["foto_path", "text", ""],
    ["fecha_ingreso", "date", ""], ["estado", "enum", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("docentes", [
    ["persona_id", "uuid", "PK FK"], ["cedula", "text", "UK"], ["area_id", "smallint", "FK"],
    ["activo", "bool", ""], ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("tutores", [
    ["persona_id", "uuid", "PK FK"], ["ocupacion", "text", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("alumno_tutor", [
    ["alumno_id", "uuid", "PK FK"], ["tutor_id", "uuid", "PK FK"],
    ["parentesco_id", "smallint", "FK"], ["contacto_principal", "bool", ""],
    ["puede_ver_calificaciones", "bool", ""], ["creado_en", "timestamptz", ""],
  ]),

  T("ciclos_escolares", [
    ["id", "uuid", "PK"], ["nombre", "text", "UK"], ["fecha_inicio", "date", ""],
    ["fecha_fin", "date", ""], ["activo", "bool", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("planes_estudio", [
    ["id", "uuid", "PK"], ["nombre", "text", ""], ["clave", "text", "UK"],
    ["anio", "smallint", ""], ["vigente", "bool", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("materias", [
    ["id", "uuid", "PK"], ["plan_id", "uuid", "FK"], ["area_id", "smallint", "FK"],
    ["clave", "text", ""], ["nombre", "text", ""], ["semestre", "smallint", ""],
    ["horas_semana", "smallint", ""], ["creditos", "smallint", ""], ["tipo", "enum", ""],
    ["activa", "bool", ""], ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("grupos", [
    ["id", "uuid", "PK"], ["ciclo_id", "uuid", "FK"], ["semestre", "smallint", ""],
    ["nombre", "text", ""], ["turno", "enum", ""], ["aula", "text", ""],
    ["capacidad", "smallint", ""], ["tutor_id", "uuid", "FK"], ["activo", "bool", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("alumno_grupo", [
    ["id", "uuid", "PK"], ["alumno_id", "uuid", "FK"], ["grupo_id", "uuid", "FK"],
    ["ciclo_id", "uuid", "FK"], ["fecha_alta", "date", ""], ["activo", "bool", ""],
    ["creado_en", "timestamptz", ""],
  ]),
  T("asignaciones", [
    ["id", "uuid", "PK"], ["grupo_id", "uuid", "FK"], ["materia_id", "uuid", "FK"],
    ["docente_id", "uuid", "FK"], ["creado_en", "timestamptz", ""],
  ]),
  T("horarios", [
    ["id", "uuid", "PK"], ["asignacion_id", "uuid", "FK"], ["dia", "smallint", ""],
    ["hora_inicio", "time", ""], ["hora_fin", "time", ""], ["aula", "text", ""],
  ]),

  T("periodos_evaluacion", [
    ["id", "uuid", "PK"], ["ciclo_id", "uuid", "FK"], ["nombre", "text", ""],
    ["tipo", "enum", ""], ["orden", "smallint", ""], ["fecha_inicio", "date", ""],
    ["fecha_fin", "date", ""],
  ]),
  T("calificaciones", [
    ["id", "uuid", "PK"], ["alumno_id", "uuid", "FK"], ["asignacion_id", "uuid", "FK"],
    ["periodo_id", "uuid", "FK"], ["valor", "numeric(4,2)", ""], ["comentario", "text", ""],
    ["registrado_por", "uuid", "FK"], ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
  T("asistencias", [
    ["id", "uuid", "PK"], ["alumno_id", "uuid", "FK"], ["asignacion_id", "uuid", "FK"],
    ["fecha", "date", ""], ["estado", "enum", ""], ["observacion", "text", ""],
    ["registrado_por", "uuid", "FK"], ["creado_en", "timestamptz", ""],
  ]),

  T("aspirantes", [
    ["id", "uuid", "PK"], ["nombre", "text", ""], ["apellidos", "text", ""],
    ["telefono", "text", ""], ["correo", "text", ""], ["fecha_nacimiento", "date", ""],
    ["ciclo_interes", "text", ""], ["grado_interes", "smallint", ""], ["colegio", "text", ""],
    ["mensaje", "text", ""], ["origen", "enum", ""], ["estado", "enum", ""],
    ["asignado_a", "uuid", "FK"], ["acepta_privacidad", "bool", ""],
    ["creado_en", "timestamptz", ""], ["actualizado_en", "timestamptz", ""],
  ]),
];

// [tabla origen, columna, tabla destino, columna]
const LLAVES = [
  ["personas", "genero_id", "generos", "id"],
  ["personas", "direccion_id", "direcciones", "id"],
  ["telefonos", "persona_id", "personas", "id"],
  ["telefonos", "tipo_telefono_id", "tipos_telefono", "id"],
  ["perfiles", "persona_id", "personas", "id"],
  ["alumnos", "persona_id", "personas", "id"],
  ["alumnos", "escuela_secundaria_id", "escuelas_secundaria", "id"],
  ["docentes", "persona_id", "personas", "id"],
  ["docentes", "area_id", "areas", "id"],
  ["tutores", "persona_id", "personas", "id"],
  ["alumno_tutor", "alumno_id", "alumnos", "persona_id"],
  ["alumno_tutor", "tutor_id", "tutores", "persona_id"],
  ["alumno_tutor", "parentesco_id", "parentescos", "id"],

  ["materias", "plan_id", "planes_estudio", "id"],
  ["materias", "area_id", "areas", "id"],
  ["grupos", "ciclo_id", "ciclos_escolares", "id"],
  ["grupos", "tutor_id", "docentes", "persona_id"],
  ["alumno_grupo", "alumno_id", "alumnos", "persona_id"],
  ["alumno_grupo", "grupo_id", "grupos", "id"],
  ["alumno_grupo", "ciclo_id", "ciclos_escolares", "id"],
  ["asignaciones", "grupo_id", "grupos", "id"],
  ["asignaciones", "materia_id", "materias", "id"],
  ["asignaciones", "docente_id", "docentes", "persona_id"],
  ["horarios", "asignacion_id", "asignaciones", "id"],

  ["periodos_evaluacion", "ciclo_id", "ciclos_escolares", "id"],
  ["calificaciones", "alumno_id", "alumnos", "persona_id"],
  ["calificaciones", "asignacion_id", "asignaciones", "id"],
  ["calificaciones", "periodo_id", "periodos_evaluacion", "id"],
  ["calificaciones", "registrado_por", "perfiles", "id"],
  ["asistencias", "alumno_id", "alumnos", "persona_id"],
  ["asistencias", "asignacion_id", "asignaciones", "id"],
  ["asistencias", "registrado_por", "perfiles", "id"],

  ["aspirantes", "asignado_a", "perfiles", "id"],
];

function nodoTabla(t) {
  const filas = t.columnas.map(([nombre, tipo, llave]) => {
    const pk = llave.indexOf("PK") !== -1;
    const fondo = pk ? "#E6F5FA" : "#FFFFFF";
    const insignia = llave
      ? `<FONT COLOR="${C.dorado}" POINT-SIZE="8"><B>${llave}</B></FONT>`
      : "";
    return `<TR>` +
      `<TD ALIGN="LEFT" PORT="${nombre}" BGCOLOR="${fondo}"><FONT POINT-SIZE="9">${nombre}</FONT></TD>` +
      `<TD ALIGN="LEFT" BGCOLOR="${fondo}"><FONT POINT-SIZE="8.5" COLOR="${C.suave}">${tipo}</FONT></TD>` +
      `<TD ALIGN="RIGHT" BGCOLOR="${fondo}">${insignia}</TD>` +
      `</TR>`;
  }).join("");

  return `  ${t.nombre} [label=<
    <TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" CELLPADDING="3" COLOR="${C.azulMedio}">
      <TR><TD COLSPAN="3" BGCOLOR="${C.azul}" ALIGN="CENTER"><FONT COLOR="white" POINT-SIZE="10.5"><B>${t.nombre}</B></FONT></TD></TR>
      ${filas}
    </TABLE>>];`;
}

function dotTablas() {
  const nodos = TABLAS.map(nodoTabla).join("\n");

  const aristas = LLAVES.map(([origen, puertoOrigen, destino, puertoDestino]) =>
    `  ${origen}:${puertoOrigen} -> ${destino}:${puertoDestino} [dir=both, arrowtail=crow, arrowhead=tee, color="${C.azulMedio}", penwidth=1.0, arrowsize=0.7];`
  ).join("\n");

  const leyenda = `  LEYENDA [shape=plaintext, style="filled", fillcolor="white", color="white", label=<
    <TABLE BORDER="0" CELLBORDER="0" CELLSPACING="5" CELLPADDING="2">
      <TR><TD COLSPAN="2" ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.suave}"><B>LLAVES</B></FONT></TD></TR>
      <TR><TD ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.dorado}"><B>PK</B></FONT></TD><TD ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.suave}">primaria</FONT></TD></TR>
      <TR><TD ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.dorado}"><B>FK</B></FONT></TD><TD ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.suave}">foránea</FONT></TD></TR>
      <TR><TD ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.dorado}"><B>UK</B></FONT></TD><TD ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.suave}">valor único</FONT></TD></TR>
      <TR><TD COLSPAN="2"> </TD></TR>
      <TR><TD COLSPAN="2" ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.suave}">Barra = uno</FONT></TD></TR>
      <TR><TD COLSPAN="2" ALIGN="LEFT"><FONT POINT-SIZE="9" COLOR="${C.suave}">Flecha gruesa = muchos</FONT></TD></TR>
    </TABLE>>];`;

  return `digraph TABLAS {
  graph [rankdir=LR, splines=spline, nodesep=0.35, ranksep=0.55, pad=0.3, bgcolor="white",
         label=<
${etiquetaGrafo("Modelo físico · 24 tablas y sus llaves",
  "PK = llave primaria · FK = llave foránea · UK = valor único · Barra = uno · Flecha gruesa = muchos")}
         >, labelloc=t, labeljust=l, fontcolor="${C.azul}"];
  node  [shape=plaintext, fontname="${F}", fontsize=9];
  edge  [fontname="${F}"];
${nodos}
${aristas}
${leyenda}
}`;
}

/* --------------------------------------------------------------------------
   3. RENDER
   -------------------------------------------------------------------------- */

(async () => {
  const viz = await instance();

  const tareas = [
    ...MODULOS.map((m) => ({ archivo: m.archivo, dot: dotChen(m), engine: "neato" })),
    { archivo: "tablas", dot: dotTablas(), engine: "dot" },
  ];

  for (const t of tareas) {
    fs.writeFileSync(path.join(SALIDA, t.archivo + ".dot"), t.dot);
    const svg = viz.renderString(t.dot, { format: "svg", engine: t.engine });
    fs.writeFileSync(path.join(SALIDA, t.archivo + ".svg"), svg);
    console.log(t.archivo, "ok", Math.round(svg.length / 1024) + " KB");
  }
})();
