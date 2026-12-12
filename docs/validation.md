# Evidencia de validación

## Corrida en Snowflake

El 12 de diciembre de 2026 se cargaron los doce snapshots publicados y se ejecutó dbt en la cuenta configurada. Silver materializó 12 tablas y aprobó 85 pruebas. Gold materializó 8 tablas y aprobó 61 pruebas. Las cifras siguientes corresponden a esa corrida. [Modelos y pruebas de dbt](../dbt/)

| Tabla | Bronze | Silver |
|---|---:|---:|
| competitions | 65 | 65 |
| clubs | 796 | 796 |
| players | 50.149 | 50.148 |
| games | 88.958 | 88.958 |
| appearances | 1.894.350 | 1.894.350 |
| player_valuations | 656.301 | 656.295 |
| transfers | 175.165 | 175.157 |
| club_games | 177.916 | 177.916 |
| game_events | 1.274.469 | 1.274.469 |
| game_lineups | 3.179.016 | 3.179.016 |
| countries | 124 | 124 |
| national_teams | 124 | 123 |

Gold publicó 50.099 jugadores, 65 competiciones, 796 clubes y 13.514 fechas. Los hechos contienen 655.695 valoraciones, 1.893.351 participaciones, 1.274.469 eventos y 175.130 transferencias. Se compararon las seis tablas usadas por Spark con el export histórico del PSet 3, usando el conteo y la suma de hashes SHA-256 de las filas, independiente del orden. Las huellas coincidieron tras normalizar las mayúsculas de los booleanos.

Se volvió a ejecutar el bloque de publicación de competiciones con el mismo identificador tras borrar la candidata. El bloque completó y la tabla vigente conservó 65 filas.

El SQL de backfill se ejecutó dos veces sobre tablas temporales. Conservó las filas previas y posteriores al intervalo, las fechas inválidas y las fechas ausentes. El resultado incorporó ambos extremos del intervalo y fue idéntico en la segunda ejecución.

## Paridad de la OBT

La ejecución `24GUeBsic8ivBxGyyV9bQe` de Kestra cargó Bronze y construyó Silver y Gold en Docker. Spark usó el worker del servicio `spark` y publicó `GOLD.OBT_PLAYER_VALUATION`. Snowflake registró 655.694 filas, 655.694 claves distintas y 41.494 jugadores. Las fechas van del 20 de enero de 2000 al 12 de junio de 2026. El target tiene 482.988 etiquetas maduras, 18.510 provisionales y 154.196 nulos.

| Comparación con el PSet 3 | Columnas | Claves comunes | Claves exclusivas | Filas con diferencias |
|---|---:|---:|---:|---:|
| 04, extraída de los campos de auditoría de la OBT publicada | 14 | 655.694 | 0 | 0 |
| 05, exportada desde la OBT publicada | 135 | 655.694 | 0 | 0 |

El comparador verifica el orden de columnas, la unicidad y el valor de cada celda. Acepta formatos numéricos equivalentes y usa tolerancia de `1e-12` para edad, medias y medianas en coma flotante. [Comparador reproducible](../spark/compare_obt.py)

Cuatro pruebas de Spark en Docker verificaron el 30 % exacto, ambos extremos de la ventana futura, etiquetas provisionales, los cortes estrictos de los partidos, transferencias ambiguas y el contexto económico del mismo día. [Pruebas](../tests/test_player_valuation_obt.py)

El primer intento de Spark agotó memoria al representar el plan de las uniones. Materializar cada unión mediante un punto de control local permitió completar todos los conteos y publicar la OBT. La escritura distribuida posterior no dejó el archivo de datos en el directorio del driver. La exportación se cambió a lectura ordenada por particiones y escritura desde el driver que ejecuta Kestra.

Al reanudar solo la tarea de Spark con esa corrección, Kestra marcó la ejecución `SUCCESS` y capturó tres archivos. Se descargaron los CSV 04, 05 y el diccionario a `output/`. Los CSV de Kestra son idénticos byte por byte a las respectivas exportaciones verificadas de Snowflake. El diccionario sigue el orden de las 135 columnas.

## Lectura en el PSet 3

La depuración original de 06 leyó la copia exportada desde Snowflake y produjo 655.605 filas tras excluir 89. El código original de 07 produjo 108 características en una muestra de 256 observaciones usando las exportaciones Gold de la misma corrida. Pandas avisó de tipos mixtos al inferir las columnas de titularidad y capitanía. La comprobación completó. El manifiesto de 08 se leyó con 243 decisiones. [Dependencias de integración](obt_decisions.md)

## OBT ampliada para el componente local

Kestra reprodujo la tarea Spark sobre el mismo Gold en la ejecución `69nrhkzaG0TvLloArCwPiO`, revisión 3, con estado `SUCCESS`. Se descargaron los tres archivos a `output/ampliada/`. Snowflake publicó 655.694 claves jugador-fecha únicas, 41.494 jugadores y 175 columnas. Se conservaron las 18.510 etiquetas provisionales y los 154.196 targets desconocidos. El CSV 04 coincidió byte por byte con el anterior.

El validador tomó la OBT ampliada como entrada, aplicó la máscara original de 06, calculó las derivadas con `derivar` y proyectó las columnas congeladas de 08. Usó los CSV históricos como referencia. El proceso de derivación leyó los 40 insumos del CSV ampliado. [Validador](../spark/validate_pset3_integration.py)

| Contrato comparado por jugador y fecha | Filas | Columnas | Filas con diferencias |
|---|---:|---:|---:|
| 05 original | 655.694 | 135 | 0 |
| 06 depurada | 655.605 | 135 | 0 |
| 07 con 108 derivadas | 655.605 | 243 | 0 |
| 08 con la selección congelada | 655.605 | 68 | 0 |

Se comprobaron el orden de columnas, la unicidad de las llaves, los textos, los nulos y los valores numéricos. La proyección del CSV ampliado a sus primeras 135 columnas coincide byte por byte con el CSV anterior de Kestra. La comparación numérica usa tolerancias absoluta y relativa de `1e-12`. La diferencia absoluta observada en volatilidad fue de hasta `4,86 × 10⁻¹⁴`, compatible con el redondeo de coma flotante. Los conjuntos CORE y CORE_G2 coinciden con el manifiesto congelado de 08.

Un cotejo adicional de los 40 insumos de Spark contra la función original `fuentes` coincidió en 2.571 observaciones muestreadas a lo largo del CSV. Las siete pruebas de Spark en Docker aprobaron, incluidas las de ventanas, pares válidos, rachas, nulos y partidos distintos. La [auditoría Gold de 06](../dbt/analyses/football_event_minute_quality.sql) reprodujo los conteos por tipo y el total de 17.575 eventos con minuto −1 sobre 1.274.469.

La adaptación de los scripts de 06 y 07 queda para la integración acordada con ciencia de datos. El [contrato de integración](obt_decisions.md) conserva las entradas, definiciones y proyecciones que se verificaron.

## Calidad

Las cifras usan el numerador y la población indicados para cada comprobación. La precisión se mide como coherencia entre campos del mismo snapshot. [Consulta de perfil](../dbt/analyses/football_quality.sql)

| Dimensión | Problema | Evidencia | Acción y justificación |
|---|---|---|---|
| Completitud | Valor total de club ausente | 796 de 796 clubes Silver | Conservar NULL. El contexto de 05 usa valoraciones individuales observadas. |
| Completitud | Fecha de nacimiento ausente | 49 de 50.148 jugadores Silver | Gold aplica su regla de elegibilidad. La fecha es necesaria para calcular edad. |
| Completitud | Transferencia sin fee conocido | 61.524 de 175.157 transferencias Silver | Conservar NULL. El fee cero representa un importe registrado. |
| Precisión | Resultado incompatible con el marcador | 0 de 177.916 filas Silver con resultado y goles conocidos | Conservar el indicador tras contrastarlo con los goles. El alcance es la coherencia interna. |
| Consistencia | Aparición, evento o alineación sin partido | 0 de 1.894.350 apariciones, 0 de 1.274.469 eventos y 0 de 3.179.016 alineaciones Silver | Conservar y vigilar las relaciones por identificador de partido. |
| Consistencia | Fecha distinta de la del partido | 0 discrepancias en las tres poblaciones anteriores con ambas fechas conocidas | Usar cortes antes de la valoración según la fecha de cada hecho. |
| Consistencia | Competición sin correspondencia en la dimensión | 14.200 de 1.893.351 participaciones Gold con competición conocida | Incluir en totales deportivos y dejar sin grupo cuando falta categoría. |
| Validez | Minuto de evento centinela | 17.575 de 1.274.469 eventos Silver | Conservar −1 según el contrato Silver. Los agregados de 05 no usan el minuto. |
| Validez | Altura fuera del intervalo de perfil de 140 a 220 cm | 13 de 45.746 alturas conocidas en Gold | Conservar la medida registrada y trasladar el análisis de atípicos a EDA. |
| Validez | Valoración inicial igual a cero | 1 de 655.695 valoraciones Gold | Excluirla como base del target. Una valoración futura de cero puede ser candidata. |

El [reporte Silver](silver_cleaning_report.md) recoge el perfil histórico anterior. Sus cifras corresponden al snapshot descrito allí. La formulación original del PSet 1 se rastreó a través de la documentación del PSet 3 y las notas adjuntas. [Regla del PSet 1 reproducida en 10_baselines](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/docs/10_baselines.md#L7)
