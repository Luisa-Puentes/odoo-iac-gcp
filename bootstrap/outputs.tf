output "tfstate_bucket" {
  description = "Bucket del estado remoto (usar en terraform init del módulo infra)"
  value       = google_storage_bucket.tfstate.name
}

output "artifact_registry" {
  description = "Ruta base de las imágenes Docker"
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}

output "cloudbuild_service_account" {
  value = google_service_account.cloudbuild.email
}

output "triggers" {
  value = local.create_triggers ? [
    google_cloudbuild_trigger.plan[0].name,
    google_cloudbuild_trigger.apply[0].name,
    google_cloudbuild_trigger.destroy[0].name,
  ] : []
}
