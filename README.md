# L4D2 Restart Server

Plugin de SourceMod para coordinar reinicios de Left 4 Dead 2. Si un jugador
se conecta durante los cinco segundos de gracia, se cancela el reinicio
automático. Al confirmar el cierre, los plugins pueden solicitar tiempo para
terminar escrituras pendientes.

## Requisitos del servidor

- Servidor dedicado de Left 4 Dead 2 con [Metamod:Source](https://www.metamodsource.net/)
  y [SourceMod](https://www.sourcemod.net/). El plugin se compila con SourceMod
  1.12.0.7255.
- **[Left 4 DHooks](https://github.com/SilvDev/Left4DHooks)** con su gamedata
  para L4D2. Desde la versión 2.14 es obligatorio cargar `left4dhooks.smx`
  aunque desactives la liberación de reservas con `sm_restartsv_unreserve 0`.
- **Regex**, **SDKHooks** y **SDKTools**, extensiones incluidas en SourceMod.
  El plugin usa Regex para identificar Accelerator.
- **[SteamWorks de AoC-Gamers](https://github.com/AoC-Gamers/SteamWorks)**,
  extensión requerida para recibir las solicitudes de reinicio de Steam.
  Instala el paquete de [Latest](https://github.com/AoC-Gamers/SteamWorks/releases/tag/channel/latest)
  o [Develop](https://github.com/AoC-Gamers/SteamWorks/releases/tag/channel/develop)
  correspondiente al servidor. Sigue la [guía de SteamWorks](https://github.com/AoC-Gamers/SteamWorks/blob/main/docs/installation/README.md).
  El ZIP de Restart Server no incluye esta extensión.

Comprueba con `sm plugins list` que Left 4 DHooks esté activo y con `sm exts list` que las extensiones estén cargadas.
El SDK
de Steamworks solo se necesita si compilas la propia extensión SteamWorks.

### Integraciones opcionales

| Componente | Función |
| --- | --- |
| L4D2 ChangeLevel | Recarga el mapa tras liberar la reserva. Si falta, se usa `ForceChangeLevel`. |
| Confogl | Permite evaluar un reinicio al terminar el modo competitivo. |
| L4D2 Hibernation Manager | Permite aplazar la hibernación durante operaciones pendientes. Sin la extensión, el plugin mantiene el servidor despierto. |
| Accelerator | Si está cargado, el plugin puede descargarlo antes de la parada. |

## Instalación

1. Con el servidor detenido, instala los requisitos y descarga el ZIP de
   [Latest](https://github.com/AoC-Gamers/L4D2-Restart-Server/releases/tag/channel/latest)
   o [Develop](https://github.com/AoC-Gamers/L4D2-Restart-Server/releases/tag/channel/develop).
2. Copia el árbol `addons/` sobre `left4dead2/`. Conserva una única copia de
   `addons/sourcemod/plugins/custom/l4d2_restart_sv.smx`.
3. Arranca el servidor en una ventana de mantenimiento. Comprueba la carga con
   `sm plugins list` y revisa `cfg/sourcemod/l4d2_restart_sv.cfg`. Si usas un
   gestor de modos, protege el plugin durante los cambios de perfil.

**Precaución.** Descargar el plugin en un servidor vacío puede iniciar un
reinicio. La señal predeterminada es `_restart`. Comprueba que el supervisor
pueda volver a iniciar el proceso.

## Configuración y API

| ConVar | Valor inicial | Efecto |
| --- | --- | --- |
| `sm_restartsv_enable` | 1 | Activa la gestión de reinicios. |
| `sm_restartsv_delay` | 5 | Segundos de gracia. |
| `sm_restartsv_max_wait` | 15 | Plazo total compartido, incluida la gracia. |
| `sm_restartsv_pluginend` | 1 | Evalúa el reinicio al descargar el plugin. |
| `sm_restartsv_unreserve` | 1 | Libera la reserva si el servidor sigue vacío. |
| `sm_restartsv_unreserve_reload` | 1 | Recarga el mapa tras liberar la reserva si no hay cierre pendiente. |

La API se encuentra en `addons/sourcemod/scripting/include/l4d2_restart_sv.inc`.
El comando de administración `sm_restartsv_changing` muestra la espera por cambio
de mapa.

## Compilación desde fuentes

En Linux x86-64 con Python 3.12, GNU Make y un compilador C++17 para las
pruebas, ejecuta
`make deps-smx && make build-smx && make release`.

[Documentación técnica](https://github.com/AoC-Gamers/L4D2-Restart-Server/tree/develop/docs)
· [Licencia](LICENSE) · [Avisos](NOTICES.md)
