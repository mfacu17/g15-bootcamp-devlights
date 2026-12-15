# Bikelytics - Bike Store Data & y BI Pipeline

Proyecto Final del **Bootcamp de Data & Cloud**, que implementa una arquitectura Medallion containerizada (`Raw` → `Bronze` → `Silver` → `Gold / Esquema Constelación`) sobre el dataset relacional **Bike Store**, con visualización interactiva en **Metabase** y despliegue en la nube sobre **AWS**.

> **Estado actual:** Completo y desplegado de punta a punta - Incluye el pipeline ETL en PySpark, la base transaccional, el Data Warehouse dimensional, el dashboard interactivo en Metabase y la arquitectura productiva en AWS (S3 + EC2 + Docker Compose).

---

## Estructura del Proyecto

```text
g15-bootcamp-devlights/
├── bi/
│   └── metabase/
│       ├── filters/                     # Queries auxiliares para filtros globales
│       ├── tab1_resumen_ejecutivo/      # KPIs comerciales, evolución mensual y participación por sucursal
│       ├── tab2_productos_y_precios/    # Rendimiento por categoría, marca, gama de precios y Top N productos
│       ├── tab3_logistica_e_inventario/ # Valorización de stock, alertas de reposición, treemap y SLA de envíos
│       └── tab4_clientes_y_vendedores/  # Top 10 clientes por LTV, adquisición mensual y desempeño comercial
├── data/                                # Capas locales del Data Lake (ignoradas por Git)
│   ├── raw/                             # Archivos CSV originales (9 tablas)
│   ├── bronze/                          # Archivos Parquet con anomalías controladas
│   └── silver/                          # Archivos CSV limpios, estandarizados y validados
├── etl/
│   ├── 01_ingest_bronze.py              # Ingesta Raw CSV -> Bronze Parquet + inyección de ruido
│   └── 02_clean_silver.py               # Limpieza Bronze Parquet -> Silver CSV + validación de KPIs
├── sql/
│   ├── 01_create_oltp.sql               # Creación del esquema OLTP normalizado e ingesta desde Silver
│   └── 02_create_dw.sql                 # Creación y carga del Data Warehouse (esquema constelación dw)
├── .env.example                         # Plantilla de variables de entorno
├── .gitignore                           # Excluye data/ local y secretos (.env)
├── docker-compose.yml                   # Orquestación multi-servicio (Postgres, db-init, pgAdmin, Metabase, Spark)
├── Dockerfile.etl                       # Definición de imagen Docker con PySpark 3.5.3
└── README.md

```

---

## Stack Tecnológico

| Categoría | Herramienta / Servicio | Rol en el proyecto |
| :--- | :--- | :--- |
| **Nube (AWS)** | **Amazon EC2 y S3** | Infraestructura virtual para ejecutar los servicios de forma remota (EC2) y Data Lake para las capas Bronze y Silver (S3). |
| **Contenedores** | **Docker & Docker Compose** | Contenerización y despliegue reproducible de PostgreSQL, pgAdmin, Metabase y PySpark tanto en local como en EC2. |
| **Procesamiento (ETL)** | **Python y PySpark** | Ingesta, limpieza, validación y transformación de datos desde las fuentes originales. |
| **Base de datos** | **PostgreSQL (y pgAdmin)** | Motor relacional para la base operativa (`oltp`) y el Data Warehouse analítico (`dw`), administrado mediante pgAdmin. |
| **Visualización (BI)** | **Metabase** | Desarrollo del dashboard interactivo, filtros transversales y control de acceso por roles (RBAC). |
| **Control de versiones** | **Git y GitHub** | Versionado de scripts (PySpark y SQL), trabajo colaborativo y documentación técnica. |

---

---

## Arquitectura del Pipeline

<img width="1263" height="612" alt="arquitectura - bikelytics" src="https://github.com/user-attachments/assets/e84397e1-083e-42d8-8173-fe8e0d899058" />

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

### Fase 2B: Data Warehouse — Capa Gold (`sql/02_create_dw.sql`)
Construye el esquema analítico `dw` bajo un **esquema constelación (*Galaxy Schema*)** optimizado para consultas de BI:

- **Tablas de hechos:**
  - `fact_sales` *(transaccional)*: granularidad a nivel de ítem por pedido. Unifica cabecera y detalle (`orders` + `order_items`) y precalcula medidas comerciales (`gross_amount`, `discount_amount`, `net_amount`) y logísticas (`days_to_ship`, `delivery_delay_days`, `is_shipped_on_time`).
  - `fact_inventory` *(snapshot)*: fotografía del stock actual por producto y sucursal (`quantity_on_hand` y `estimated_retail_value` a precio de lista).
- **Dimensiones:**
  - `dim_date`: implementada como *Role-Playing Dimension* (referenciada por `order_date_key`, `required_date_key` y `shipped_date_key`), incluyendo `month_label` para visualización ordenada en filtros.
  - `dim_product` *(conformada)*: desnormaliza `brand_name` y `category_name` y se comparte entre `fact_sales` y `fact_inventory`.
  - `dim_store` *(conformada)*: compartida entre `fact_sales` y `fact_inventory` para análisis comercial, logístico y de stock por sucursal.
  - `dim_customer`: atributos descriptivos para análisis de cartera, adquisición y LTV.
  - `dim_staff`: aplana la jerarquía organizacional incorporando `full_name` y `manager_name` sin necesidad de *auto-joins*.

### Fase 3: Business Intelligence (`bi/metabase/`)
El dashboard en **Metabase** sigue un enfoque **top-down** organizado en 4 pestañas temáticas, bajo reglas de negocio unificadas (exclusión de órdenes rechazadas `order_status <> 3` en métricas comerciales y órdenes despachadas en métricas de SLA):

1. **Resumen ejecutivo:** KPIs globales (órdenes válidas, unidades vendidas, facturación bruta, ingreso neto y ticket promedio), evolución mensual y participación por sucursal.
2. **Productos y precios:** análisis por categoría (combo ingresos vs. unidades), ranking por marca, rendimiento por gama de precio (*Económica*, *Media*, *Alta* y *Premium*) y tabla dinámica *Top N* modelos.
3. **Logística e inventario:** valorización del stock, alertas interactivas de stock bajo con *drill-through* al detalle de artículos, *treemap* por categoría, días promedio de despacho y cumplimiento de SLA.
4. **Clientes y vendedores:** *Top 10* clientes por LTV, adquisición mensual de nuevos clientes y desempeño del equipo comercial contrastando ingresos frente a descuentos promedio aplicados.

Incluye barra de filtros transversales y control de acceso basado en roles (**RBAC**) con un grupo de solo lectura para usuarios consumidores.

### Fase 4: Despliegue en la Nube (AWS)
- **Amazon S3:** aloja el Data Lake con las capas `Bronze` y `Silver`.
- **Amazon EC2:** instancia Linux donde se ejecutan mediante **Docker Compose** los contenedores de PostgreSQL (`oltp` + `dw`), PySpark ETL y Metabase, exponiendo el dashboard en el puerto `3000`.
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
