# OBT por valoración

El contrato corresponde al PSet 3, commit `1c01a55913b23eaf12186acb6630589a521b85eb`. La copia de entrega incluye scripts, archivos procesados y un snapshot Gold. Las etapas 01–03 explican la cobertura, el horizonte y el umbral. 02 y 03 comparan candidatos por cercanía a la fecha objetivo. 04 y 05 definen la tabla que consume el proyecto de modelado. [Documentación del PSet 3](https://github.com/iCebka/pset-3/tree/1c01a55913b23eaf12186acb6630589a521b85eb/docs)

## 04 — Etiqueta

La clave es `(PLAYER_ID, VALUATION_DATE)`. Todas las valoraciones Gold pueden participar en la búsqueda. Solo las valoraciones iniciales positivas integran la salida. El corte de observabilidad es la fecha máxima de Gold. La fecha objetivo se obtiene sumando 12 meses calendario. La candidata es la última valoración del jugador dentro de la ventana inclusiva de ±90 días y posterior a la observación inicial. La etiqueta es 1 si `100 × futuro <= 70 × actual` y 0 cuando la candidata supera el umbral.

| Estado de ventana | Estado de etiqueta | Target |
|---|---|---|
| `madura_con_candidata` | `etiquetada` | 0 o 1 |
| `madura_serie_terminada` | `desconocida_serie_terminada` | NULL |
| `madura_hueco` | `desconocida_hueco` | NULL |
| `inmadura_con_candidata` | `inmadura_con_candidata` | 0 o 1 provisional |
| `inmadura_sin_candidata` | `inmadura_sin_candidata` | NULL |

`docs/04_dataset_objetivo.md`, línea 22, enumera `FUT_DESV_DIAS` antes de los estados. `scripts/04_dataset_objetivo.py`, líneas 68–74, coloca `FUT_DESV_DIAS` al final. Los encabezados de los CSV históricos 04 y 05 coinciden con el script, y Spark usa ese orden. [Contrato 04](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/docs/04_dataset_objetivo.md#L22) · [Script 04](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/scripts/04_dataset_objetivo.py#L68)

## 05 — Historiales y contexto

Se conservan las observaciones y los 14 campos de 04. El catálogo de la entrega local enumera primero las ventanas anteriores de partidos. `scripts/05_dataset_base.py`, líneas 68–82, escribe primero las métricas por competición dentro de cada ventana. El CSV de referencia confirma ese orden. El [catálogo de intercambio](../spark/05_catalogo_columnas.csv) coloca sus filas en el orden del CSV y conserva las descripciones. Spark comprueba el conteo después de cada unión.

| Bloque | Regla |
|---|---|
| A | Perfil de `dim_player`. Edad en días divididos por 365,2425. Altura y atributos de snapshot conservados. |
| B | Valor anterior y opciones cercanas a 6, 12 y 18 meses calendario, con ±90 días y empate hacia la fecha anterior. Los conteos en ventanas excluyen t. El pico, el último cambio y el conteo acumulado incluyen t. |
| C | Partidos en `[t−W,t)` y en la ventana anterior equivalente. Minutos positivos definen partido jugado. Se usa tipo y subtipo para las cuatro categorías deportivas. Victoria combina minutos y resultado. |
| D | Los eventos se deduplican por evento y jugador, considerando actor, entrante y asistente. El motivo es el último segmento de la descripción. Las lesiones cuentan salidas. |
| E | Transferencias de fecha anterior a t. Si la última fecha tiene varias operaciones se publica la fecha y se dejan en NULL los cuatro atributos de la operación. Se distinguen fee cero y fee desconocido. |
| F | Contexto de competición, club y liga. Las valoraciones activas tienen hasta 365 días de antigüedad e incluyen t. Se usa la pertenencia en la última valoración global de cada jugador y se excluye al jugador de la fila. Partidos de club deduplicados por juego y club. Los contextos deportivo y de transferencias usan fechas anteriores. |
| G | Mes y año de la valoración. |

Las sumas quedan en NULL si el historial carece de medidas conocidas. Los conteos de registros devuelven cero cuando existe una clave válida y el historial está vacío. Cero expresa ausencia de registros del snapshot. Para la mediana económica Spark procesa altas y expiraciones por día antes de responder las consultas. Así todas las valoraciones fechadas en t se ven entre sí. [Script 05](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/scripts/05_dataset_base.py)

## Insumos de 07 incluidos en 05

La OBT de intercambio añade 40 campos después de las 135 columnas originales. El [catálogo de insumos](../spark/05_insumos_ml.csv) especifica nombre, tipo, fórmula, fuente, disponibilidad, regla de nulos y uso de cada campo. `entrada_07` identifica el nombre que espera `derivar(base, h)` en el módulo original.

| Campos añadidos | Cantidad | Regla |
|---|---:|---|
| `VOLATILIDAD_4_RET`, `RACHA_VALOR` | 2 | Usan la serie Gold hasta la valoración actual inclusive. La volatilidad calcula la desviación muestral en cuatro posiciones con al menos dos log-retornos válidos. Un valor no positivo o ausente invalida el retorno. Un retorno nulo o plano corta la racha. |
| `N_*_VALIDOS_180D`, `N_*_VALIDOS_365D` | 14 | Cuentan apariciones con la medida conocida en `[t−W,t)`. Un valor cero o falso cuenta como conocido. |
| `*_CON_MINUTOS_VALIDOS_*`, `MINUTOS_CON_*_VALIDOS_*` | 20 | Suman numerador y minutos sobre las mismas apariciones. Para GA se requieren minutos, goles y asistencias en la misma fila. Un conjunto sin registros válidos produce NULL. El mínimo de 270 minutos y la tasa por 90 se aplican en 07. |
| `CLUB_PARTIDOS_RESULTADO_CONOCIDO_365D`, `LIGA_PARTIDOS_REGISTRADOS_365D` | 2 | Cuentan partidos distintos por club o competición antes de t. El primero cuenta solamente victorias y no victorias conocidas. Una clave conocida sin partidos válidos produce cero y una clave ausente produce NULL. |
| `LIGA_CUBIERTA_DIM`, `CLUB_CUBIERTO_DIM` | 2 | Indican correspondencia en las dimensiones del snapshot. Su disponibilidad histórica sigue sin certificarse y la selección de 08 las excluye. |

Los 40 insumos permiten reproducir las 36 derivadas que usaban Gold directamente y las 108 derivadas de 07 en conjunto. Los cocientes, logaritmos, retornos calculables desde 05, codificaciones cíclicas y tratamientos del modelo siguen en el componente local. [Implementación original de historia, fuentes y derivadas](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/src/ingenieria.py)

## Contrato de intercambio e integración

Kestra entrega `05_dataset_base.csv` de 175 columnas, `05_dataset_base_pset3.csv` con las primeras 135 y un diccionario para cada versión. El CSV 04 conserva 14 columnas. Los CSV usan UTF-8, fechas ISO, importes en euros y celdas vacías para NULL. Cada observación ocupa una línea física. Las fechas e importes futuros, el estado de etiqueta y la madurez se conservan para auditoría.

Para el PSet 3 original, usa la salida `dataset_base_pset3` en `data/processed/05_dataset_base.csv` y `diccionario_base_pset3` en `outputs/csvs/05_diccionario_columnas.csv`. La depuración original consulta `data/gold/fact_match_event.csv` para su auditoría. La ingeniería original usa `fact_player_valuation.csv`, `fact_player_match.csv`, `dim_competition.csv` y `dim_club.csv` del mismo snapshot.

La adaptación en el PSet 3 debe coordinarse con ciencia de datos. El [validador de integración](../spark/validate_pset3_integration.py) demuestra la proyección con las definiciones originales y sirve como referencia para los cambios en 06 y 07.

1. Aplicar `mascaras` de 06 a las 135 columnas base y guardar el resultado de 06 con ese esquema. Mantener la clave de las filas que pasan la depuración.
2. En 07 recuperar las 40 columnas del CSV ampliado por `(PLAYER_ID, VALUATION_DATE)` de las filas depuradas. Renombrarlas con `entrada_07` y construir `h` en el mismo orden de la base. Pasar la base original y `h` a `derivar`. Guardar solo la base y las 108 derivadas en 07. Para el diccionario de 07, usar el catálogo estático de las 135 columnas del PSet 3 y calcular su cobertura a partir de las filas procesadas. El diccionario ampliado de Kestra queda disponible para auditoría.
3. Entregar las 243 columnas de 07 a la selección existente. `docs/08_decisiones_columnas.csv` y `COLUMNAS_DATASET` conservan la selección de 68 columnas y los grupos CORE y CORE_G2.

La auditoría del minuto centinela usa `fact_match_event` en el [análisis de calidad Gold](../dbt/analyses/football_event_minute_quality.sql). La consulta reproduce los conteos por tipo y total de 06. El CSV de la OBT solo incluye los agregados de eventos que consume el modelado. [Depuración original](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/src/depuracion.py#L55) · [Selección original](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/scripts/08_seleccion_features.py#L38)
