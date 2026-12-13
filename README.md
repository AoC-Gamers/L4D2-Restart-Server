# L4D2 Restart Server

Plugin de SourceMod para coordinar reinicios de servidores de Left 4 Dead 2.
Si un jugador se conecta durante el período de gracia, el reinicio automático
se cancela. Antes del cierre, otros plugins pueden solicitar tiempo para
terminar escrituras pendientes.

## Requisitos

- [Metamod:Source](https://www.metamodsource.net/) y [SourceMod](https://www.sourcemod.net/)
  con Regex, SDKHooks y SDKTools.
- [Left 4 DHooks](https://github.com/SilvDev/Left4DHooks) con la gamedata de L4D2.
- [SteamWorks de AoC-Gamers](https://github.com/AoC-Gamers/SteamWorks)
  ([Latest](https://github.com/AoC-Gamers/SteamWorks/releases/tag/channel/latest)
  · [Develop](https://github.com/AoC-Gamers/SteamWorks/releases/tag/channel/develop)).

Las integraciones con Confogl, L4D2 ChangeLevel, L4D2 Hibernation Manager y
Accelerator son opcionales.

## Instalación

Extrae el ZIP de [Latest](https://github.com/AoC-Gamers/L4D2-Restart-Server/releases/tag/channel/latest)
o [Develop](https://github.com/AoC-Gamers/L4D2-Restart-Server/releases/tag/channel/develop)
en `left4dead2/` con el servidor detenido.

- Plugin en `addons/sourcemod/plugins/l4d2_restart_sv.smx`.
- Configuración en `cfg/sourcemod/l4d2_restart_sv.cfg`.
- API en `addons/sourcemod/scripting/include/l4d2_restart_sv.inc`.

Si actualizas una instalación manual desde `plugins/custom/`, conserva una sola
copia del SMX y ajusta las referencias de carga y protección. Descargar el
plugin con el servidor vacío puede iniciar un reinicio.

## Compilación

Linux x86-64, Python 3.12, GNU Make y un compilador C++17 para las pruebas.

```sh
make deps-smx
make build-smx
make release
```

[Documentación técnica](https://github.com/AoC-Gamers/L4D2-Restart-Server/tree/main/docs)
· [Historial](https://github.com/AoC-Gamers/L4D2-Restart-Server/blob/main/CHANGELOG.md)
· [Licencia](LICENSE) · [Avisos](NOTICES.md)
