<p align="center"><img src="assets/banner.jpg" alt="eFootball Region Lock - Play on servers close to you" width="100%"></p>

<p align="center"><img src="assets/logo.jpg" alt="eFootball Region Lock logo" width="140"></p>

<h1 align="center">eFootball Region Lock</h1>

<p align="center">
  <b>Bloquea los servidores de partido de eFootball que están lejos de ti, para que tus partidos online se jueguen en los servidores más cercanos.</b><br>
  Funciona en cualquier país: mide tu propio ping y decide por ti.
</p>

<p align="center">
  <img alt="Windows 10/11" src="https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white">
  <img alt="PowerShell 5.1+" src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?logo=powershell&logoColor=white">
  <img alt="Steam y app de Xbox" src="https://img.shields.io/badge/Steam%20%7C%20app%20de%20Xbox-compatible-2ea44f">
  <img alt="Licencia MIT" src="https://img.shields.io/badge/licencia-MIT-blue">
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Español</b>
</p>

<p align="center">
  Powered by <a href="https://www.instagram.com/mrstalex/"><b>@mrstalex</b></a>
</p>

> [!NOTE]
> Herramienta de la comunidad, no oficial. Sin relación con Konami. Úsala bajo tu propia responsabilidad.

## Contenido

- [Por qué existe este proyecto](#por-qué-existe-este-proyecto)
- [El problema](#el-problema)
- [Cómo funciona](#cómo-funciona)
- [Tutorial paso a paso](#tutorial-paso-a-paso)
- [Qué esperar](#qué-esperar)
- [Herramientas de partido](#herramientas-de-partido)
- [¿Es seguro?](#es-seguro)
- [Qué nunca se bloquea](#qué-nunca-se-bloquea)
- [Línea de comandos](#línea-de-comandos)
- [Limitaciones conocidas](#limitaciones-conocidas)
- [Estructura del proyecto](#estructura-del-proyecto)
- [Desinstalar](#desinstalar)
- [Preguntas frecuentes](#preguntas-frecuentes)

## Por qué existe este proyecto

Juego eFootball desde **Lima, Perú**. Sudamérica tiene pocas regiones de servidores, y los partidos a menudo terminaban jugándose lejos de casa.

Para entender qué pasaba, usé el Monitor de recursos de Windows y revisé a qué servidor se conectaba el juego en cada partido. Los resultados lo dejaron claro:

- Tres partidos se jugaron en **Santiago de Chile** (~55 ms). Dos fueron bien. Uno fue muy malo, y como el servidor era el mismo, el problema era la conexión del rival.
- Un partido se jugó en **Estados Unidos**, a **139 ms**. Con solo 2 barras de conexión, el partido era prácticamente injugable, mientras mi rival seguramente jugaba con una fracción de ese retraso.

Descubrí que los servidores de partido de eFootball funcionan en **Google Cloud y Amazon Web Services**, y que ambas empresas publican los rangos de IP oficiales de cada región. Primero bloqueé a mano los servidores lejanos en el Firewall de Windows y comprobé que el juego seguía funcionando con normalidad. Después lo convertí en esta herramienta, para que cualquier jugador, en cualquier país, pueda hacer lo mismo en un clic: mide **su propio** ping y decide qué servidores son cercanos para él.

— [@mrstalex](https://www.instagram.com/mrstalex/)

## El problema

eFootball elige un servidor de partido para ti y tu rival. A veces ese servidor está en otro continente. Tú juegas con 150 ms de retraso y tu rival con 10 ms, y el partido se siente pesado y lento.

Los servidores de partido de eFootball funcionan en **Google Cloud** y **Amazon Web Services**. Ambas empresas publican los rangos de IP oficiales de cada región, así que las regiones lejanas se pueden bloquear con precisión, sin adivinar.

## Cómo funciona

```text
1. Busca el juego          detecta Steam y la app de Xbox (Microsoft Store) automáticamente
2. Descarga las listas     listas oficiales de IP de Google y Amazon
3. Mide la latencia        a cada región de Google Cloud y AWS (unas 85) y a cada Local Zone de Amazon
                           como Lima (unas 75), 5 muestras cada una, varias a la vez: menos de un minuto
4. Mantiene las cercanas   p. ej. todo lo que esté por debajo de 100 ms, hasta 4 regiones
5. Bloquea el resto        Firewall de Windows, SOLO para eFootball, UDP y TCP de salida
```

Las reglas afectan **solo** a eFootball y **solo** a su tráfico de salida hacia los servidores lejanos, tanto UDP como TCP (desde la v2.0.1: cuando UDP está bloqueado, el juego cambia a TCP y juega el partido ahí de todos modos). El login, los menús y la tienda siguen funcionando, y el resto de programas de tu PC (navegador, Discord, Zoom, Steam...) no se tocan.

Cómo se mide la latencia:

| Nube | Método |
|---|---|
| Google Cloud | Tiempo de conexión TCP al servidor regional oficial de Google, `storage.<región>.rep.googleapis.com` (o `compute.<región>...` donde no hay storage), que se atiende dentro de cada región |
| Amazon Web Services | Tiempo de conexión TCP al servidor oficial de cada región, `ec2.<región>.amazonaws.com` |
| Amazon Local Zones (ej. Lima `us-east-1-lim-1`) | No tienen un punto de prueba público, así que la herramienta hace ping a la vez a varias direcciones de los rangos oficiales de la zona y mide la que responde más rápido. Si ninguna responde, la zona queda abierta |

Cada región se mide **5 veces**. La herramienta usa la **mediana** como latencia estimada y muestra el **jitter** (cuánto varían las muestras) como nivel de estabilidad: Alta, Media o Baja.

Estos valores son una **estimación por región**: miden un punto de prueba dentro de cada región de la nube, no el servidor exacto de un partido futuro (la dirección del servidor cambia en cada partido). Los servidores de partido funcionan dentro de esas mismas regiones, así que la estimación es cercana: en las pruebas del autor, Santiago dio 31-34 ms con este método y 32-34 ms con un ping normal.

Para medir solo se contacta con servidores oficiales de Google y Amazon. Antes de usar las listas de IP, la herramienta comprueba que estén completas y que cada rango de IP esté bien formado. Si algo falla, no se cambia nada.

Listas oficiales de IP:
[Google Cloud](https://www.gstatic.com/ipranges/cloud.json) ·
[Amazon Web Services](https://ip-ranges.amazonaws.com/ip-ranges.json)

## Tutorial paso a paso

No necesitas saber programar. Tarda unos 3 minutos.

> [!WARNING]
> No apliques ni quites las reglas durante un partido. Cierra el juego o quédate en los menús.

### 1. Descargar

Entra en la **[última versión](https://github.com/Stalex07/efootball-region-lock/releases/latest)** y descarga el archivo `.zip` que aparece en **Assets**. Descomprímelo en cualquier carpeta (por ejemplo, el Escritorio), con todos sus archivos juntos: el programa no funciona sin la carpeta `src`.

Opcional: comprueba que el ZIP es el original. Abre PowerShell en tu carpeta de Descargas y ejecuta:

```powershell
Get-FileHash .\eFootball-Region-Lock-v2.1.0.zip -Algorithm SHA256
```

El resultado tiene que coincidir con el **SHA-256** que aparece en las notas de la versión.

### 2. Abrir la ventana

Haz doble clic en **`Run.bat`**. Windows te pide permiso de administrador: pulsa **Sí**. Se abre la ventana de eFootball Region Lock:

<p align="center"><img src="assets/window.png" alt="Ventana de eFootball Region Lock" width="100%"></p>

> Si Windows muestra "Windows protegió su PC", es porque el archivo no tiene firma digital y se descargó de internet. Continúa (**Más información** → **Ejecutar de todas formas**) solo si lo descargaste desde la página de Releases de este repositorio, idealmente después de comprobar su SHA-256. También puedes abrir los archivos `.ps1` y `.psm1` con el Bloc de notas y leer cada línea antes.

Arriba a la derecha siempre ves si hay reglas activas en este momento.

### 3. Medir los servidores

Pulsa **1. Medir servidores**. La herramienta encuentra tu juego, mide la latencia a unas 85 regiones de servidores y 75 Local Zones de Amazon (menos de un minuto, con barra de progreso) y llena la lista, de más cercano a más lejano. **Todavía no cambia nada.** La medición se guarda en tu PC: si vuelves a abrir la ventana en menos de 24 horas, la lista aparece al instante y puedes aplicar sin volver a medir.

- **Marcado** (verde) = el juego puede usar ese servidor. **Sin marcar** (gris) = se bloqueará.
- La elección automática mantiene los servidores por debajo del **Ping máximo** (100 ms), como máximo **Máx. servidores** (4), más las Local Zones de Amazon cercanas, como Lima. Cambia esos dos números y las marcas se actualizan al instante.
- También puedes marcar o desmarcar cualquier servidor a mano. **Elección automática** vuelve a poner las marcas sugeridas.
- Los servidores con **Siempre abierta** (servicios del juego, servidores que no responden) no se pueden bloquear.
- **Ping en vivo** (abajo a la derecha) vuelve a medir cada 2,5 segundos los servidores por debajo de tu ping máximo y muestra el valor en azul. Cada valor es una sola muestra real, así que es normal que salte un poco; si un servidor no contesta, pone **sin resp.** Solo se muestra: no cambia las marcas ni lo que hace Aplicar. Se apaga solo al medir, aplicar, cambiar de pestaña o minimizar la ventana. Déjalo apagado mientras juegas.

### 4. Aplicar

Pulsa **2. Aplicar**. La ventana te muestra los servidores que quedan permitidos y pide confirmación. Cuando diga **Listo**, los servidores lejanos quedan bloqueados. Si vuelves a aplicar más adelante, se reemplazan las reglas anteriores.

### 5. Jugar y comprobar

Juega unos partidos. Durante un partido puedes abrir la pestaña **Partido actual** (mira las [herramientas de partido](#herramientas-de-partido)) para ver en qué servidor te tocó y qué tan buena es la conexión.

Si te salen errores de conexión o tarda mucho más de lo normal en emparejar, pulsa **Quitar reglas**. Todo vuelve a la normalidad al instante.

> [!TIP]
> ¿Prefieres el menú de texto clásico? Haz doble clic en **`Run-Console.bat`**. Tiene las mismas opciones de siempre (simular, aplicar, ajustes personalizados, elegir a mano, herramientas de partido, historial, estado, quitar).

## Qué esperar

> [!IMPORTANT]
> **Juega con conexión por cable (Ethernet).** Es la mejora más grande que puedes hacer: el Wi-Fi añade picos de retraso y pérdida de paquetes que ninguna herramienta puede arreglar.

**Lo que hace la herramienta:** todas las regiones de servidores de Google Cloud y Amazon que superan tu límite de latencia quedan bloqueadas para eFootball (salvo las pocas que aparecen en [Qué nunca se bloquea](#qué-nunca-se-bloquea)). Los partidos ya no se pueden jugar en esas regiones bloqueadas, aunque tu rival esté lejos.

**Lo que no puede controlar:** quién es tu rival, qué tan buena es su conexión, los partidos peer-to-peer y cualquier servidor que Konami use fuera de las regiones de las listas oficiales (ver [Limitaciones conocidas](#limitaciones-conocidas)).

**Por eso, si un partido sigue con lag o se desconecta** estando tú por cable, sin nadie en casa descargando o viendo streaming, y en un servidor cercano, **la causa más común es la conexión de tu rival** (Wi-Fi malo, descargas en su red, mala señal). Con menos frecuencia, puede ser un problema de ruta de tu proveedor de internet o un servidor saturado.

Revisa tu lado antes de culpar al rival:

- [ ] Conectado por cable Ethernet, no por Wi-Fi
- [ ] Sin descargas, actualizaciones ni streaming de video en tu red mientras juegas
- [ ] Navegador y launchers cerrados o sin actividad

## Herramientas de partido

Están en las pestañas **Partido actual** e **Historial** de la ventana (opciones 5, 6 y 7 de `Run-Console.bat`). Úsalas **mientras se juega un partido** (no en los menús): sal del juego con Alt+Tab, pulsa el botón y vuelve.

| Botón | Qué muestra |
|---|---|
| **Revisar partido actual** | En qué servidor se juega el partido: nube (Google o Amazon), región y ciudad, más **ping, jitter, pérdida de paquetes** y una calificación de calidad. Si la dirección no está en las listas de Google ni de Amazon, te avisa de que el partido probablemente es **peer-to-peer** (directo con el otro jugador). |
| **Monitor en vivo** | Encuentra el servidor del partido y actualiza la tarjeta cada segundo con ping, jitter, pérdida y calidad. Pulsa **Detener monitor** cuando termines. |
| Pestaña **Historial** | Cada revisión y cada sesión del monitor se guardan en tu PC, para que con el tiempo veas qué servidores te dan mejores partidos. |

Ejemplo:

```text
  Partido actual
  ----------------------------------------
  Tipo       : Servidor de juego
  Nube       : Google Cloud
  Region     : southamerica-west1 (Santiago)
  Ping       : 33 ms   Jitter: 1 ms   Perdida: 0%
  Calidad    : Buena
```

Cómo encuentra el partido: le pregunta a Windows qué puertos de red tiene abiertos eFootball, y usa **pktmon**, el monitor de paquetes que viene con Windows, para mirar unos segundos de **cabeceras de paquetes** en esos puertos. El partido es la dirección con tráfico constante en ambos sentidos. Después busca esa dirección en las listas oficiales de Google y Amazon, y le hace un `ping` normal para medir la conexión.

El historial se guarda en `%LOCALAPPDATA%\eFootball Region Lock\match-history.csv`. Guarda la fecha, la región del servidor, el ping, el jitter, la pérdida y la calidad. **Nunca guarda la IP de tu rival.**

## ¿Es seguro?

**Nunca toca el juego.** Todas las opciones usan solo herramientas normales de Windows:

| Opción | Qué hace en realidad | ¿Toca el juego? |
|---|---|---|
| Simular / Aplicar / Elegir a mano | Mide la latencia a puntos públicos de la nube y añade reglas normales del **Firewall de Windows** | No |
| Revisar partido actual | Usa **pktmon** (viene con Windows) para leer una **copia** de las cabeceras de los paquetes: qué dirección habla con cuál. Nunca el contenido | No |
| Monitor en vivo | Hace un **ping** normal, igual que escribir `ping` en CMD | No |
| Historial de partidos | Escribe un archivo de texto (CSV) en tu PC | No |

**Lo que nunca hace:**

- Nunca abre, lee ni cambia los **archivos del juego**.
- Nunca lee ni escribe la **memoria** del juego (que es lo que buscan los sistemas anticheat).
- Nunca **inyecta** nada en el juego.
- Nunca **cambia, retrasa ni bloquea** paquetes del partido. Las herramientas de partido solo observan.
- Nunca envía tus datos a ningún sitio. El único tráfico de red es la descarga de las listas oficiales de IP, las mediciones de latencia y los pings.

**¿Me pueden banear?** Los sistemas anticheat buscan programas que se meten **dentro** del juego: leen su memoria, inyectan código o alteran lo que envía. Esta herramienta no hace nada de eso. Funciona como el Monitor de recursos o un `ping`. El riesgo es muy bajo, pero nadie puede prometer un 0%: Konami no publica qué revisa su anticheat, y sus términos ni permiten ni prohíben estas herramientas de forma explícita.

## Qué nunca se bloquea

| Qué | Por qué |
|---|---|
| Amazon `ap-northeast-1` (Tokio), `us-west-2` (Oregón), `eu-west-1` (Irlanda) | El juego se comunicó con estas regiones en todos los partidos de las pruebas del autor (login, emparejamiento, servicios del juego). Se dejan abiertas para que el juego siga funcionando. Konami podría cambiarlo en el futuro |
| Direcciones Amazon Global Accelerator (`166.117.x.x`) | Son direcciones anycast/edge: no se puede medir dónde están de verdad |
| Amazon Local Zones más cercanas que tu región permitida más lejana (ej. `us-east-1-lim-1` Lima) | Desde la v1.4.0 se miden haciendo ping a servidores de la zona. Las cercanas se mantienen además de las regiones (no gastan MaxServers); las lejanas se bloquean |
| Servicios "global" de Google | No están en un país concreto |
| Cualquier región que no se haya podido medir | Por seguridad |
| Al menos las 2 regiones más cercanas | Para que siempre puedas encontrar partido, aunque vivas lejos de todos los servidores |

## Línea de comandos

Ejecútalos en PowerShell **como administrador**, dentro de la carpeta de la herramienta. `DryRun`, `Status` y `History` también funcionan sin permisos de administrador.

```powershell
# Simulación: mide y muestra, no cambia nada
.\eFootball-RegionLock.ps1 -Mode DryRun

# Aplicar: regiones con menos de 80 ms, máximo 3
.\eFootball-RegionLock.ps1 -MaxPing 80 -MaxServers 3

# Elegir las regiones a mano
.\eFootball-RegionLock.ps1 -Mode Pick

# Durante un partido: revisar el servidor o monitorearlo en vivo
.\eFootball-RegionLock.ps1 -Mode Match
.\eFootball-RegionLock.ps1 -Mode Monitor

# Partidos guardados
.\eFootball-RegionLock.ps1 -Mode History

# No bloquear nunca una región concreta
.\eFootball-RegionLock.ps1 -AlwaysAllow southamerica-east1

# Juego instalado en otra ruta
.\eFootball-RegionLock.ps1 -GamePath "D:\Juegos\eFootball\eFootball\Binaries\Win64\eFootball.exe"

# Ver o quitar las reglas
.\eFootball-RegionLock.ps1 -Mode Status
.\eFootball-RegionLock.ps1 -Mode Remove
```

| Parámetro | Por defecto | Qué hace |
|---|---|---|
| `-Mode` | `Apply` | `Apply`, `DryRun`, `Pick`, `Match`, `Monitor`, `History`, `Remove` o `Status` |
| `-MaxPing` | `100` | Latencia estimada máxima (ms) que puede tener una región para seguir permitida |
| `-MaxServers` | `4` | Mantener como máximo estas regiones. `0` = sin límite |
| `-MinServers` | `2` | Mantener siempre al menos estas regiones |
| `-AlwaysAllow` | ninguna | Códigos de región que nunca se bloquean |
| `-GamePath` | automático | Ruta(s) a `eFootball.exe` |
| `-Lang` | `auto` | Idioma: `auto`, `en` o `es` |
| `-AskSettings` | no | Pedir `-MaxPing` y `-MaxServers` en pantalla (solo números enteros) |
| `-CaptureSeconds` | `6` | Revisar / Monitor: segundos de cabeceras de tráfico a observar (3-30) |
| `-Yes` | no | No pedir confirmación |

## Limitaciones conocidas

- **La latencia es una estimación por región**, no el ping exacto de un partido. Un servidor de partido concreto puede ir unos ms más rápido o más lento que el punto de su región, así que deja algo de margen en `-MaxPing`.
- **Los partidos peer-to-peer no se controlan.** Algunos partidos (por ejemplo, los amistosos) pueden conectar a los jugadores directamente en vez de a través de un servidor en la nube.
- **Solo cubre servidores que estén en las listas oficiales de Google Cloud y AWS.** Si Konami usa otra infraestructura, no se bloquea.
- **No puede elegir ni arreglar a tu rival.** Si juega con mal Wi-Fi, el partido puede ir mal igual.
- **Puede tardar un poco más en encontrar partido**, porque se descartan rivales que necesitarían un servidor lejano. Si el juego no logra conectar, normalmente muestra un error antes de empezar y vuelve a buscar.
- **IPv6:** también se bloquean los rangos IPv6, pero todavía no se ha probado en una conexión real solo IPv6.
- **La versión de Microsoft Store / app de Xbox es experimental.** La herramienta busca el juego en las carpetas `XboxGames` y además crea una regla ligada al paquete de la Store. Se agradecen los comentarios.
- **Vuelve a ejecutarlo cada pocas semanas.** Google y Amazon agregan rangos de IP nuevos. Aplicar otra vez reemplaza las reglas anteriores.
- **Herramientas de partido:** necesitan Windows 10 versión 2004 o superior y permisos de administrador. Algunos servidores de partido ignoran el ping (por ejemplo, en la Local Zone de Lima): entonces se hace ping a otro servidor de la misma zona y el ping se muestra como "estimado". Solo si ningún servidor de ahí responde sale "sin respuesta". Las direcciones edge de Amazon (`166.117.x.x`) son anycast, así que no se puede mostrar su ciudad exacta. "Peer-to-peer" significa que la dirección no está en las listas de Google ni de Amazon: normalmente es el otro jugador, pero podría ser otro proveedor. Solo observan tráfico IPv4.
- Konami no explica cómo elige los servidores, y sus términos ni permiten ni prohíben reglas de firewall en tu propio PC.

## Estructura del proyecto

El código está organizado en capas. Cada capa solo usa las de abajo, nunca al revés, y la consola y la ventana solo muestran cosas y llaman a las capas.

```text
Run.bat                         abre la ventana
Run-Console.bat                 abre el menú de texto
eFootball-RegionLock.ps1        entrada de la consola: lee los parámetros e inicia el modo
eFootball-RegionLock-GUI.ps1    entrada de la ventana
src/
  UI/Console.psm1               versión de texto
  UI/Window.psm1, UI/Window/    ventana, un archivo por pestaña
  LivePing.psm1                 ping en vivo de la ventana, ronda tras ronda
  Match.psm1                    qué servidor usa un partido, monitor en vivo, historial
  Firewall.psm1                 las reglas y qué rangos de IP bloquean
  Game.psm1                     dónde está instalado eFootball
  Selection.psm1                qué servidores se mantienen y cuáles se bloquean
  Measurement.psm1              latencia a cada servidor
  Data.psm1                     listas oficiales de IP y nombres de regiones
  Localization.psm1             textos en inglés y español
  Core.psm1                     versión, ajustes por defecto y cálculos con IP
tests/                          pruebas automáticas (no hacen falta para usar el programa)
TODO.md                         errores conocidos
```

**Si haces tu propio ZIP, tiene que incluir la carpeta `src`.** Sin ella no arrancan ni la ventana ni la consola:

```powershell
git archive --format=zip --prefix=eFootball-Region-Lock/ -o eFootball-Region-Lock.zip HEAD LICENSE README.md README.es.md Run.bat Run-Console.bat eFootball-RegionLock.ps1 eFootball-RegionLock-GUI.ps1 src
```

Para correr las pruebas (nunca tocan el firewall ni la red):

```powershell
Install-Module Pester -Scope CurrentUser -MinimumVersion 5.5 -SkipPublisherCheck   # solo una vez
Import-Module Pester -MinimumVersion 5.5
Invoke-Pester .\tests
```

## Desinstalar

Abre `Run.bat` → **Quitar reglas** (o `Run-Console.bat` → **9. Quitar todo**), o ejecuta como administrador:

```powershell
Remove-NetFirewallRule -Group "eFootball Region Lock"
```

Todas las reglas están en el grupo de firewall `eFootball Region Lock`. El botón y la opción del menú solo borran las reglas que llevan el nombre y la descripción propios de la herramienta, así que nunca toca reglas creadas por otra persona.

Para borrar el historial de partidos, pulsa **Borrar historial** en la pestaña **Historial**. Para borrar todo lo que guarda la herramienta (historial y última medición), elimina la carpeta `%LOCALAPPDATA%\eFootball Region Lock`.

## Preguntas frecuentes

**¿Me pueden banear por esto?**
No toca los archivos del juego, ni su memoria, ni el contenido de su tráfico: solo usa el Firewall de Windows, pktmon y ping. El riesgo es muy bajo, pero los términos de Konami no mencionan estas herramientas de forma explícita. Mira [¿Es seguro?](#es-seguro) para más detalles.

**Igual me tocó un rival lejano.**
La herramienta no puede elegir a tu rival, solo qué servidores puede usar el partido. El juego puede emparejarte con alguien lejos y usar un servidor intermedio.

**¿Funciona con VPN?**
El ping se mide desde donde sale tu tráfico. Ejecútalo con la misma configuración de VPN con la que juegas.

## Licencia

[MIT](LICENSE)
