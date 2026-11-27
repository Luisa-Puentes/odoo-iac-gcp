# =====================================================================
# INFRA: Odoo 18 Community en GCP
#   Usuario -> Load Balancer HTTP -> Cloud Run (Odoo, contenedor)
#                                     |-> Cloud SQL PostgreSQL (BD relacional gestionada)
#                                     |-> Cloud Storage (filestore de Odoo)
#                                     |-> Secret Manager (contraseñas)
#   Observabilidad: dashboard, uptime check, log metric y alertas (monitoring.tf)
# =====================================================================

locals {
  labels = {
    app        = "odoo"
    managed_by = "terraform"
    curso      = "despliegue-software-itm"
  }
}

# Cuenta de servicio con la que corre Odoo en Cloud Run
resource "google_service_account" "odoo_run" {
  account_id   = "${var.prefix}-run"
  display_name = "Odoo - Cloud Run runtime"
}

resource "google_project_iam_member" "odoo_run" {
  for_each = toset([
    "roles/cloudsql.client",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.odoo_run.email}"
}
