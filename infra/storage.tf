# ---------- Filestore de Odoo (adjuntos, sesiones, assets) ----------
# Cloud Run no tiene disco persistente; el directorio /var/lib/odoo
# se monta sobre este bucket para que los archivos sobrevivan a los reinicios.
resource "google_storage_bucket" "filestore" {
  name                        = "${var.project_id}-${var.prefix}-filestore"
  location                    = var.region
  force_destroy               = true
  uniform_bucket_level_access = true
  labels                      = local.labels
}

resource "google_storage_bucket_iam_member" "filestore" {
  bucket = google_storage_bucket.filestore.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.odoo_run.email}"
}
