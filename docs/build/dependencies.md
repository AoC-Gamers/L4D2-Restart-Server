# Dependencias de Restart Server 2.14

Las versiones de referencia corresponden a los proveedores de las interfaces.
El [lock de compilación](../../scripts/deps/dependencies.lock.json) conserva las
revisiones exactas y los SHA-256 de las descargas. El ZIP de Restart Server
no incluye estas dependencias.

## Requisitos del servidor

| Componente | Versión de referencia | Uso |
| --- | --- | --- |
| [SourceMod](https://github.com/alliedmodders/sourcemod) | 1.12.0.7255 | Compilación con `spcomp64` y ejecución con Regex, SDKHooks y SDKTools. |
| [SteamWorks](https://github.com/AoC-Gamers/SteamWorks) | 1.2.4 | Recibe las solicitudes de reinicio de Steam. |
| [Left 4 DHooks](https://github.com/SilvDev/Left4DHooks) | 1.166 | Consulta y libera las reservas de lobby. Se requiere para cargar Restart Server. |

## Integraciones opcionales

| Componente | Versión de referencia | Uso |
| --- | --- | --- |
| [Confogl](https://github.com/SirPlease/L4D2-Competitive-Rework) | 2.5.0 | Permite evaluar un reinicio al terminar el modo competitivo. |
| [L4D2 ChangeLevel](https://github.com/LuxLuma/Left-4-fix) | 1.2.1 | Recarga el mapa tras liberar la reserva. Si falta, se usa `ForceChangeLevel`. |
| [L4D2 Hibernation Manager](https://github.com/AoC-Gamers/L4D2-Hibernation-Manager) | 0.1.0 | Consulta el estado de hibernación y permite aplazarla. |
| [Accelerator](https://github.com/asherkin/accelerator) | Sin versión fijada | Restart Server puede descargar la extensión antes del cierre. |

## Procedencia de las interfaces

- [L4D2 Competitive Rework](https://github.com/SirPlease/L4D2-Competitive-Rework)
  proporciona los includes de Left 4 DHooks y Confogl.
- [L4D2 Mission Manager](https://github.com/AoC-Gamers/L4D2-Mission-Manager)
  2.0.0 proporciona una copia de `l4d2_changelevel.inc` de LuxLuma.
- `make deps-smx` descarga el [include oficial de L4D2 Hibernation Manager](https://github.com/AoC-Gamers/L4D2-Hibernation-Manager/blob/main/addons/sourcemod/scripting/include/l4d2_hibernation.inc)
  desde `main` a `deps/include/`. El lock registra el commit verificado y
  el SHA-256 autorizado. Si el contenido cambia, la descarga se rechaza
  hasta actualizar el lock. La extensión sigue siendo opcional en el servidor.
- Accelerator se detecta en ejecución sin un include.

Las versiones mínimas compatibles no se han verificado. Al actualizar una
interfaz, revisa los [avisos](../../NOTICES.md), contrasta los hashes con el
proveedor, actualiza el lock y repite la [compilación](README.md) con caché nueva.
