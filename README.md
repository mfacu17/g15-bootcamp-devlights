# Bike Store — Trabajo Final

Proyecto Final del **Bootcamp de Data & Cloud**, que implementa una arquitectura Medallion containerizada (`Raw` → `Bronze` → `Silver` → `Gold / Modelo Estrella`) sobre el dataset relacional **Bike Store**.

> **Estado actual:** La **Fase 1** (ETL containerizado en PySpark) y la **Fase 2A** (creación e ingesta automatizada del esquema transaccional `oltp` en PostgreSQL) están completas y validadas. El Modelo Estrella (`dw`), los tableros en Metabase y el despliegue en AWS (`S3` + `EC2`) se incorporarán en los próximos commits.

---

## Estructura del Proyecto

```text
g15-bootcamp-devlights/
├── data/                        # Capas locales del Data Lake (ignoradas por Git)
│   ├── raw/                     # Archivos CSV originales (9 tablas)
│   ├── bronze/                  # Archivos Parquet con anomalías controladas
│   └── silver/                  # Archivos CSV limpios, estandarizados y validados
├── etl/
│   ├── 01_ingest_bronze.py      # Ingesta Raw CSV -> Bronze Parquet + inyección de ruido
│   └── 02_clean_silver.py       # Limpieza Bronze Parquet -> Silver CSV + validación de KPIs
├── sql/
│   └── 01_create_oltp.sql       # Creación del esquema OLTP normalizado e ingesta desde Silver
├── .env.example                 # Plantilla de variables de entorno
├── .gitignore                   # Excluye data/ local y secretos (.env)
├── docker-compose.yml           # Orquestación multi-servicio (Postgres, db-init, pgAdmin, Metabase, Spark)
├── Dockerfile.etl               # Definición de imagen Docker con PySpark 3.5.3
└── README.md
```

---

## Arquitectura del Pipeline

### Fase 1: PySpark ETL (`etl/`)
Procesa las 9 tablas relacionales (`brands`, `categories`, `customers`, `order_items`, `orders`, `products`, `staffs`, `stocks`, `stores`) dentro de un contenedor aislado de Docker:

1. **Capa Raw (`data/raw/`):** Tablas CSV originales provenientes del dataset *Bike Store Sample Database*.
2. **Capa Bronze (`etl/01_ingest_bronze.py`):** Lee los CSV originales y los persiste en formato Parquet dentro de `data/bronze/`, inyectando anomalías controladas para simular fuentes operacionales sucias:
   - Espacios en blanco al inicio, al final y duplicados internos (`customers`, `products`, `brands`, `categories`, `stores`, `staffs`).
   - Inconsistencias de mayúsculas y minúsculas (*casing*) en nombres, apellidos, ciudades, estados y correos electrónicos.
   - Formatos de fecha mixtos (`yyyy-MM-dd`, `dd/MM/yyyy`, `yyyy/MM/dd`) en `orders`.
   - Registros completamente nulos (`all-null`) y ~4 % de filas duplicadas exactas en tablas transaccionales y maestras.
3. **Capa Silver (`etl/02_clean_silver.py`):** Limpia y estandariza los Parquet de Bronze generando un único CSV limpio por tabla en `data/silver/`:
   - Elimina filas completamente nulas preservando los nulos parciales legítimos (`customers.phone`, `orders.shipped_date`, `staffs.manager_id`).
   - Recorta espacios sobrantes (`trim`) y colapsa espacios internos múltiples mediante expresiones regulares.
   - Estandariza el *casing* (`UPPER` para `state`, `lower` para `email`, `InitCap` para `first_name`, `last_name` y `city`).
   - Unifica los formatos de fecha mixtos al estándar ISO `yyyy-MM-dd`.
   - Castea identificadores y métricas numéricas a sus tipos de esquema exactos y elimina duplicados.
   - Ejecuta validaciones automáticas (`assert`) verificando la recuperación exacta del volumen de filas respecto a `raw` y la reconciliación financiera (**7.078 unidades vendidas** y **$7.689.116,56 de facturación neta**).

### Fase 2A: Esquema Transaccional OLTP (`sql/01_create_oltp.sql`)
- Crea el esquema normalizado `oltp` en PostgreSQL 16 con sus 9 tablas, claves primarias, claves foráneas y restricciones de integridad (`CHECK`, `UNIQUE`, `NOT NULL`).
- Ingesta los CSV limpios desde `data/silver/` mediante `COPY` respetando el orden topológico de dependencias.
- Ejecuta consultas finales de verificación de conteo por tabla y reconciliación de KPIs financieros.

---

## Prerrequisitos

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (con Docker Compose v2).
- Archivos CSV del dataset Bike Store (no versionados en Git por `.gitignore`):
  - Si vas a levantar los contenedores de base de datos y BI sin correr el ETL, necesitás los 9 CSV ya limpios en `data/silver/`.
  - Si vas a ejecutar el pipeline ETL completo desde cero, necesitás los 9 CSV crudos en `data/raw/`.

---

## Cómo Replicar el Entorno Localmente

### 1. Clonar el repositorio y configurar variables de entorno

```bash
git clone https://github.com/mfacu17/g15-bootcamp-devlights.git
cd g15-bootcamp-devlights
cp .env.example .env
```

Editá el archivo `.env` con tus credenciales locales (nunca subas `.env` al repositorio).

---

### 2. Levantar los servicios e inicializar la base de datos (`oltp`)

Los servicios `spark-etl` y `db-init` están aislados bajo perfiles opcionales (`etl` e `init`), por lo que el arranque diario levanta únicamente PostgreSQL, pgAdmin y Metabase sin sobreescribir los datos existentes:

1. **Colocá los 9 CSV limpios dentro de `data/silver/`** (el volumen se monta automáticamente en PostgreSQL en `/data/silver`).
2. **Levantá los contenedores en segundo plano:**
   ```bash
   docker compose up -d
   ```
3. **Cargá el esquema `oltp` en PostgreSQL** (ejecutar únicamente la primera vez o cuando quieras reiniciar los datos desde cero):
   ```bash
   docker compose --profile init run --rm db-init
   ```
   Salida esperada al finalizar:
   ```text
    total_units_sold | net_revenue
   ------------------+-------------
                7078 |  7689116.56
   ```
4. **Verificá que los tres servicios principales estén activos:**
   ```bash
   docker compose ps
   ```

#### Accesos locales por defecto
- **pgAdmin:** `http://localhost:8080` (ingresar con `PGADMIN_DEFAULT_EMAIL` y `PGADMIN_DEFAULT_PASSWORD` definidos en `.env`; al registrar el servidor usar `Host: postgres`, `Port: 5432`).
- **Metabase:** `http://localhost:3000`
- **PostgreSQL (cliente externo):** `localhost:5432`

Para detener los contenedores conservando los volúmenes persistentes (`pgdata`, `pgadmin_data`, `metabase_data`):
```bash
docker compose down
```

---

### 3. (Opcional) Reejecutar el pipeline ETL desde `raw`

Si necesitás regenerar las capas `bronze` y `silver` a partir de los 9 CSV crudos ubicados en `data/raw/` (`brands.csv`, `categories.csv`, `customers.csv`, `order_items.csv`, `orders.csv`, `products.csv`, `staffs.csv`, `stocks.csv`, `stores.csv`):

1. **Construir la imagen de PySpark ETL (solo la primera vez):**
   ```bash
   docker compose --profile etl build spark-etl
   ```

2. **Ejecutar la ingesta a capa Bronze:**
   ```bash
   docker compose --profile etl run --rm spark-etl python etl/01_ingest_bronze.py
   ```

3. **Ejecutar la limpieza a capa Silver y la validación automática de KPIs:**
   ```bash
   docker compose --profile etl run --rm spark-etl python etl/02_clean_silver.py
   ```
   Salida esperada al finalizar:
   ```text
   [KPI VALIDATION OK] Units=7078 | Net Revenue=$7,689,116.56
   ```