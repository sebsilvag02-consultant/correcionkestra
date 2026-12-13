# ELT de valoraciones de Transfermarkt

Kestra ingiere doce snapshots de Transfermarkt en Bronze. dbt materializa doce tablas Silver y prepara cuatro dimensiones y cuatro hechos en Gold. Spark construye los datasets 04 y 05 del PSet 3 con una fila por jugador y fecha de valoración.

| Etapa | Entrada | Salida |
|---|---|---|
| Raw y Bronze | Doce CSV comprimidos de Transfermarkt | Archivos en el stage y tablas Bronze con metadatos de origen |
| Silver | Tablas Bronze | Tablas tipadas, normalizadas y deduplicadas |
| Gold | Tablas Silver | Cuatro dimensiones y cuatro hechos con pruebas de llaves, relaciones y cardinalidad |
| 04 | Valoraciones Gold | `04_dataset_objetivo.csv`, 14 columnas de identidad y etiqueta |
| 05 | Etapa 04 y siete tablas Gold | `GOLD.OBT_PLAYER_VALUATION`, el CSV ampliado de 175 columnas, la versión PSet 3 de 135 columnas y sus diccionarios |

Decisiones de [Raw y Bronze](docs/raw_decisions.md), [Silver](docs/decisions.md), [Gold](docs/final-gold.md), [orquestación](docs/orchestration_backfill_decisions.md) y [OBT](docs/obt_decisions.md).

## Arranque local

Docker Compose inicia PostgreSQL 17, Kestra y Spark. Kestra arranca cuando PostgreSQL acepta conexiones y Spark tiene un worker registrado. La imagen instala Kestra `v1.3.37`, `dbt-core 1.12.5`, `dbt-snowflake 1.12.1` y PySpark `3.5.9` con Java 17. El trabajo usa Scala 2.12, el conector Snowflake Spark `3.2.2-spark_3.5` y Snowflake JDBC `4.0.2`. Kestra envía el trabajo a `spark://spark:7077`.

Para una instalación nueva copia [.env.example](.env.example) a `.env`. Configura `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, `SNOWFLAKE_PASSWORD`, `SNOWFLAKE_ROLE`, `SNOWFLAKE_WAREHOUSE` y `SNOWFLAKE_DATABASE`. El rol necesita crear los objetos de la primera carga, cargar y gestionar los stages, poseer las tablas que va a intercambiar con `SWAP` y leer Gold. Los esquemas predeterminados son `BRONZE`, `SILVER` y `GOLD`. Los valores `K_POSTGRES_DB`, `K_POSTGRES_USER`, `K_POSTGRES_PASSWORD`, `K_USER` y `K_PASSWORD` configuran PostgreSQL y Kestra. Compose también acepta `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `KESTRA_USERNAME` y `KESTRA_PASSWORD` cuando faltan las variables `K_*` correspondientes. `KESTRA_PORT` cambia el puerto local.

```powershell
docker compose config --quiet
docker compose build kestra
docker compose up -d --wait
docker compose ps
```

Abre [Kestra local](http://localhost:8080) e importa los YAML de [actualización](kestra/flows/main_company.team_elt_football_it1.yml) y [backfill](kestra/flows/main_company.team_elt_football_back_it1.yml). Para la primera carga ejecuta `company.team.elt_football_it1` con los doce valores predeterminados de `assets` y `mode=refresh`. El trigger se ejecuta miércoles y sábado a las 08:00 en Guayaquil y recupera la última programación perdida.

Desde PowerShell 7 puedes iniciar la primera carga por la API. Usa el puerto de `.env` si cambiaste `KESTRA_PORT`. [API de Kestra](https://kestra.io/docs/workflow-components/execution#execute-via-api)

```powershell
$api = 'http://localhost:8080/api/v1/main/executions'
$auth = @{
    Authentication = 'Basic'
    Credential = Get-Credential
    AllowUnencryptedAuthentication = $true
}
$run = Invoke-RestMethod @auth -Method Post -Uri "$api/company.team/elt_football_it1"
$run.id
```

## Backfill y reintentos

Ejecuta `company.team.backfill_football_it1` con `assets`, `backfill_start` y `backfill_end`. Por ejemplo, para reemplazar las valoraciones de enero de 2025 selecciona `player_valuations` y el intervalo inclusivo `2025-01-01` a `2025-01-31`. Las tablas con fecha directa sustituyen el rango y las demás se recargan por snapshot completo. Ambos accesos pasan por la misma cola y reconstruyen Silver, Gold y la OBT completa.

```powershell
$run = Invoke-RestMethod @auth -Method Post -Uri "$api/company.team/backfill_football_it1" -Form @{
    assets = '["player_valuations"]'
    backfill_start = '2025-01-01'
    backfill_end = '2025-01-31'
}
$run.id
```

La candidata y la ruta del stage pertenecen a una ejecución. `COPY INTO FORCE = FALSE` respeta el historial de carga de la candidata y el backfill usa `INSERT OVERWRITE`. La candidata recibe su marca al crearse. El `SWAP` lleva esa marca a la tabla vigente. Un reintento omite un intercambio ya aplicado y rechaza una candidata obsoleta. Los límites de reintento y la prueba posterior al `SWAP` están en las [decisiones de orquestación](docs/orchestration_backfill_decisions.md).

## Descargar la OBT

Abre **Outputs** de una ejecución en estado `SUCCESS` y descarga el par que corresponda a tu consumidor.

| Salida de Kestra | Archivo | Uso |
|---|---|---|
| `dataset_base` | `05_dataset_base.csv` | OBT ampliada de 175 columnas |
| `diccionario_base` | `05_diccionario_columnas.csv` | Esquema y cobertura de la OBT ampliada |
| `dataset_base_pset3` | `05_dataset_base_pset3.csv` | Entrada de 135 columnas del PSet 3 original |
| `diccionario_base_pset3` | `05_diccionario_columnas_pset3.csv` | Esquema y cobertura de las 135 columnas |
| `dataset_objetivo` | `04_dataset_objetivo.csv` | Etapa 04 de 14 columnas |

Con el ID guardado en `$run`, descarga la versión compatible cuando Kestra indique `SUCCESS`.

```powershell
$execution = Invoke-RestMethod @auth -Uri "$api/$($run.id)"
if ($execution.state.current -ne 'SUCCESS') { throw 'La ejecución aún no terminó con éxito.' }
$file = [uri]::EscapeDataString($execution.outputs.dataset_base_pset3)
New-Item -ItemType Directory -Path output/feedback_pset2 -Force | Out-Null
Invoke-WebRequest @auth -Uri "$api/$($run.id)/file?path=$file" `
    -OutFile output/feedback_pset2/05_dataset_base_pset3.csv
```

El CSV usa UTF-8, separador coma, fechas ISO `YYYY-MM-DD` y celdas vacías para NULL. Las primeras 135 columnas siguen el orden del artefacto de referencia. Al final se agregan 40 campos con los insumos de 07 que requerían Gold. La clave `(PLAYER_ID, VALUATION_DATE)` ordena las filas. Las fechas e importes futuros, el estado de etiqueta y la madurez sirven para auditar el objetivo.

```powershell
python spark/compare_obt.py output/feedback_pset2/05_dataset_base_pset3.csv 05_dataset_base.csv
python spark/validate_pset3_integration.py output/feedback_pset2/05_dataset_base.csv ruta/al/pset3 --report output/feedback_pset2/paridad_pset3.json
```

El validador lee el CSV ampliado y los artefactos de referencia del PSet 3. Compara por jugador y fecha las 135 columnas originales y los resultados de 06, 07 y 08. Para generar una OBT local sobre un snapshot archivado, ejecuta el job de Spark con `--gold-dir ruta/al/data/gold --output-dir output/historico`.

## Entrega al PSet 3

Para los scripts originales, guarda la versión de 135 columnas como `data/processed/05_dataset_base.csv` y su diccionario como `outputs/csvs/05_diccionario_columnas.csv`. Las lecturas auxiliares de Gold siguen a cargo de esos scripts. El CSV ampliado contiene sus insumos para la adaptación de 06 y 07, que se coordina con Ciencia de Datos. Las 108 derivadas de 07 y las 68 columnas de 08 conservan sus contratos. [Rutas e integración](docs/obt_decisions.md)

## Modelo dimensional Gold

Gold contiene cuatro esquemas estrella con dimensiones compartidas: cuatro tablas de hechos y cuatro dimensiones en total. Cada tabla de hechos conserva su propia granularidad, es decir, la observación de negocio que representa una fila.

| Tabla de hechos | Granularidad / clave natural | Construcción |
| --- | --- | --- |
| `fact_player_match` | `(game_id, player_id)` | Participaciones de jugadores elegibles unidas a partidos, con contexto opcional de `club_games` y alineaciones. |
| `fact_match_event` | `game_event_id` | Acciones registradas unidas a partidos. El jugador principal es opcional. |
| `fact_transfer` | `(player_id, transfer_date, from_club_id, to_club_id)` | Transferencias de jugadores elegibles con al menos un identificador de club de origen o destino. |
| `fact_player_valuation` | `(player_id, valuation_date)` | Valoraciones de mercado fechadas y no negativas de jugadores elegibles. |

```mermaid
erDiagram
    DIM_PLAYER ||--o{ FACT_PLAYER_MATCH : player_id
    DIM_PLAYER ||--o{ FACT_TRANSFER : player_id
    DIM_PLAYER ||--o{ FACT_PLAYER_VALUATION : player_id
    DIM_PLAYER o|..o{ FACT_MATCH_EVENT : jugador_opcional

    DIM_DATE ||--o{ FACT_PLAYER_MATCH : game_date_key
    DIM_DATE ||--o{ FACT_MATCH_EVENT : event_date_key
    DIM_DATE ||--o{ FACT_TRANSFER : transfer_date_key
    DIM_DATE ||--o{ FACT_PLAYER_VALUATION : valuation_date_key

    DIM_CLUB o|..o{ FACT_PLAYER_MATCH : club_y_rival
    DIM_CLUB o|..o{ FACT_MATCH_EVENT : club_id
    DIM_CLUB o|..o{ FACT_TRANSFER : origen_y_destino
    DIM_CLUB o|..o{ FACT_PLAYER_VALUATION : club_id

    DIM_COMPETITION o|..o{ FACT_PLAYER_MATCH : competition_id
    DIM_COMPETITION o|..o{ FACT_MATCH_EVENT : competition_id
    DIM_COMPETITION o|..o{ FACT_PLAYER_VALUATION : competition_id
```

El diagrama muestra las relaciones usadas para consultar contexto analítico. Los vínculos opcionales con clubes, competiciones y jugadores de acciones de partido no se exigen como claves foráneas. Las tablas de hechos pueden contener identificadores sin una fila correspondiente en la dimensión.

`dim_player` exige un identificador de jugador, un nombre y una fecha de nacimiento. Por tanto, un jugador puede existir en Silver y quedar excluido de esta dimensión y de los hechos de participación en partidos, transferencias y valoraciones. `fact_match_event` puede conservar una acción aunque su jugador no esté cubierto por la dimensión.

`dim_club` y `dim_competition` contienen contexto descriptivo de sus snapshots actuales. Los atributos de país y confederación permanecen en la dimensión de competición, sin añadir una dimensión de país independiente. Los países y las selecciones nacionales siguen disponibles en Silver.

`dim_date` genera un calendario continuo entre la fecha mínima y máxima de los hechos elegibles. Su clave tiene el formato `YYYYMMDD`. El día de la semana y la semana del año usan las convenciones ISO. Agrupar las alineaciones por `(game_id, player_id)` antes de unirlas conserva una fila de participación con sus indicadores de titularidad y capitanía.

Gold excluye todas las filas de un grupo con clave natural duplicada mediante `QUALIFY COUNT(*) ... = 1`. Las cuatro pruebas de cardinalidad comparan cada tabla de hechos con las filas de Silver que cumplen sus reglas de inclusión y sobreviven a esa exclusión. Las pruebas de unicidad y relaciones verifican después la salida. Consulta las [decisiones de Gold](docs/final-gold.md) para conocer los contratos de cada campo.

Usa el modelo dimensional para analizar un proceso concreto, por ejemplo minutos por jugador y competición o valoraciones por fecha. Unir directamente las participaciones en partidos con todas las valoraciones de un mismo jugador multiplicaría las observaciones, salvo que la consulta defina primero una relación temporal o agregue cada proceso.

## Calidad y trazabilidad

`dbt build` ejecuta las pruebas de esquema y cardinalidad. El perfil de calidad mide llaves ausentes, unicidad, cobertura, integridad y dominios, y contrasta los valores Silver con su fila Bronze cuando el linaje es único. El memo indica el denominador, la corrida y el alcance de cada contraste. [Consulta de calidad](dbt/analyses/football_quality.sql) · [Memo de calidad y validación](docs/validation.md)

Para repetir el perfil con el perfil dbt `football` del proyecto, compila los análisis y ejecuta las consultas resultantes en Snowflake.

```powershell
dbt compile --project-dir dbt --select football_quality football_event_minute_quality
```

La fuente puede cambiar entre corridas. Conserva los archivos de origen o todo el Gold de referencia para reproducir una comparación. Las dimensiones corresponden al snapshot disponible y carecen de versionado histórico. La publicación de capas es secuencial. Si una corrida no completa la reconstrucción, las capas pueden corresponder a ejecuciones diferentes.
