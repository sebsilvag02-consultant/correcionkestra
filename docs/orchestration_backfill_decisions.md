# Orquestación, reintentos y backfill

`elt_football_it1` se programa miércoles y sábado a las 08:00 en Guayaquil. Recupera la última corrida programada omitida. El flujo tiene concurrencia 1 con cola. `backfill_football_it1` delega la ejecución bajo esa cola y propaga el resultado. Los dos flujos registran fallos y el identificador de ejecución.

El backfill usa el snapshot disponible en la fuente cuando se solicita. Para juegos, apariciones, valoraciones, eventos y alineaciones usa `date`. Para transferencias usa `transfer_date`. Se preservan filas fuera del intervalo inclusivo y filas sin fecha interpretable. Competiciones, clubes, jugadores, club-partido, países y selecciones se sustituyen completos.

| Paso | Repetición |
|---|---|
| Descarga y subida | Hasta 3 intentos. Espera exponencial desde 30 s hasta 2 min y duración máxima de 5 min. La subida usa una ruta por ejecución. |
| DDL y `COPY` | Hasta 3 intentos de SQL, con espera exponencial desde 10 s hasta 1 min. La candidata se crea y marca antes de escribir filas. Si se repite `COPY`, `FORCE = FALSE` usa el historial de carga de la candidata. |
| Ventana de backfill | `INSERT OVERWRITE` materializa la candidata completa con filas vigentes de fuera del rango y filas nuevas interiores. |
| Publicación | La marca viaja con el objeto al hacer `SWAP`. El bloque omite el intercambio si la tabla vigente ya tiene la marca. Rechaza una candidata ausente, con otra marca o creada antes que la tabla vigente. La limpieza se limita a las tablas de la ejecución y usa `IF EXISTS`. |
| dbt y Spark | Hasta 2 intentos separados por 30 s. dbt materializa Silver y Gold. Spark reemplaza la OBT mediante el staging del conector y genera sus CSV de nuevo. |

Cuando se agotan los intentos, `errors` registra las tareas fallidas y sus mensajes. Así quedan visibles el test de dbt incumplido, el control de grano de Spark o el rechazo de una candidata en SQL. La [prueba con tablas aisladas](../tests/kestra_publication_fixture.py) aplica el bloque de producción, induce un error después de `SWAP` y comprueba la publicación repetida. [Resultados](validation.md)

Genera el YAML de la prueba desde el contenedor e impórtalo en Kestra. Ejecuta `company.team.pset2_retry_validation` primero con `check_stale=false` y luego con `check_stale=true`. El rol de validación necesita crear y eliminar el esquema transitorio de cada ejecución.

```powershell
docker compose exec -T kestra /opt/dbt-venv/bin/python /workspace/project/tests/kestra_publication_fixture.py
```

Kestra envía el trabajo Spark en modo cliente al servicio `spark` de Compose. El worker ejecuta las tareas y el driver guarda la salida en el directorio de trabajo de Kestra. El conector publica la tabla Gold mediante staging. El límite de concurrencia cubre las ejecuciones de fútbol que gestiona Kestra. La publicación es atómica por tabla. Una reconstrucción completa vuelve a alinear las capas.

Spark materializa un punto de control local tras cada unión para cortar el linaje del plan. El driver limita también el tamaño del plan que muestra Spark. Si se pierde un ejecutor, el reintento reconstruye la OBT a partir de Gold. `SPARK_DRIVER_MEMORY`, `SPARK_EXECUTOR_MEMORY`, `SPARK_WORKER_MEMORY` y `SPARK_WORKER_CORES` se configuran en Compose mediante `.env`.
