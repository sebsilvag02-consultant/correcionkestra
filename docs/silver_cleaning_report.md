# Reporte de limpieza de las 12 tablas Silver

## 1. Objetivo y alcance

Este documento explica, de manera resumida y fácil de consultar, cómo se
limpiaron las 12 fuentes de Transfermarkt al pasar de Bronze a las entidades
base de Silver.

Los conteos corresponden al **snapshot auditado y validado el 3 de octubre de
2026**. Bronze es append-only y puede contener varias versiones físicas de un
mismo archivo; por eso, la columna **Bronze** de este reporte representa las
filas de la versión seleccionada por el manifiesto de Silver, no la suma de todo
el histórico almacenado en las tablas `*_RAW`.

Fuentes de referencia:

- [Contrato Bronze a Silver](silver_transfermarkt.md)
- [Contrato consolidado de las salidas Silver](silver_contract.md)
- [Evidencia de implementación y validación](silver_implementation_progress.md)
- [Macros de limpieza](../dbt/macros/transfermarkt_cleaning.sql)
- [Macros de clasificación y aceptación](../dbt/macros/transfermarkt_classification.sql)

## 2. Resumen ejecutivo

El proceso aplicado fue:

```text
Bronze *_RAW
    -> selección de una versión auditada por fuente
    -> staging: limpieza de texto y conversión de tipos
    -> clasificación: aceptada, duplicada o rechazada
    -> Silver base_tm__*
                 \-> base_tm__quarantine, si la fila es rechazada
```

Resultado del snapshot validado:

- **7.497.433 filas** leídas de las 12 versiones Bronze seleccionadas.
- **7.497.433 filas** aceptadas en las 12 entidades base Silver.
- **0 duplicados idénticos** descartados.
- **0 filas rechazadas**.
- **0 filas en cuarentena**.

Esto no significa que Silver acepte cualquier dato. Significa que las versiones
probadas cumplieron las reglas. Una captura futura puede producir duplicados o
filas en cuarentena.

## 3. Comparación de filas Bronze y Silver

| # | Fuente | Tabla Bronze | Tabla Silver | Grain o clave esperada | Filas Bronze seleccionadas | Filas Silver aceptadas | Diferencia | Retención |
|---:|---|---|---|---|---:|---:|---:|---:|
| 1 | Jugadores | `PLAYERS_RAW` | `base_tm__players` | `player_id` | 50.149 | 50.149 | 0 | 100 % |
| 2 | Valoraciones | `PLAYER_VALUATIONS_RAW` | `base_tm__player_valuations` | (`player_id`, `valuation_date`) | 656.301 | 656.301 | 0 | 100 % |
| 3 | Selecciones | `NATIONAL_TEAMS_RAW` | `base_tm__national_teams` | `national_team_id` | 124 | 124 | 0 | 100 % |
| 4 | Países | `COUNTRIES_RAW` | `base_tm__countries` | `country_id` | 124 | 124 | 0 | 100 % |
| 5 | Partidos | `GAMES_RAW` | `base_tm__games` | `game_id` | 88.958 | 88.958 | 0 | 100 % |
| 6 | Competiciones | `COMPETITIONS_RAW` | `base_tm__competitions` | `competition_id` | 65 | 65 | 0 | 100 % |
| 7 | Clubes | `CLUBS_RAW` | `base_tm__clubs` | `club_id` | 796 | 796 | 0 | 100 % |
| 8 | Apariciones | `APPEARANCES_RAW` | `base_tm__appearances` | `appearance_id` | 1.894.350 | 1.894.350 | 0 | 100 % |
| 9 | Club por partido | `CLUB_GAMES_RAW` | `base_tm__club_games` | (`game_id`, `club_id`) | 177.916 | 177.916 | 0 | 100 % |
| 10 | Transferencias | `TRANSFERS_RAW` | `base_tm__transfers` | huella del registro, sin ID sintético | 175.165 | 175.165 | 0 | 100 % |
| 11 | Eventos de partido | `GAME_EVENTS_RAW` | `base_tm__game_events` | `game_event_id` | 1.274.469 | 1.274.469 | 0 | 100 % |
| 12 | Alineaciones | `GAME_LINEUPS_RAW` | `base_tm__game_lineups` | `game_lineup_id` | 3.179.016 | 3.179.016 | 0 | 100 % |
| **Total** | **12 fuentes** |  |  |  | **7.497.433** | **7.497.433** | **0** | **100 %** |

La igualdad entre Bronze y Silver en esta ejecución se explica porque no se
detectaron duplicados ni registros inválidos. La reconciliación siempre debe
cumplir:

```text
filas_entrada = filas_aceptadas + duplicados_idénticos + filas_rechazadas
```

## 4. Políticas generales de limpieza

### 4.1 Textos y valores vacíos

- Se eliminaron espacios al inicio y al final con `TRIM`.
- Una cadena vacía se convirtió en `NULL`.
- Las categorías se normalizaron a minúsculas cuando correspondía.
- Códigos como país o confederación se normalizaron a mayúsculas.
- El registro original se conservó en `RAW_RECORD` para auditoría.

### 4.2 Tipos de datos

- IDs y conteos numéricos se convirtieron a `NUMBER(38,0)`.
- Fechas se convirtieron con `TRY_TO_DATE`.
- Decimales e importes se convirtieron con `TRY_TO_DECIMAL`.
- Booleanos observados como `0/1` o `true/false` se convirtieron explícitamente.
- Los IDs realmente alfanuméricos, como `competition_id`, permanecieron como
  texto.

Las funciones `TRY_*` producen `NULL` cuando un valor no puede convertirse. La
fila se envía a cuarentena únicamente cuando el clasificador de esa tabla tiene
una regla explícita para el campo. Por eso se distingue entre campos críticos y
opcionales.

### 4.3 Datos faltantes

- No se usaron media, mediana, moda ni imputación estadística.
- Un importe ausente no se reemplazó por cero.
- Cero se conservó solamente cuando estaba informado por la fuente.
- Un campo opcional ausente permaneció como `NULL`.
- Una clave o fecha indispensable para el grain provocaría el rechazo de la
  fila.
- Los metadatos de captura ausentes permanecieron `NULL`; no se sustituyeron
  con fechas de partidos ni con `silver_processed_at`.

### 4.4 Duplicados y cuarentena

- Registros completamente idénticos se deduplican de forma determinista usando
  la posición original en el archivo.
- Si una misma clave contiene registros diferentes, todos se rechazan como
  `conflicting_duplicate_key`; no se escoge un ganador arbitrario.
- Las valoraciones conservan toda la historia y solo deduplican la clave
  completa (`player_id`, `valuation_date`).
- Las transferencias no reciben un ID inventado: se usa la huella SHA-256 del
  registro para detectar duplicados idénticos.
- Las filas rechazadas, sus motivos y el registro Bronze original se guardan en
  `base_tm__quarantine`.

## 5. Limpieza aplicada por tabla

### 5.1 `players` — jugadores

**Campos indispensables:** `player_id` y nombre del jugador. Si están ausentes
o el ID no es numérico, la fila se rechaza.

Tratamiento aplicado:

- IDs, temporadas, altura, partidos internacionales, goles e importes se
  convirtieron a tipos numéricos.
- Fechas de nacimiento y fin de contrato se convirtieron a fecha.
- El pie preferido se normalizó a `left`, `right` o `both`.
- Fechas de nacimiento futuras, alturas no positivas, estadísticas negativas e
  importes negativos se consideran inválidos.
- Los valores de posición se normalizaron mediante un catálogo versionado; el
  literal `Missing` se transformó en `NULL`.
- Club actual, selección, nacimiento, ciudadanía, agente, contrato, altura y
  valores de mercado pueden permanecer `NULL`.
- No se dedujo club, país o selección desde otros campos.

### 5.2 `player_valuations` — valoraciones históricas

**Campos indispensables:** `player_id`, `valuation_date` y
`market_value_eur`. Si alguno falta o no puede convertirse, la fila se rechaza.

Tratamiento aplicado:

- Se conservaron todas las fechas de valoración; no se seleccionó solamente la
  última por jugador.
- El valor se almacenó en euros como `NUMBER(38,2)`.
- Un valor negativo se rechaza; cero es un valor válido.
- El club y la competición informados junto con la valoración pueden quedar
  `NULL`.
- No se reconstruyó un club histórico cuando la fuente no lo garantiza.

### 5.3 `national_teams` — selecciones nacionales

**Campos indispensables:** `national_team_id`, nombre y `country_id`.

Tratamiento aplicado:

- Códigos y confederación se normalizaron a mayúsculas.
- Tamaño, edad, extranjeros, valor total, ranking y temporada se convirtieron a
  tipos numéricos.
- Se rechazan porcentajes fuera de 0–100, conteos negativos, valor total
  negativo y ranking informado menor que uno.
- Código, entrenador, ranking, métricas de plantilla y valor total pueden
  permanecer `NULL`.
- Un valor total ausente no se reemplazó por cero.

### 5.4 `countries` — países

**Campos indispensables:** `country_id` y `country_name`.

Tratamiento aplicado:

- Código y confederación se normalizaron a mayúsculas.
- Totales de clubes/jugadores y edad promedio se convirtieron a números.
- Valores negativos en totales o edad se consideran inválidos.
- Código, confederación, totales, edad y URL pueden permanecer `NULL`.

### 5.5 `games` — partidos

**Campos indispensables:** `game_id`, `competition_id`, `game_date`,
`home_club_id` y `away_club_id`.

Tratamiento aplicado:

- La fecha del partido se mantuvo separada de las fechas de captura y proceso.
- IDs, temporada, goles, posiciones y asistencia se convirtieron a números.
- Se rechazan partidos con el mismo ID en ambos lados, marcadores negativos o
  asistencia negativa.
- Manager, posición, formación, estadio, árbitro, asistencia y nombres pueden
  permanecer `NULL`.
- Los goles no se imputan. En la captura validada estaban completos; las tablas
  finales tienen pruebas `not_null` para detectar una captura futura incompleta.

### 5.6 `competitions` — competiciones

**Campos indispensables:** `competition_id` y `competition_name`.

Tratamiento aplicado:

- `competition_id` se mantuvo como texto porque es alfanumérico.
- Código y confederación se normalizaron a mayúsculas.
- Tipo y subtipo se normalizaron a minúsculas.
- Un total de clubes negativo se considera inválido.
- País, tipo, subtipo, código doméstico, confederación, total de clubes y URL
  pueden permanecer `NULL`.

### 5.7 `clubs` — clubes

**Campos indispensables:** `club_id` y `club_name`.

Tratamiento aplicado:

- Plantilla, edad, extranjeros, jugadores de selección y capacidad del estadio
  se convirtieron a números.
- Se validaron conteos no negativos y porcentajes entre 0 y 100.
- `total_market_value` se convirtió a euros cuando estaba informado. En el
  snapshot validado estaba vacío en los 796 clubes y se conservó como `NULL`.
- `net_transfer_record` se convirtió desde textos como `+€500k`, `+€2.50m` o
  `€-2.00m` a euros.
- Un saldo neto negativo es válido; no significa que el dato sea incorrecto.
- Valor, plantilla, edad, estadio, entrenador y saldo pueden permanecer `NULL`.

### 5.8 `appearances` — participación de un jugador en un partido

**Campos indispensables:** `appearance_id`, `game_id`, `player_id` y
`appearance_date`.

Tratamiento aplicado:

- IDs, tarjetas, goles, asistencias y minutos se convirtieron a números.
- Se rechazan estadísticas negativas.
- Club representado, club actual, competición, nombre y estadísticas pueden
  permanecer `NULL`.
- Goles, asistencias, tarjetas o minutos faltantes no se reemplazan por cero.
- Se mantiene separado el club representado en el partido del club actual del
  jugador.

### 5.9 `club_games` — perspectiva de un club en un partido

**Campos indispensables:** `game_id`, `club_id`, `opponent_id` y `hosting`.

Tratamiento aplicado:

- `hosting` se normalizó a `home` o `away`.
- `is_win` se convirtió explícitamente a booleano.
- Se rechaza una fila si club y oponente son iguales, si el marcador es negativo
  o si un `is_win` informado no es interpretable.
- Goles, posiciones, managers e `is_win` pueden permanecer `NULL`.
- Si faltan goles, un resultado derivado posterior se clasifica como `unknown`;
  no se inventa un empate ni una derrota.

### 5.10 `transfers` — transferencias

**Campos indispensables:** `player_id` y `transfer_date`.

Tratamiento aplicado:

- IDs de origen/destino e importes se convirtieron a números.
- Club origen y destino pueden faltar en movimientos sin club.
- Una tarifa o valor de mercado ausente permanece `NULL`.
- Los importes negativos se rechazan; cero se conserva si fue informado.
- Como la fuente no aporta un `transfer_id` confiable, no se inventó una clave.
  Los duplicados idénticos se identifican con la huella del registro completo.

### 5.11 `game_events` — eventos de partido

**Campos indispensables:** `game_event_id`, `game_id`, `event_date` y tipo de
evento.

Tratamiento aplicado:

- Fecha, partido, minuto, club y jugadores se convirtieron a sus tipos.
- El valor especial observado `minute=-1` se transformó en `NULL`, manteniendo
  `-1` en `RAW_RECORD` para auditoría.
- Otros minutos negativos o minutos no interpretables se rechazan.
- Los tipos se normalizaron mediante un catálogo versionado, por ejemplo
  `Goals` a `goal` y `Cards` a `card`.
- Minuto, club, jugador, descripción, asistencia y jugador entrante pueden
  permanecer `NULL`.

### 5.12 `game_lineups` — alineaciones

**Campos indispensables:** `game_lineup_id`, `game_id`, `player_id`, `club_id`,
fecha y tipo de alineación.

Tratamiento aplicado:

- El campo fuente `game_lineups_id` se renombró a `game_lineup_id`.
- `team_captain` se convirtió explícitamente a booleano.
- Los tipos se normalizaron mediante catálogo: `starting_lineup` a `starter` y
  `substitutes` a `substitute`.
- Un valor de capitán vacío permanece `NULL`; un valor informado pero no
  interpretable provoca rechazo.
- Nombre, posición, dorsal y condición de capitán pueden permanecer `NULL`.

## 6. Cómo interpretar que Bronze y Silver tengan el mismo número de filas

Que las 12 tablas tengan retención del 100 % no implica que todos sus campos
estén completos. Significa que:

1. las claves y campos críticos del snapshot cumplieron las reglas;
2. no hubo duplicados idénticos ni claves conflictivas;
3. los faltantes observados estaban en campos permitidos como opcionales; y
4. dichos faltantes se conservaron como `NULL`, sin inventar valores.

Ejemplos relevantes:

- `clubs.total_market_value`: 0 de 796 valores informados; permaneció `NULL`.
- `players.market_value_in_eur`: 41.528 de 50.149 valores informados; los demás
  permanecieron `NULL`.
- `national_teams.total_market_value`: 120 de 124 valores informados.
- `transfers.transfer_fee`: 113.639 de 175.165 valores informados.
- `transfers.market_value_in_eur`: 107.005 de 175.165 valores informados.

Por esta razón, el conteo de filas debe revisarse junto con la cobertura de las
columnas y la tabla de cuarentena.

## 7. Conclusión

La limpieza Silver priorizó tres principios:

1. **Trazabilidad:** conservar el registro original, checksum, ejecución y
   versión Bronze.
2. **No inventar información:** los faltantes opcionales permanecen `NULL` y no
   se convierten automáticamente en cero.
3. **Proteger el grain:** claves ausentes, duplicados conflictivos y valores que
   incumplen reglas críticas se separan en cuarentena.

En el snapshot validado, las 12 fuentes conservaron sus 7.497.433 filas y no
produjeron rechazos. Este resultado debe volver a medirse en cada nueva versión
de los archivos.
