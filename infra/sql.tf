# ---------- Cloud SQL PostgreSQL (base de datos relacional gestionada) ----------
resource "random_id" "sql_suffix" {
  byte_length = 3
}

resource "google_sql_database_instance" "odoo" {
  name             = "${var.prefix}-pg-${random_id.sql_suffix.hex}"
  database_version = "POSTGRES_16"
  region           = var.region

  # false para poder hacer terraform destroy al terminar la práctica
  deletion_protection = false

  settings {
    edition           = "ENTERPRISE"
    tier              = var.db_tier
    availability_type = "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = 10
    disk_autoresize   = true
    user_labels       = local.labels

    backup_configuration {
      enabled = true
    }

    # Odoo se conecta por el conector de Cloud SQL (socket Unix),
    # no se abren redes autorizadas.
    ip_configuration {
      ipv4_enabled = true
    }

    insights_config {
      query_insights_enabled = true
    }
  }
}

# Usuario de Odoo (Odoo no permite usar el usuario "postgres").
# Los usuarios creados por la API pertenecen a cloudsqlsuperuser
# y tienen CREATEDB, necesario para que Odoo cree su base.
resource "google_sql_user" "odoo" {
  name     = "odoo"
  instance = google_sql_database_instance.odoo.name
  password = random_password.db.result
}
