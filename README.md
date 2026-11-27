# Odoo ERP en GCP con Terraform + CI/CD (Cloud Build)

Trabajo de Despliegue de Software (ITM). Grupo **ERP**.
Infraestructura como código para desplegar **Odoo 18 Community** en Google Cloud,
siguiendo la arquitectura de referencia de la demo de clase (allí se usó WordPress).

## Arquitectura

```
Usuario ──HTTP──► Cloud Load Balancing (IP global :80)
                        │  serverless NEG
                        ▼
                 Cloud Run: Odoo 18 (contenedor, imagen en Artifact Registry)
                   │            │                    │
       socket Cloud SQL   volumen GCS          Secret Manager
                   ▼            ▼              (clave BD, clave maestra)
        Cloud SQL PostgreSQL   Cloud Storage
        (BD relacional         (filestore de Odoo)
         gestionada)

Observabilidad (Terraform): dashboard de 6 secciones, uptime check,
métrica basada en logs, 6 alertas por correo.
CI/CD de la IaC (Opción B): GitHub ──► Cloud Build (plan en PR, apply en main, destroy manual).
Estado remoto: bucket de Cloud Storage creado en el bootstrap.
```

| Requisito del trabajo | Cómo se cumple |
|---|---|
| IaC (Terraform/Pulumi) | Terraform, módulos `bootstrap/` e `infra/` |
| Servicios contenerizados | Odoo en **Cloud Run** (imagen propia en Artifact Registry) |
| BD gestionada relacional | **Cloud SQL PostgreSQL 16** |
| Observabilidad en IaC | `infra/monitoring.tf`: dashboard, uptime check, log metric, alertas |
| CI/CD | **Opción B**: Cloud Build + GitHub (`cloudbuild/*.yaml`). Incluye además el build de la imagen (Opción A) |

> La BD en memoria (Valkey/Memorystore) es opcional en el enunciado ("relacional y/o en memoria").
> Se omitió porque Odoo no la usa de forma nativa y su costo mínimo es alto (~US$35/mes).

## Estructura

```
app/            Dockerfile y entrypoint de Odoo para Cloud Run
bootstrap/      APIs, bucket tfstate, Artifact Registry, SA y triggers de Cloud Build
infra/          Cloud Run, Cloud SQL, LB, secretos, filestore y observabilidad
cloudbuild/     Pipelines: infra-plan (PR), infra-apply (main), infra-destroy (manual)
docs/           Lista de evidencias para el informe
```

## Requisitos previos

- Proyecto de GCP con **facturación activa** y rol **Owner** (o Editor + Project IAM Admin).
  Con solo Editor el bootstrap falla al asignar permisos.
- Cuenta de GitHub y el repo creado con este código.
- Todo se ejecuta desde **Cloud Shell**, que ya trae `terraform`, `gcloud` y `git`.

## Paso a paso

### 1. Subir el código a GitHub
Crear el repositorio `odoo-iac-gcp` y subir estos archivos a la rama `main`.

### 2. Conectar GitHub con Cloud Build (una vez, en la consola)
Consola GCP → **Cloud Build → Repositorios → pestaña 1st gen → Conectar repositorio** →
GitHub (Cloud Build GitHub App) → autorizar → seleccionar el repo → Conectar
(sin crear trigger; los triggers los crea Terraform).

### 3. Bootstrap (Cloud Shell)
```bash
git clone https://github.com/<usuario>/odoo-iac-gcp.git
cd odoo-iac-gcp
terraform fmt -recursive          # deja el formato listo para el pipeline
cd bootstrap
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars             # project_id, correo, usuario y repo de GitHub
terraform init
terraform apply
```
Guardar los outputs (`tfstate_bucket`, `artifact_registry`, `triggers`).

### 4. Primer despliegue (pipeline)
Hacer cualquier commit a `main` (o en Cloud Build → Activadores → `odoo-infra-apply` → **Ejecutar**).
El pipeline construye la imagen, la sube y ejecuta `init → validate → plan → apply`.
La primera vez tarda ~15 min por Cloud SQL. Las URLs salen en el paso `outputs` del build.

### 5. Configurar Odoo
```bash
gcloud secrets versions access latest --secret=odoo-master-password   # clave maestra
```
1. Abrir la URL de Cloud Run (o la del balanceador).
2. Crear la base `erp_itm` con la clave maestra, idioma Español, sin datos demo.
3. Instalar Ventas, Inventario y Facturación.
4. Crear un usuario administrador y un usuario vendedor con permisos limitados.
5. Registrar una transacción: cliente → producto → orden de venta → factura.

### 6. Demostrar el CI/CD de la IaC
```bash
git checkout -b cambio-escalado
# ejemplo: en infra/run.tf cambiar max_instance_count = 2 por 3
git commit -am "Aumenta instancias máximas de Odoo" && git push -u origin cambio-escalado
```
Abrir un Pull Request → corre `odoo-infra-plan` (fmt, validate, plan) → hacer merge → corre `odoo-infra-apply`.

### 7. Demostrar la observabilidad
- Monitoring → Dashboards → **Odoo ERP - Observabilidad**.
- Probar una alerta (rompe la conexión a la BD fuera de Terraform):
  ```bash
  gcloud run services update odoo-erp --region us-central1 --update-env-vars DB_USER=malo
  ```
  Generar tráfico a la URL → aparecen errores 5xx, líneas ERROR y llega el correo.
- Corregir: volver a ejecutar `odoo-infra-apply`. Terraform detecta el cambio manual (drift) y lo revierte.

### 8. Destruir todo (evitar costos)
1. Cloud Build → Activadores → `odoo-infra-destroy` → **Ejecutar**.
2. En Cloud Shell: `cd bootstrap && terraform destroy`.

## Costo aproximado
Cloud SQL `db-f1-micro` y la regla del balanceador cobran por hora (aprox. US$1–2 por día en total).
Cloud Run escala a cero y queda dentro de la capa gratuita con tráfico de prueba.
**Destruir apenas se tengan las evidencias.**

## Problemas frecuentes

| Error | Causa | Solución |
|---|---|---|
| `Permission denied ... setIamPolicy` en bootstrap | Usuario con rol Editor | Pedir rol Owner o Project IAM Admin |
| `Repository mapping does not exist` al crear triggers | GitHub no conectado a Cloud Build | Hacer el paso 2 y repetir `terraform apply` |
| `constraints/sql.restrictPublicIp` | Política de la organización bloquea IP pública en Cloud SQL | Usar un proyecto sin esa política (o cambiar a IP privada con VPC) |
| `fmt -check` falla en el PR | Archivos sin formato | `terraform fmt -recursive` y nuevo commit |
| Timeout al crear la base desde la IP del balanceador | Creación lenta de la BD | Crear la base desde la URL de Cloud Run |
| Error 503 en la primera visita | Arranque en frío de Cloud Run | Esperar 20–30 s y recargar |
