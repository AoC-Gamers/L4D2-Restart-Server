# Dependencias de Restart Server 2.14

[El lock](../../scripts/deps/dependencies.lock.json) registra las URL, revisiones
y SHA-256 de cada descarga. Todos los proveedores son externos al instalador.

| Componente | Selección de compilación | Uso en el servidor |
| --- | --- | --- |
| SourceMod | AlliedModders 1.12.0.7255, spcomp64 | SourceMod, Regex, SDKHooks y SDKTools |
| SteamWorks | AoC-Gamers/SteamWorks, 6a427c8 | Extensión requerida por su include, aviso de actualización |
| Left 4 DHooks | SirPlease/L4D2-Competitive-Rework, f8df6a1 | Obligatorio para cargar el plugin y gestionar reservas |
| Confogl | SirPlease/L4D2-Competitive-Rework, f8df6a1 | Opcional para el fin de modo |
| ChangeLevel | AoC-Gamers/L4D2-Mission-Manager, a3b4e92 | Opcional, con ForceChangeLevel como alternativa |
| L4D2 Hibernation Manager | Declaraciones mínimas locales de la API opcional | Consulta de estado y veto |
| Accelerator | Sin include | Si está cargado, puede descargarse antes del cierre |

Las revisiones identifican las interfaces de compilación. Las versiones mínimas
de ejecución no se han verificado. Para actualizar una interfaz, contrasta
procedencia, avisos y hashes con su proveedor, cambia el lock y vuelve a ejecutar
las fases de Make con caché nueva. Conserva la compatibilidad de las firmas
del proveedor de hibernación. Consulta NOTICES.md para las atribuciones.
