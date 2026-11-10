# Datos de ejemplo (ficticios)

`alumnos_ejemplo.xlsx`: 24 alumnos inventados de **1° A matutino**, listos para
probar **Importar alumnos** en el portal (menú de administración).

Antes de importar necesitas: haber ejecutado `seed.sql` y `seed_demo.sql` (crean el
ciclo activo y el grupo 1° A) y tener `SUPABASE_SERVICE_KEY` en `portal/.env`.

Las matrículas son `26-0101` a `26-0124`; ninguna choca con las de `seed_demo.sql`.
Para borrar lo importado, usa `limpiar-demo.sql` (y las cuentas en Authentication → Users).
