# Orquestación, reintentos y backfill

`elt_football_it1` se programa miércoles y sábado a las 08:00 en Guayaquil. Recupera la última corrida programada omitida. El flujo tiene concurrencia 1 con cola. `backfill_football_it1` delega la ejecución bajo esa cola y propaga el resultado. Los dos flujos registran fallos y el identificador de ejecución.

El backfill usa el snapshot disponible en la fuente cuando se solicita. Para juegos, apariciones, valoraciones, eventos y alineaciones usa `date`. Para transferencias usa `transfer_date`. Se preservan filas fuera del intervalo inclusivo y filas sin fecha interpretable. Competiciones, clubes, jugadores, club-partido, países y selecciones se sustituyen completos.

| Paso | Repetición |
|---|---|
| Descarga y subida | Reintentos exponenciales. La subida usa una ruta por ejecución. |
| DDL y `COPY` | Las tablas vigentes se crean con `IF NOT EXISTS`. La candidata tiene nombre por ejecución y su historial de carga persiste durante los reintentos de `COPY`. |
| Ventana de backfill | `INSERT OVERWRITE` materializa la candidata completa con filas vigentes de fuera del rango y filas nuevas interiores. |
| Publicación | La marca viaja con el objeto al hacer `SWAP`. El bloque omite el intercambio si la tabla vigente ya tiene la marca de la ejecución. Borrar las candidatas usa `IF EXISTS`. |
| dbt y Spark | dbt vuelve a materializar Silver y Gold. Spark escribe por reemplazo y Kestra captura los archivos al completarse el trabajo. |

Kestra envía el trabajo Spark en modo cliente al servicio `spark` de Compose. El worker ejecuta las tareas y el driver guarda la salida en el directorio de trabajo de Kestra. El conector publica la tabla Gold mediante staging. El límite de concurrencia cubre las ejecuciones de fútbol que gestiona Kestra. La publicación es atómica por tabla. Una reconstrucción completa vuelve a alinear las capas.

Spark materializa un punto de control local tras cada unión para cortar el linaje del plan. El driver limita también el tamaño del plan que muestra Spark. Si se pierde un ejecutor, el reintento reconstruye la OBT a partir de Gold. `SPARK_DRIVER_MEMORY`, `SPARK_EXECUTOR_MEMORY`, `SPARK_WORKER_MEMORY` y `SPARK_WORKER_CORES` se configuran en Compose mediante `.env`.
