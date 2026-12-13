# Pruebas

`make test` extrae funciones del plugin y las ejecuta con adaptadores C++17
para verificar los vetos, los plazos por consumidor, la hibernación y las
reservas. No descarga dependencias. La compilación real se hace con
`make build-smx` después de `make deps-smx`.

En SRCDS queda comprobar la reconexión durante la gracia y el cierre, el
cambio de mapa y una segunda partida de lobby tras liberar la reserva.
