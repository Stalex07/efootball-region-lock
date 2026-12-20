# TODO

Errores encontrados durante el refactor por capas (v2.0.2 ya los tenía). El refactor los dejó como estaban a propósito, porque solo reorganizaba el código; se arreglan aparte y se marcan aquí.

## Importantes

- [x] **Un fallo del firewall puede pasar por éxito desde una consola abierta.** *(Arreglado.)* Al ejecutar `.\eFootball-RegionLock.ps1` desde un PowerShell ya abierto (la forma que indica el README), los cmdlets del firewall no ven el `$ErrorActionPreference = 'Stop'` del script. Si Windows rechaza una regla, `Install-ToolRules` no se entera: borra las reglas anteriores y dice "Listo". Con `Run.bat`, `Run-Console.bat` y la ventana no pasa. Arreglo: `-ErrorAction Stop` en `New-NetFirewallRule` (`src/Firewall.psm1`).
- [ ] **Los rangos bloqueados se cuentan dos veces.** La ventana y `-Mode Status` suman los rangos de las reglas UDP y los de las TCP, que son los mismos: muestran por ejemplo 8780 cuando son 4390. Está en `Get-RuleRangeCount` (`src/Firewall.psm1`).

## Menores

- [ ] **Un ping que no se puede enviar desordena la búsqueda de una Local Zone.** En `Find-PingableAddress` (`src/Measurement.psm1`), si `SendPingAsync` falla al momento para una dirección, las siguientes respuestas se atribuyen a la dirección equivocada.
- [ ] **`-AlwaysAllow a,b` se ignora en silencio con `powershell -File`.** Llega como un solo texto, `"a,b"`, que no coincide con ninguna región. Desde una consola de PowerShell funciona. Lo mismo con `-GamePath`, que al menos avisa.
- [ ] **Revisar un partido corta capturas ajenas.** `Invoke-PktmonCapture` (`src/Match.psm1`) ejecuta `pktmon stop` y `pktmon filter remove` al empezar, aunque otra herramienta estuviera capturando.
- [ ] **Textos que quedaron de antes de la ventana.** La consola dice "haz clic derecho en Run.bat" y "abre Run.bat y elige Quitar", y la ayuda de `-AskSettings` habla de "Run.bat option 3". El menú con esas opciones ahora es `Run-Console.bat`.
- [ ] **Unas 35 Local Zones responden unas veces sí y otras no.** En 8 mediciones seguidas, entre 22 y 31 zonas salieron "sin datos", y no siempre las mismas. Una zona lejana sin datos queda abierta en vez de bloqueada, así que el resultado cambia un poco en cada medición. Posible arreglo: reintentar las que no responden (`Measure-AwsZone`, `src/Measurement.psm1`).
- [ ] **"Quitar reglas" casi no se ve con la ventana al tamaño mínimo.** La barra de botones de la pestaña Servidores no cabe en 860 px: del botón solo asoman unos 10 px y no hay forma de desplazarse hasta él. Está en `Initialize-ServersPage` (`src/UI/Window/Servers.ps1`).
- [ ] **La primera fila se ve sin marcar al abrir la ventana.** Suele ser Lima: la casilla sale vacía aunque el servidor sí se usa y la columna Estado lo dice bien. Es solo el dibujo: la celda está en modo edición mientras se marca por código. Está en `Set-AutoChecks` (`src/UI/Window/Servers.ps1`).
