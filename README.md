# ELT de valoraciones de Transfermarkt

Kestra ingiere doce snapshots de Transfermarkt en Bronze. dbt materializa doce tablas Silver y prepara cuatro dimensiones y cuatro hechos en Gold. Spark construye los datasets 04 y 05 del PSet 3 con una fila por jugador y fecha de valoración.

| Etapa | Entrada | Salida |
|---|---|---|
| Raw y Bronze | Doce CSV comprimidos de Transfermarkt | Archivos en el stage y tablas Bronze con metadatos de origen |
| Silver | Tablas Bronze | Tablas tipadas, normalizadas y deduplicadas |
| Gold | Tablas Silver | Cuatro dimensiones y cuatro hechos con pruebas de llaves, relaciones y cardinalidad |
| 04 | Valoraciones Gold | `04_dataset_objetivo.csv`, 14 columnas de identidad y etiqueta |
| 05 | Etapa 04 y siete tablas Gold | `GOLD.OBT_PLAYER_VALUATION`, `05_dataset_base.csv` de 175 columnas y su diccionario |

Consulta las decisiones de [Raw y Bronze](docs/raw_decisions.md), [Silver](docs/decisions.md), [Gold](docs/final-gold.md), [orquestación](docs/orchestration_backfill_decisions.md) y [OBT](docs/obt_decisions.md). La [formulación de negocio](definicion_negocio.md) tiene su propio estado de aprobación.

## Arranque local

Docker Compose inicia PostgreSQL 17, Kestra y un servicio Spark. La imagen instala Kestra `v1.3.37`, `dbt-core 1.12.5`, `dbt-snowflake 1.12.1` y PySpark `3.5.9` con Java 17. El trabajo Spark usa Scala 2.12, el conector Snowflake Spark `3.2.2-spark_3.5` y Snowflake JDBC `4.0.2`. Kestra se conecta a `spark://spark:7077`.

Para una instalación nueva copia [.env.example](.env.example) a `.env`. Configura `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, `SNOWFLAKE_PASSWORD`, `SNOWFLAKE_ROLE`, `SNOWFLAKE_WAREHOUSE` y `SNOWFLAKE_DATABASE`. El rol necesita crear los objetos de la primera carga, cargar y gestionar los stages, poseer las tablas que va a intercambiar con `SWAP` y leer Gold. Los esquemas predeterminados son `BRONZE`, `SILVER` y `GOLD`. Los valores `K_POSTGRES_DB`, `K_POSTGRES_USER`, `K_POSTGRES_PASSWORD`, `K_USER` y `K_PASSWORD` configuran PostgreSQL y Kestra. Compose también acepta `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `KESTRA_USERNAME` y `KESTRA_PASSWORD` cuando faltan las variables `K_*` correspondientes. `KESTRA_PORT` cambia el puerto local.

```powershell
docker compose config --quiet
docker compose build kestra
docker compose up -d
docker compose ps
```

Abre [Kestra local](http://localhost:8080) e importa los YAML de [actualización](kestra/flows/main_company.team_elt_football_it1.yml) y [backfill](kestra/flows/main_company.team_elt_football_back_it1.yml). Para la primera carga ejecuta `company.team.elt_football_it1` con los doce valores predeterminados de `assets` y `mode=refresh`. El trigger se ejecuta miércoles y sábado a las 08:00 en Guayaquil y recupera la última programación perdida.

## Backfill y reintentos

Ejecuta `company.team.backfill_football_it1` con `assets`, `backfill_start` y `backfill_end`. Por ejemplo, para reemplazar las valoraciones de enero de 2025 selecciona `player_valuations` y el intervalo inclusivo `2025-01-01` a `2025-01-31`. Las tablas con fecha directa sustituyen el rango y las demás se recargan por snapshot completo. Ambos accesos pasan por la misma cola y reconstruyen Silver, Gold y la OBT completa.

La candidata y la ruta del stage pertenecen a una ejecución. `COPY INTO` aprovecha el historial de carga de la candidata y el backfill usa `INSERT OVERWRITE`. La marca de publicación viaja en el comentario de la tabla durante el `SWAP`, de modo que repetir el bloque con el mismo identificador detecta una publicación completada. dbt vuelve a materializar sus tablas. Spark reemplaza la OBT mediante el staging del conector y genera de nuevo sus archivos.

## Descargar la OBT

En la ejecución completada abre **Outputs** y descarga `dataset_base` como `output/ampliada/05_dataset_base.csv`. `dataset_objetivo` contiene la etapa 04 y `diccionario_base` el catálogo y la cobertura de 05.

El CSV usa UTF-8, separador coma, fechas ISO `YYYY-MM-DD` y celdas vacías para NULL. Las primeras 135 columnas siguen el orden del artefacto de referencia. Al final se agregan 40 campos con los insumos de 07 que requerían Gold. La clave `(PLAYER_ID, VALUATION_DATE)` ordena las filas. Las fechas e importes futuros, el estado de etiqueta y la madurez sirven para auditar el objetivo.

```powershell
python spark/validate_pset3_integration.py output/ampliada/05_dataset_base.csv ruta/al/pset3 --report output/ampliada/paridad_pset3.json
```

El validador lee el CSV ampliado y los artefactos de referencia del PSet 3. Compara por jugador y fecha las 135 columnas originales y los resultados de 06, 07 y 08. Para generar una OBT local sobre un snapshot archivado, ejecuta el job de Spark con `--gold-dir ruta/al/data/gold --output-dir output/historico`.

## Entrega al PSet 3

El CSV ampliado contiene los insumos para ejecutar 06, 07 y 08 en local sin consultar Gold. La adaptación de 06 y 07 se coordina con el componente de ciencia de datos. La proyección de 06 conserva 135 columnas, la de 07 añade las 108 derivadas originales y la selección congelada de 08 conserva 68 columnas. El [contrato de OBT](docs/obt_decisions.md) describe cómo enlazar los 40 campos auxiliares con las entradas de 07. La auditoría de minutos se ejecuta aparte en el [componente de calidad](dbt/analyses/football_event_minute_quality.sql).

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

`dbt build` ejecuta las pruebas de esquema y cardinalidad de los modelos. El [perfil de calidad](dbt/analyses/football_quality.sql) mide completitud, precisión interna, consistencia y validez sobre Silver y Gold. La [evidencia de corridas](docs/validation.md) identifica el snapshot de cada cifra.

La fuente puede cambiar entre corridas. Conserva los archivos de origen o todo el Gold de referencia para reproducir una comparación. Las dimensiones corresponden al snapshot disponible y carecen de versionado histórico. La publicación de capas es secuencial. Si una corrida no completa la reconstrucción, las capas pueden corresponder a ejecuciones diferentes.
