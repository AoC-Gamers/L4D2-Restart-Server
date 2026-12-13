# L4D2 Restart Server

Lee README.md y docs/README.md. Usa el Makefile raíz. Mantén sincronizados el
plugin, su API, las pruebas y scripts/package/package-map.json. Conserva la
ruta `addons/sourcemod/plugins/` y los identificadores de la API. Los instaladores
pueden adaptar el destino en sus hooks. Evita incluir dependencias externas
en el ZIP. Verifica el contrato de cierre con make build-smx y make release.
Distingue las pruebas con adaptadores de la validación en SRCDS. La descarga
del plugin puede detener el servidor. Requiere autorización para operar
servidores, actualizar dependencias o publicar cambios.
