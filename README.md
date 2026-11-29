# Waze Emergencias (Flutter Android App)

Aplicación móvil en **Flutter** diseñada para servicios de emergencia que muestra en tiempo real los accidentes y eventos críticos obtenidos desde el **Waze Partner Hub (Waze for Cities)** sobre cartografía base de Waze.

## Características Implementadas

1. **Mapa Base de Waze con Selección Regional Automática (`waze-map`)**:
   - En **Chile y Latinoamérica** selecciona automáticamente `https://worldtiles{1-4}.waze.com/tiles/{z}/{x}/{y}.png` (`ROW`).
   - Si el dispositivo se desplaza a **Norteamérica** (`US`) o **Israel** (`IL`), cambia automáticamente al servidor de teselas correspondiente (`livemap-tiles` o `il-livemap-tiles`), o permite fijarlo manualmente desde la configuración.
   - Pin distintivo de la **unidad de emergencia** en las coordenadas GPS actuales y **botón flotante (`FAB`)** para volver a centrar el mapa en la ubicación actual.

2. **Integración con Waze Partner Hub API (`waze-partner-api`)**:
   - URL del feed 100% configurable desde la app (guardada localmente en `SharedPreferences`).
   - Cumple el contrato de polling de Waze: actualización cada **60 segundos**, timeout de **10 segundos**, comparación de huella `(uuid, pubMillis)` y **conservación del último estado válido (`isStale`)** ante caídas de red para nunca mostrar un mapa vacío por error.
   - Incluye un **Modo Simulación Chile** preconfigurado alrededor de la posición del dispositivo para pruebas inmediatas antes de conectar el token de producción, además de accesos rápidos a los feeds oficiales `ROW` e `IL`.

3. **Foco en Accidentes + Filtros de Eventos Críticos**:
   - Despliega los **Accidentes (`ACCIDENT_MAJOR` / `ACCIDENT_MINOR`)** por defecto con marcadores diferenciados por gravedad.
   - Botón flotante **"Solo Accidentes / Capas"** para habilitar o deshabilitar con un toque otros eventos críticos: **Cortes de Ruta (`ROAD_CLOSED`)**, **Peligros (`HAZARD`)**, **Atascos (`JAM`)** y **Policía (`POLICE`)**.

4. **Panel Desplegable de Detalle y Navegación con Waze**:
   - Al tocar cualquier marcador en el mapa se despliega un panel inferior (`ModalBottomSheet`) con severidad, calle, ciudad, tiempo transcurrido, distancia desde la unidad de emergencia, confiabilidad (`reliability/10`), confianza (`confidence/10`) y descripción.
   - Botón **"Ir al incidente con Waze"** que abre directamente la app de Waze en modo navegación (`waze://?ll=lat,lon&navigate=yes` con fallback a `https://waze.com/ul?ll=lat,lon&navigate=yes`).

## Cómo Ejecutar el Proyecto

Si acabas de clonar o abrir esta carpeta y aún no se han generado los archivos nativos base de Gradle/Android del SDK de Flutter, ejecuta en la raíz del proyecto:

```bash
flutter create . --project-name waze_emergency_response --platforms android
flutter pub get
flutter run
```
