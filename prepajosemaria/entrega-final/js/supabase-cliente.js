/* ==========================================================================
   Archivo: js/supabase-cliente.js
   Crea el cliente de Supabase que usan las páginas del portal.

   La llave "publishable" es pública: está hecha para ir en el navegador.
   Lo que protege los datos es el RLS de la base, no esta llave.
   NUNCA pongas aquí la llave secreta (sb_secret_... o service_role).

   La librería está guardada en js/vendor/supabase-js.min.js (v2.118.0),
   así el portal no depende de un CDN externo.
   ========================================================================== */

var URL_SUPABASE = "https://rnnkmlhjtgdzkijueefb.supabase.co";
var LLAVE_SUPABASE = "sb_publishable_0JI000gc6Cp4egVt4RxX1A_C6QWJttn";

/* "supabase" es el nombre global que expone la librería; el cliente que
   usamos se llama distinto para no confundirlos. */
var clienteSupabase = supabase.createClient(URL_SUPABASE, LLAVE_SUPABASE, {
  auth: {
    persistSession: true,      // mantiene la sesión al cambiar de página
    autoRefreshToken: true,    // renueva el token antes de que venza
  },
});
