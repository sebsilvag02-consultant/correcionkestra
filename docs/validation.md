# Evidencia de validación

## Validación del PSet 2

### Corrida completa del 12 de diciembre de 2026

Kestra terminó en `SUCCESS` la ejecución `4nhCxukh3NZ6ZdziQiNPq0` de `company.team.elt_football_it1`, revisión 4, en modo `refresh`. Las doce tablas Bronze quedaron marcadas con ese ID. La corrida terminó a las 19:29, hora de Guayaquil. [Ejecución de Kestra](evidencia/ejecucion_pset2.json) · [Verificación en Snowflake](evidencia/snowflake_pset2.json)

`docker compose config --quiet` aprobó la configuración. PostgreSQL y Spark pasaron sus comprobaciones de arranque. Spark registró `app-20261213002227-0005` en el worker del servicio `spark`. dbt aprobó 85 pruebas de Silver y 61 de Gold, y materializó 12 y 8 tablas respectivamente. Se conservaron los cuatro hechos de Gold y sus granos. [Configuración de Compose](../docker-compose.yml) · [Modelos y pruebas de dbt](../dbt/)

La etapa 04, cada unión de 05 y el conteo final de claves conservaron las 655.694 valoraciones iniciales positivas de Gold. Las siete pruebas de Spark en Docker cubrieron, entre otros casos, los extremos inclusivos de la ventana futura, el umbral del 30 %, los partidos estrictamente anteriores a la valoración, el contexto económico del mismo día y la distinción entre cero y NULL. [Pruebas de Spark](../tests/test_player_valuation_obt.py)

Snowflake registró 655.694 claves distintas de 41.494 jugadores, del 20 de enero de 2000 al 12 de junio de 2026. La OBT publicada tiene 175 columnas. De las 655.694 filas, 482.988 tienen etiqueta madura, 18.510 tienen etiqueta provisional y 154.196 tienen target NULL.

### CSV y consumidor del PSet 3

Se descargaron las cinco salidas de Kestra en `output/feedback_pset2/`. Los CSV de 04 y 05 compatible coinciden byte por byte con sus exportaciones previas de Kestra. El comparador directo con los CSV originales del PSet 3 encontró las mismas 655.694 claves y cero diferencias en cada archivo. El diccionario compatible sigue el orden de las 135 columnas. [Comparador](../spark/compare_obt.py) · [Resultados de integración](evidencia/integracion_pset2.json)

El script original de depuración leyó el nuevo CSV compatible y conservó 655.605 de 655.694 filas. Para su auditoría de minutos usó el archivo Gold archivado, cuyo conteo de 17.575 de 1.274.469 eventos con minuto −1 se reprodujo en esta corrida.

El validador aplicó al CSV ampliado las reglas y la selección congelada del PSet 3. Comparó columnas, nulos y valores por clave con los CSV de referencia del commit `1c01a55913b23eaf12186acb6630589a521b85eb`. La tolerancia absoluta y relativa de punto flotante fue de `1e-12`. [Validador](../spark/validate_pset3_integration.py)

| Etapa comparada | Filas | Columnas | Filas con diferencias |
|---|---:|---:|---:|
| 05 base | 655.694 | 135 | 0 |
| 06 depurada | 655.605 | 135 | 0 |
| 07 con derivadas | 655.605 | 243 | 0 |
| 08 con selección congelada | 655.605 | 68 | 0 |

### Calidad del snapshot de la corrida

Snowflake ejecutó 73 controles sobre las tablas de `4nhCxukh3NZ6ZdziQiNPq0`. Los contrastes con Bronze comparan cada fila Silver con su fila fuente identificada por archivo, posición y fecha de ingesta. El denominador de cada contraste incluye los valores informados que se pudieron convertir y cumplen el dominio del campo. La evidencia mide fidelidad al CSV de Transfermarkt y coherencia interna. [Consulta dbt](../dbt/analyses/football_quality.sql) · [Conteos por tabla y regla](evidencia/calidad_pset2.csv)

| Dimensión | Problema evaluado | Evidencia de la corrida | Acción y justificación |
|---|---|---|---|
| Completitud | Llave obligatoria ausente | 0 de 7.497.433 filas en las 12 tablas Bronze y 0 de 7.497.417 en las 12 Silver | Mantener las reglas de elegibilidad por tabla. El CSV desglosa el total por relación. |
| Completitud | Cobertura de importes, asistencia y país | 796 de 796 clubes Silver sin valor total, 61.524 de 175.157 transferencias Silver sin fee, 10.803 de 88.958 partidos Silver sin asistencia y 12 de 65 competiciones Silver sin país | Conservar NULL donde falta información. Un fee cero representa un importe registrado. La OBT calcula el contexto económico a partir de valoraciones individuales. |
| Completitud | Fecha de nacimiento ausente | 49 de 50.148 jugadores Silver | Aplicar la regla de elegibilidad de Gold. Se necesita la fecha para calcular la edad. |
| Precisión | Minutos, fecha, valoración o fee distintos de Bronze | 0 de 1.894.350 apariciones, 0 de 88.958 partidos, 0 de 656.295 valoraciones y 0 de 113.633 transferencias Silver, respectivamente | Mantener el valor tipado de la fuente. Auditar por separado las filas sin una correspondencia única de linaje. |
| Precisión | Victoria incompatible con el marcador | 0 de 177.916 filas de `silver.club_games` con resultado y goles conocidos | Usar el indicador de victoria, contrastado con el marcador del mismo snapshot. |
| Consistencia | Clave natural repetida | 0 de 7.497.417 filas de las 12 tablas Silver | Conservar el grano declarado por tabla. |
| Consistencia | Partido ausente o fecha distinta | 0 de 1.894.350 apariciones, 0 de 1.274.469 eventos y 0 de 3.179.016 alineaciones Silver en cada regla | Mantener la unión por partido y aplicar el corte temporal con la fecha de cada hecho. |
| Consistencia | Competición fuera de la dimensión | 14.200 de 1.893.351 participaciones de `gold.fact_player_match` con competición conocida | Contarlas en los totales deportivos y dejar sin grupo las que carecen de categoría. |
| Validez | Fecha o importe informado que no se puede convertir | 0 de 88.958 partidos y 0 de 656.301 valoraciones Bronze | Conservar los tipos de fecha y de importe definidos en Silver. |
| Validez | Estadísticas negativas, alineación fuera de dominio o fee negativo | 0 de 1.894.350 apariciones, 0 de 3.179.016 alineaciones y 0 de 113.633 transferencias Silver con la medida informada | Conservar los dominios de Silver y comprobarlos en cada perfil. |
| Validez | Minuto de evento centinela | 17.575 de 1.274.469 eventos Silver con minuto −1 y 0 de 1.274.469 con minuto menor que −1 | Conservar −1 como centinela. Los agregados de 05 usan el evento sin tomar su minuto como medida. |
| Validez | Altura atípica o valoración cero | 13 de 45.746 alturas conocidas en `gold.dim_player` fuera de 140 a 220 cm. 1 de 655.695 valoraciones de `gold.fact_player_valuation` igual a cero. | Conservar alturas para EDA. Excluir el cero como valoración inicial del target y permitirlo como candidata futura. |

La auditoría en Gold encontró 17.575 de 1.274.469 eventos con minuto −1, incluidos los 13.574 de 13.574 eventos de tanda de penaltis. [Desglose por tipo](evidencia/minutos_pset2.csv)

### Publicación y reintentos con datos de prueba

Las pruebas usaron tablas aisladas en Snowflake y el mismo bloque SQL que publica las tablas Bronze.

| Ejecución de Kestra | Prueba | Resultado |
|---|---|---|
| `6X6MHWkilmHmWLBiLmKT3v` | Error después de `SWAP` y repetición de la publicación | El primer intento falló y el segundo completó. Una nueva invocación conservó las mismas seis filas vigentes y las cinco filas de la tabla anterior. |
| `6X6MHWkilmHmWLBiLmKT3v` | Dos reemplazos del intervalo del 10 al 20 de enero de 2025 | Se incorporaron ambos extremos. Se conservaron las filas de fuera del intervalo y las de fecha ausente o inválida. |
| `3I7PcadqEx4dEw9SZZYFTP` | Publicación obsoleta después de publicar una versión posterior | Snowflake rechazó los tres intentos. El bloque de errores registró la causa y la comprobación confirmó que la versión posterior conservó su única fila. |

[Estados de las tareas](evidencia/reintentos_pset2.json) · [Código de la prueba](../tests/kestra_publication_fixture.py)

## Corridas anteriores

### Corrida en Snowflake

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

### Paridad de la OBT

La ejecución `24GUeBsic8ivBxGyyV9bQe` de Kestra cargó Bronze y construyó Silver y Gold en Docker. Spark usó el worker del servicio `spark` y publicó `GOLD.OBT_PLAYER_VALUATION`. Snowflake registró 655.694 filas, 655.694 claves distintas y 41.494 jugadores. Las fechas van del 20 de enero de 2000 al 12 de junio de 2026. El target tiene 482.988 etiquetas maduras, 18.510 provisionales y 154.196 nulos.

| Comparación con el PSet 3 | Columnas | Claves comunes | Claves exclusivas | Filas con diferencias |
|---|---:|---:|---:|---:|
| 04, extraída de los campos de auditoría de la OBT publicada | 14 | 655.694 | 0 | 0 |
| 05, exportada desde la OBT publicada | 135 | 655.694 | 0 | 0 |

El comparador verifica el orden de columnas, la unicidad y el valor de cada celda. Acepta formatos numéricos equivalentes y usa tolerancia de `1e-12` para edad, medias y medianas en coma flotante. [Comparador reproducible](../spark/compare_obt.py)

Cuatro pruebas de Spark en Docker verificaron el 30 % exacto, ambos extremos de la ventana futura, etiquetas provisionales, los cortes estrictos de los partidos, transferencias ambiguas y el contexto económico del mismo día. [Pruebas](../tests/test_player_valuation_obt.py)

El primer intento de Spark agotó memoria al representar el plan de las uniones. Materializar cada unión mediante un punto de control local permitió completar todos los conteos y publicar la OBT. La escritura distribuida posterior no dejó el archivo de datos en el directorio del driver. La exportación se cambió a lectura ordenada por particiones y escritura desde el driver que ejecuta Kestra.

Al reanudar solo la tarea de Spark con esa corrección, Kestra marcó la ejecución `SUCCESS` y capturó tres archivos. Se descargaron los CSV 04, 05 y el diccionario a `output/`. Los CSV de Kestra son idénticos byte por byte a las respectivas exportaciones verificadas de Snowflake. El diccionario sigue el orden de las 135 columnas.

### Lectura en el PSet 3

La depuración original de 06 leyó la copia exportada desde Snowflake y produjo 655.605 filas tras excluir 89. El código original de 07 produjo 108 características en una muestra de 256 observaciones usando las exportaciones Gold de la misma corrida. Pandas avisó de tipos mixtos al inferir las columnas de titularidad y capitanía. La comprobación completó. El manifiesto de 08 se leyó con 243 decisiones. [Dependencias de integración](obt_decisions.md)

### OBT ampliada para el componente local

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

El perfil histórico Silver y la formulación original del PSet 1 quedan en sus documentos de referencia. [Reporte Silver](silver_cleaning_report.md) · [Regla del PSet 1 reproducida en 10_baselines](https://github.com/iCebka/pset-3/blob/1c01a55913b23eaf12186acb6630589a521b85eb/docs/10_baselines.md#L7)
