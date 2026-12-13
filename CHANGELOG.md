# Changelog

## [Unreleased]

### Desarrollo

- La compilación usa el include oficial de L4D2 Hibernation Manager en lugar
  de las declaraciones locales. La extensión sigue siendo opcional.

## [2.14] - 2026-12-13

### Cambiado

- **Left 4 DHooks es obligatorio.** Instala el plugin y su gamedata para L4D2
  antes de actualizar, incluso si la liberación de reservas está desactivada.
- El ZIP instala `l4d2_restart_sv.smx` en `addons/sourcemod/plugins/`.
  Si actualizas manualmente desde `plugins/custom/`, evita duplicar el SMX
  y actualiza las rutas de carga y protección.

## [2.13] - 2026-12-13

### Añadido

- Primera distribución independiente de Restart Server con su fuente y API
  pública. Conserva la configuración de la versión integrada en Competitive.
