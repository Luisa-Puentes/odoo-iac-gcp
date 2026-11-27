# Evidencias para el informe (capturas)

## Código
- [ ] Repositorio en GitHub con la estructura de carpetas
- [ ] `infra/run.tf`, `infra/sql.tf`, `infra/monitoring.tf` y `cloudbuild/infra-apply.yaml` abiertos

## Bootstrap
- [ ] Repositorio conectado en Cloud Build (1st gen)
- [ ] `terraform apply` del bootstrap terminado (outputs)
- [ ] Bucket del tfstate en Cloud Storage
- [ ] Artifact Registry con la imagen de Odoo
- [ ] Los 3 activadores en Cloud Build

## Pipeline (CI/CD de la IaC)
- [ ] Build exitoso de `odoo-infra-apply`, con todos los pasos en verde
- [ ] Log del paso `apply` ("Apply complete! Resources: N added")
- [ ] Pull Request en GitHub con el check de Cloud Build
- [ ] Log del paso `plan` del PR
- [ ] Build del merge aplicando el cambio

## Infraestructura creada
- [ ] Cloud Run: servicio `odoo-erp`, revisiones y variables (secretos referenciados)
- [ ] Cloud SQL: instancia PostgreSQL
- [ ] Secret Manager: los 2 secretos
- [ ] Balanceador de carga con su IP

## Aplicación
- [ ] Creación de la base `erp_itm`
- [ ] Login como administrador y como vendedor
- [ ] Transacción: orden de venta confirmada y factura generada

## Observabilidad
- [ ] Dashboard con sus 6 secciones
- [ ] Uptime check en verde
- [ ] Las 6 políticas de alerta
- [ ] Incidente abierto durante la prueba de falla y correo recibido
- [ ] Incidente cerrado después de la corrección

## Cierre
- [ ] Build de `odoo-infra-destroy` exitoso
- [ ] Tabla de errores encontrados y cómo se solucionaron
