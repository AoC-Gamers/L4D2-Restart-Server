# Reinicio automático y preparación

`L4D2Restart_OnAutomaticRestartRequested` recibe el motivo y la señal de
parada una vez superadas las comprobaciones del proveedor. Los motivos son
el vencimiento del temporizador tras un cambio de mapa sin jugadores, la
salida del último humano, la descarga de Confogl, una solicitud de Steam
y la descarga de `l4d2_restart_sv`.

El forward consulta a todos sus suscriptores. Un `Plugin_Handled` o
`Plugin_Stop` rechaza ese intento antes de emitir `L4D2Restart_OnPrepare`.
El servidor puede evaluar otro intento cuando llegue el siguiente disparador.
Los comandos explícitos de parada entran directamente a la preparación.

En los intentos automáticos, una conexión humana durante `sm_restartsv_delay`
cancela el temporizador. Los bots pueden entrar. Al vencer la gracia el proveedor
revalida la ocupación y el estado del servidor y consulta el mismo veto con el motivo
y la señal originales. Un cambio de mapa cancela la gracia anterior. Una reserva
confirmada por un suscriptor durante la gracia puede vetar el intento por última
desconexión o por mapa vacío. Sólo si sigue autorizado entra al sellado y llama a
`L4D2Restart_OnPrepare` y `L4D2Restart_OnServerRestartScheduled`. Durante
el sellado, una nueva conexión humana recibe un mensaje para volver a intentar.

`sm_restartsv_max_wait` cuenta desde el inicio del intento. Con los valores
predeterminados de 5 y 15 segundos quedan hasta 10 segundos para sellar. Si la
gracia consume todo el plazo, el cierre se prepara sin esperas. Cada consumidor
libera su propia espera por ID. Por ejemplo, un consumidor
puede esperar a que terminen los envíos y escrituras locales pendientes. Un
comando explícito conserva su gracia desde la preparación. Un nuevo intento por
descarga del proveedor tiene plazo cero.

El arnés offline comprueba la cancelación, la ocupación al vencer la gracia,
el mensaje de reintento, los bots, el veto tardío, la transición de mapa, la
parada delegada al motor y la liberación por ID. En SRCDS
queda comprobar una reconexión en ambas fases, la continuidad de demo y chat
al cancelar, y su cierre al seguir el servidor vacío.

## Liberación de reservas de lobby

`sm_restartsv_unreserve 1` programa una comprobación tres segundos después de
que se desconecte el último humano. Para liberar la reserva, Left 4 DHooks debe
estar disponible, el servidor debe seguir vacío y la cookie debe coincidir con
la que reservó la partida. Una nueva conexión humana, un cambio de mapa o
desactivar la ConVar cancela la comprobación. El timeout del motor sigue
gestionando las reservas de lobbies a los que ningún humano llegó a conectarse.

`sm_restartsv_unreserve_reload 1` recarga el mapa actual después de confirmar
la liberación. Si ya hay una parada programada, esa parada tiene prioridad.
El temporizador de gracia del mapa recargado por la limpieza omite el
reinicio automático por quedar vacío. Los demás motivos de reinicio siguen
su política propia.

Ambas ConVars valen `1` por defecto. En instalaciones existentes, retira
`sm_restartsv_deletecookie` y `sm_restartsv_reloadmapcookie` del CFG de SourceMod
`cfg/sourcemod/l4d2_restart_sv.cfg`. Para liberar la cookie sin recargar el mapa,
configura `sm_restartsv_unreserve_reload 0` en ese archivo.

## Hibernación

Cuando SourceMod registra `l4d2_hibernation`, Restart SV permite que el motor
evalúe la hibernación y veta la entrada mediante `L4D2_OnHibernationEnter_Pre`
mientras haya un reinicio, una comprobación de reinicio pendiente o una
liberación de reserva en curso. Al preparar un reinicio, Restart SV consulta
`L4D2_Hibernation_IsHibernating()` y fuerza el despertar solo si el servidor
está dormido. Si la extensión se retira o no carga, Restart SV conserva la
política de mantener el servidor despierto.
