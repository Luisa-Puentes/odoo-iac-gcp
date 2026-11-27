# ---------- Secret Manager ----------
resource "random_password" "db" {
  length  = 24
  special = false
}

resource "random_password" "odoo_master" {
  length  = 20
  special = false
}

resource "google_secret_manager_secret" "db_password" {
  secret_id = "${var.prefix}-db-password"
  labels    = local.labels
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db.result
}

resource "google_secret_manager_secret" "odoo_master" {
  secret_id = "${var.prefix}-master-password"
  labels    = local.labels
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "odoo_master" {
  secret      = google_secret_manager_secret.odoo_master.id
  secret_data = random_password.odoo_master.result
}

# Solo la cuenta de Cloud Run puede leer los secretos
resource "google_secret_manager_secret_iam_member" "db_password" {
  secret_id = google_secret_manager_secret.db_password.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.odoo_run.email}"
}

resource "google_secret_manager_secret_iam_member" "odoo_master" {
  secret_id = google_secret_manager_secret.odoo_master.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.odoo_run.email}"
}
