# Forja · fase 4

App de seguimiento de entrenamiento orientada a **ganar fuerza y masa muscular**.
Todos los datos se guardan en el móvil.

## Instalar en el móvil (sin ordenador)

Descarga desde el navegador del móvil:
https://github.com/Alvaro3238/forja/releases/latest/download/forja.apk

Ábrela y acepta "instalar apps de origen desconocido" para el navegador la
primera vez. Para actualizar, repite: se conservan tus datos. Cada cambio que se
sube a `main` compila y publica una versión nueva sola (GitHub Actions, con la
clave guardada en el secreto `KEYSTORE_BASE64`).

## Novedades de la fase 4: coach con IA y técnica con la cámara

- **Revisión de técnica** en tiempo real para 5 ejercicios: sentadilla (y
  goblet), flexiones, peso muerto rumano, curl (barra y martillo) y press de
  hombro (mancuernas y militar). Usa la detección de pose de ML Kit (33 puntos del
  cuerpo) en el propio móvil: no se graba ni se envía vídeo. Cuenta repeticiones,
  dibuja el esqueleto, vibra suave en las buenas y fuerte cuando hay un aviso
  (profundidad, tronco, rodillas, codos, balanceo, simetría…). Se abre desde la
  ficha del ejercicio o desde el menú del ejercicio durante el entreno.
  **Los umbrales son un borrador pendiente de revisión profesional.**
- **Coach con IA** (icono de bocadillo en Hoy): mensaje de la semana con un logro
  concreto y un foco, y chat para preguntar. Solo recibe cifras calculadas por la
  app (entrenos, 1RM estimados, récords, series por músculo, peso y ritmo, medidas,
  ajustes del informe), nunca fotos ni tu nombre. Tiene instrucciones de no
  inventar cifras ni dar consejo médico.
- **Servidor del coach** en Python (`server/`): FastAPI + API de Anthropic con el
  modelo `claude-sonnet-5-5`. Tu clave de API vive solo en el servidor; la app se
  identifica con un token propio.

## Novedades de la fase 3: motivación

- **Racha con comodín:** un comodín por mes. Una semana floja no rompe la racha
  si la anterior la cumpliste. La semana en curso nunca la rompe.
- **Hitos** de constancia (entrenos, semanas seguidas), fuerza (récords y
  +10/20/30/50 % de 1RM estimado en los básicos), volumen (series y toneladas) y
  cuerpo (brazo +1/2/3 cm). Aviso en Hoy cuando consigues uno y pantalla con lo
  próximo y su progreso.
- **Informe semanal** cada lunes: entrenos, series, volumen, carga frente a las 3
  semanas anteriores, récords, series por músculo y ajustes para la semana
  siguiente. Si un músculo se queda corto de series, propone **+1 serie** en un
  ejercicio del plan (máximo +2) y la aplicas con un toque. Si la semana fue
  mucho más dura de lo normal, no sube volumen. Avisa si un básico lleva 3
  sesiones sin mejorar.
- **Plan de regreso:** tras 7 días sin entrenar, Hoy propone una sesión corta del
  siguiente día del plan (4 ejercicios, 2 series, 10 % menos de carga).
- **Recordatorios con límite** (se activan en Ajustes): como mucho uno al día, una
  hora antes de tu hora habitual, solo si te queda algún entreno esa semana y con
  algo concreto (qué toca y con qué peso). Si entrenaste la víspera y vas
  sobrado de días, no avisa.

## Novedades de la fase 2

- **Reloj y báscula** (Health Connect en Android, Salud en iPhone):
  - Peso de la báscula importado solo (no pisa lo que anotes a mano ese día).
  - Pulso de cada entreno: media, máximo, minutos en 5 zonas y carga (TRIMP de
    Edwards). La FC máxima se estima con la fórmula de Tanaka (208 − 0,7 × edad).
  - Calorías del reloj mostradas como **rango** (los relojes suelen sobrestimar).
  - Tus entrenos se guardan en Health Connect / Salud como fuerza.
  - Aviso de **día suave** en Hoy si tu pulso en reposo o tu variabilidad se salen
    de tu media de 7 días. Es orientativo.
  - Si el reloj sincroniza tarde, la app rellena el pulso de los entrenos de los
    últimos 3 días al abrirse, o desde el detalle del entreno.
- **Esfuerzo de la sesión** (1–10) al terminar y **carga semanal** (sRPE de Foster:
  esfuerzo × minutos) en Progreso.
- **Medidas**: brazo, pecho, cintura y muslo, con gráfica y consejos para medir.
- **Fotos de progreso**: cámara con líneas guía fijas y la foto anterior en
  transparencia para repetir pose y encuadre, cuenta atrás de 10 o 3 s, galería y
  comparador antes/después deslizando el dedo.
- **Ajustes**: plan, año de nacimiento, conexión con el reloj y tus zonas de pulso.

Los datos de la fase 1 se conservan: la base de datos se actualiza sola.

## Cómo ejecutarla (Android)

Necesitas **Flutter 3.44 o superior** (`flutter upgrade`); lo exige el plugin `health` 14.

1. Descomprime esta carpeta **encima** de la de la fase anterior y acepta reemplazar
   archivos. Si empiezas de cero, descomprímela donde quieras.
2. Entra en la carpeta y genera lo que falte de Android/iOS (no toca nada que ya
   exista, incluidos el `AndroidManifest.xml` y el `MainActivity.kt` que vienen aquí):
   ```
   cd forja
   flutter create --org es.garces --project-name forja .
   ```
   Si es la primera vez, borra el test de ejemplo: `del test\widget_test.dart`.
3. Abre `android/app/build.gradle.kts` y cambia la línea `minSdk = ...` por:
   ```
   minSdk = 26
   ```
   Health Connect no funciona en versiones de Android anteriores.
4. Para los recordatorios, en el mismo `android/app/build.gradle.kts`:
   - dentro de `compileOptions { ... }` añade `isCoreLibraryDesugaringEnabled = true`
     y deja `sourceCompatibility` y `targetCompatibility` en `JavaVersion.VERSION_17`;
   - en `kotlinOptions` (o `kotlin { compilerOptions { ... } }`), `jvmTarget` en 17;
   - al final del archivo añade:
     ```
     dependencies {
         coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
     }
     ```
   El manifiesto de este zip ya incluye los permisos y receptores de los
   recordatorios.
5. Ejecuta con el móvil conectado por USB:
   ```
   flutter pub get
   flutter run
   ```
6. En el móvil:
   - Android 14 o superior ya trae Health Connect. En Android 13 o anterior, la
     propia app te lleva a instalarlo desde Google Play.
   - En la app de tu reloj o báscula (Samsung Health, Zepp, Garmin Connect,
     Fitbit…), activa que comparta datos con Health Connect.
   - En Forja: **Hoy → icono de ajustes → Año de nacimiento**, después
     **Conectar con Health Connect** y, si quieres, **Recordatorios**.

### Si falla la compilación de Android

`flutter_local_notifications` 22 necesita Android Gradle Plugin 8.11.1 o superior
y `compileSdk` 36 o superior.
El plugin `health` 14 usa `compileSdk` 37 y Android Gradle Plugin 9.1. Si Gradle se
queja de esas versiones, sube `compileSdk` a 37 en `android/app/build.gradle.kts`
y la versión de AGP que indique el error en `android/settings.gradle.kts`.
Si aun así no compila, prueba `health: 13.3.2` en `pubspec.yaml` y baja `sdk` a
`^3.5.0`: Forja solo usa funciones que ya existían en esa versión. Si te bloqueas, pásame el error.

## Servidor del coach en Render

Desplegado en https://forja-coach.onrender.com (plan gratis, Frankfurt), desde la
rama `main` de este repositorio: cada push redespliega solo.

- Variables en Render: `FORJA_TOKEN` (ya puesta), `FORJA_MODEL` (ya puesta) y
  `ANTHROPIC_API_KEY`, que pones tú en el panel, en *Environment*.
- Comprobar estado: https://forja-coach.onrender.com/health (`api_key: true`
  cuando la clave esté puesta).
- En la app: **Ajustes → Servidor del coach**, dirección
  `https://forja-coach.onrender.com` y el token.
- Plan gratis: se duerme tras 15 minutos sin uso y tarda alrededor de un minuto
  en despertar.

## Servidor del coach (en tu portátil, opcional)

1. Consigue una clave de API en https://platform.claude.com (consola de Anthropic).
2. En la carpeta `server`:
   ```
   python -m venv .venv
   .venv\Scripts\activate          (Windows; en macOS/Linux: source .venv/bin/activate)
   pip install -r requirements.txt
   ```
3. Define las variables y arranca (PowerShell):
   ```
   $env:ANTHROPIC_API_KEY = "tu-clave"
   $env:FORJA_TOKEN = "una-contraseña-larga-inventada"
   uvicorn main:app --host 0.0.0.0 --port 8000
   ```
   Si Windows pregunta por el firewall, permite el acceso en redes privadas.
4. Mira la IP del portátil con `ipconfig` (Dirección IPv4, p. ej. 192.168.1.20).
5. En la app: **Ajustes → Servidor del coach**, pon `http://192.168.1.20:8000` y
   el mismo token, y pulsa **Probar conexión**.

Así funciona con el móvil en la misma Wi-Fi que el portátil. Como la conexión
local es `http`, el manifiesto permite tráfico sin cifrar. Si más adelante
publicas el servidor en internet con `https`, quita
`android:usesCleartextTraffic="true"` del manifiesto.

Coste orientativo: con los precios de Sonnet 5.5 (2 $ por millón de tokens de
entrada y 10 $ de salida) y un resumen de unos 3.000 tokens, cada mensaje sale
por alrededor de un céntimo de dólar.

## iPhone (necesita un Mac con Xcode)

En `ios/Runner/Info.plist` añade estas claves con un texto explicativo:
`NSHealthShareUsageDescription`, `NSHealthUpdateUsageDescription` y
`NSCameraUsageDescription`. Los recordatorios piden permiso desde la app. Para
usar el coach por `http` en tu red local, añade en `NSAppTransportSecurity` la
clave `NSAllowsLocalNetworking` con valor `true`. En Xcode, activa **HealthKit** en *Signing &
Capabilities*. Requiere iOS 15 o superior.

## Estructura

```
lib/
  main.dart                    arranque, tema y puerta de entrada
  data/exercises.dart          catálogo de ejercicios
  data/plans.dart              planes y objetivos de series
  data/db.dart                 base de datos local (versión 2)
  health/health_service.dart   Health Connect / HealthKit
  logic/progress.dart          1RM, cargas, volumen, peso, pulso, recuperación
  logic/motivation.dart        racha con comodín, hitos, informe semanal, regreso
  notify/reminders.dart        recordatorios con límite
  form/form_rules.dart         reglas de técnica sobre los puntos del cuerpo
  coach/coach.dart             resumen de cifras y cliente del servidor
  state/app_state.dart         estado global y sincronización
  ui/                          pantallas (hoy, entreno, historial, progreso,
                               ejercicios, fotos, hitos, informe, coach,
                               técnica, ajustes)
server/                        servidor del coach (FastAPI + API de Anthropic)
android/app/src/main/          manifiesto con permisos y MainActivity
```

## Uso personal

Forja es para uso personal, sin fines comerciales: no está pensada para
publicarse en las tiendas. Aun así, las fichas de ejercicios y los umbrales de
técnica son un borrador; si puedes, que un entrenador titulado les eche un ojo.
