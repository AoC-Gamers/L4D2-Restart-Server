# L4D2 Restart Server

Plugin de SourceMod para coordinar reinicios de Left 4 Dead 2. Si un jugador
se conecta durante los cinco segundos de gracia, se cancela el reinicio
automático. Al confirmar el cierre, los plugins pueden solicitar tiempo para
terminar escrituras pendientes.

## Instalación

1. Prepara SourceMod con Regex y SteamWorks. Descarga el ZIP de
   [Develop](https://github.com/AoC-Gamers/L4D2-Restart-Server/releases/tag/channel/develop).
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
| `sm_restartsv_unreserve` | 1 | Con Left 4 DHooks, libera la reserva si sigue vacía. |
| `sm_restartsv_unreserve_reload` | 1 | Recarga el mapa tras liberar la reserva si no hay cierre pendiente. |

La API se encuentra en `addons/sourcemod/scripting/include/l4d2_restart_sv.inc`.
El comando de administración `sm_restartsv_changing` muestra la espera por cambio
de mapa. Para compilar en Linux con Python 3.12, GNU Make y C++17, ejecuta
`make deps-smx && make build-smx && make release`.

[Documentación técnica](https://github.com/AoC-Gamers/L4D2-Restart-Server/tree/develop/docs)
· [Licencia](LICENSE) · [Avisos](NOTICES.md)
