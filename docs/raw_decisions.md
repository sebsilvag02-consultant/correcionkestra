# Decisiones de Raw y Bronze

El pipeline descarga los doce CSV comprimidos de Transfermarkt publicados en Cloudflare R2. Cada archivo pasa por el almacenamiento de Kestra y el stage de Snowflake. Bronze conserva el texto de origen y añade `_source_file`, `_source_row_number` y `_ingested_at` mediante `METADATA$`. Silver interpreta tipos, llaves y reglas de limpieza. [Fuente de Transfermarkt](https://github.com/dcaribou/transfermarkt-datasets)

Cada carga construye una candidata con el esquema de la tabla vigente. `COPY INTO` asocia las columnas por nombre y aborta ante un error de carga. El flujo publica la candidata con `SWAP` después de cargarla. Las rutas del stage y las candidatas incluyen el identificador de ejecución. La tabla resultante lo retiene en su comentario para comprobar la publicación durante un reintento. Los archivos de una corrida exitosa se retiran del stage. Para reproducir una carga histórica se necesita conservar la fuente.

La procedencia permite localizar registros que incumplen el contrato. El [perfil de calidad](../dbt/analyses/football_quality.sql) contrasta fechas y claves después de Silver. La diferencia entre los conteos de Bronze y Silver incluye filtros de validez y deduplicación. [Reglas Silver](decisions.md) · [Cifras verificadas](validation.md)
