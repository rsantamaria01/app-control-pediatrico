# Nombres naturales para la demo — diseño breve

**Intención:** Raul quiere juzgar la interfaz con personas inventadas cuyos nombres parezcan reales; etiquetas como «Contacto Ficticio» y «Solicitud Ficticia» impiden ver cómo se leerá la app.

**Enfoques:** (1) editar solo la base actual: visible hoy pero el siguiente seed restauraría etiquetas; (2) editar solo el seed: futuras instalaciones bien, preview actual igual; (3) actualizar ambos de forma idempotente y acotada por IDs conocidos. Se elige (3), aprobado por Raul al pedir cambiar todos los nombres visibles de la demo.

**Alcance:** ocho niños, cuatro cuentas de demo, nombres duplicados de citas y solicitudes públicas, contacto mostrado y nombre de la clínica de demo. Mantener coherentes apellidos por familia. No cambiar nombres de usuarios ajenos al seed ni nombres de campos, diagnósticos, hechos clínicos, identificadores, roles, relaciones familiares o correos `.invalid`; preservar las marcas de ficción de registros clínicos y la marca «Demo» de la clínica. Incluye los dos pacientes legados y sus duplicados visibles si están presentes, sin inventar vínculos nuevos.

**Seguridad:** operar exclusivamente sobre la base preview con sus guardas existentes; aceptar para cada campo solo el valor anterior del seed o el nuevo, y no sobreescribir un valor editado por terceros. No usar `--reset`, no recrear bases ni cuentas. Repetir el seed deja los mismos nombres y contraseñas. Probar en una base desechable creada en el trabajo antes de actualizar la preview, y verificar allí y en preview las relaciones y los nombres finales.
