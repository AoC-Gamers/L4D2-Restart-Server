# Compilación y distribución

Usa Linux x86-64, Python 3.12, GNU Make y un compilador C++17 para las pruebas.

```sh
make deps-smx
make build-smx
make release
make validate-artifact
```

El SDK y los includes se guardan en `deps/`. El build ejecuta las pruebas y
compila con avisos como errores. El recibo de `.build/smx/` vincula el SMX con
sus fuentes, el mapa y el lock. Para cambiar el intérprete usa `PYTHON=python3`.
La selección local `SOURCEMOD_VERSION=1.12` debe coincidir con el lock.

`make package-smx` reconstruye el árbol en `.build/package-smx/`.
`make release` incluye ese paso y valida el contenido del ZIP en
`dist/release/l4d2-restart-server-local.zip`. Se puede cambiar el sufijo con
`CHANNEL=develop`. El SMX es independiente del sistema operativo del compilador.
`make clean` retira .build y dist, conservando las descargas.

## GitHub Actions

La organización configura SOURCEMOD_VERSION. El primer job verifica la serie
antes de restaurar la caché. El segundo verifica los archivos recibidos, ejecuta
pruebas y compila. El tercero descarga el árbol compilado y genera el instalador.
Las PR y ejecuciones manuales terminan ahí, con el SHA corto como sufijo.

Solo el último job de un push puede escribir releases. develop actualiza
`channel/develop` (prerelease), main actualiza `channel/latest` y los tags
`vX.Y.Z` generan una release versionada. El ZIP usa el canal o la versión
sin la v. En una actualización de canal, sustituir el ZIP, mover el tag y
actualizar las notas son operaciones separadas. Comprueba los tres si falla
una publicación.
