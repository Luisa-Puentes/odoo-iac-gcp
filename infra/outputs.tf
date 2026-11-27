output "odoo_url_cloud_run" {
  description = "URL HTTPS directa de Cloud Run"
  value       = google_cloud_run_v2_service.odoo.uri
}

output "odoo_url_load_balancer" {
  description = "URL pública por el balanceador (tarda ~5 min en propagarse)"
  value       = var.enable_load_balancer ? "http://${google_compute_global_address.lb[0].address}" : null
}

output "cloud_sql_instance" {
  value = google_sql_database_instance.odoo.connection_name
}

output "master_password_secret" {
  description = "Ver la clave maestra: gcloud secrets versions access latest --secret=<este valor>"
  value       = google_secret_manager_secret.odoo_master.secret_id
}

output "dashboard_url" {
  value = "https://console.cloud.google.com/monitoring/dashboards/builder/${element(split("/", google_monitoring_dashboard.odoo.id), length(split("/", google_monitoring_dashboard.odoo.id)) - 1)}?project=${var.project_id}"
}
