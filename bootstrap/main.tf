# =====================================================================
# BOOTSTRAP: recursos base que se crean UNA sola vez desde Cloud Shell.
#  - APIs del proyecto
#  - Bucket del estado remoto de Terraform (tfstate)
#  - Artifact Registry (imágenes Docker)
#  - Cuenta de servicio de Cloud Build con sus permisos
#  - Triggers de Cloud Build conectados a GitHub (plan / apply / destroy)
# =====================================================================

terraform {
  required_version = ">= 1.6"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.20"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

data "google_project" "this" {}

locals {
  apis = [
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "compute.googleapis.com",
    "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "monitoring.googleapis.com",
    "logging.googleapis.com",
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "storage.googleapis.com",
    "servicenetworking.googleapis.com",
  ]

  cloudbuild_roles = [
    "roles/run.admin",
    "roles/cloudsql.admin",
    "roles/compute.loadBalancerAdmin",
    "roles/compute.networkAdmin",
    "roles/servicenetworking.networksAdmin",
    "roles/secretmanager.admin",
    "roles/storage.admin",
    "roles/monitoring.editor",
    "roles/logging.configWriter",
    "roles/logging.logWriter",
    "roles/iam.serviceAccountAdmin",
    "roles/iam.serviceAccountUser",
    "roles/resourcemanager.projectIamAdmin",
    "roles/artifactregistry.writer",
    "roles/serviceusage.serviceUsageConsumer",
  ]

  trigger_substitutions = {
    _REGION          = var.region
    _TF_STATE_BUCKET = google_storage_bucket.tfstate.name
    _AR_REPO         = google_artifact_registry_repository.images.repository_id
    _ALERT_EMAIL     = var.alert_email
    _PREFIX          = var.prefix
  }

  create_triggers = var.github_owner != "" && var.github_repo != ""
}

# ---------- APIs ----------
resource "google_project_service" "apis" {
  for_each           = toset(local.apis)
  service            = each.value
  disable_on_destroy = false
}

# ---------- Estado remoto de Terraform ----------
resource "google_storage_bucket" "tfstate" {
  name                        = "${var.project_id}-${var.prefix}-tfstate"
  location                    = var.region
  force_destroy               = true
  uniform_bucket_level_access = true

  versioning {
    enabled = true
  }

  depends_on = [google_project_service.apis]
}

# ---------- Artifact Registry ----------
resource "google_artifact_registry_repository" "images" {
  repository_id = "${var.prefix}-images"
  location      = var.region
  format        = "DOCKER"
  description   = "Imágenes Docker de Odoo para Cloud Run"

  depends_on = [google_project_service.apis]
}

# ---------- Cuenta de servicio de Cloud Build ----------
resource "google_service_account" "cloudbuild" {
  account_id   = "${var.prefix}-cloudbuild"
  display_name = "Cloud Build - pipelines IaC Odoo"
}

resource "google_project_iam_member" "cloudbuild" {
  for_each = toset(local.cloudbuild_roles)
  project  = var.project_id
  role     = each.value
  member   = "serviceAccount:${google_service_account.cloudbuild.email}"
}

# ---------- Triggers de Cloud Build (CI/CD de la IaC - Opción B) ----------
# Requisito previo (manual, una vez): conectar el repositorio de GitHub en
# Consola > Cloud Build > Repositorios (1st gen) > Conectar repositorio.

# 1) Pull Request hacia main -> fmt, validate y plan (no cambia nada)
resource "google_cloudbuild_trigger" "plan" {
  count           = local.create_triggers ? 1 : 0
  name            = "${var.prefix}-infra-plan"
  description     = "PR a main: terraform fmt/validate/plan"
  filename        = "cloudbuild/infra-plan.yaml"
  service_account = google_service_account.cloudbuild.id

  github {
    owner = var.github_owner
    name  = var.github_repo
    pull_request {
      branch = "^main$"
    }
  }

  substitutions = local.trigger_substitutions
  depends_on    = [google_project_iam_member.cloudbuild]
}

# 2) Push / merge a main -> build de la imagen + terraform apply
resource "google_cloudbuild_trigger" "apply" {
  count           = local.create_triggers ? 1 : 0
  name            = "${var.prefix}-infra-apply"
  description     = "Push a main: build de imagen Odoo + terraform apply"
  filename        = "cloudbuild/infra-apply.yaml"
  service_account = google_service_account.cloudbuild.id

  github {
    owner = var.github_owner
    name  = var.github_repo
    push {
      branch = "^main$"
    }
  }

  substitutions = local.trigger_substitutions
  depends_on    = [google_project_iam_member.cloudbuild]
}

# 3) Manual -> terraform destroy (para apagar todo y no generar costos)
resource "google_cloudbuild_trigger" "destroy" {
  count           = local.create_triggers ? 1 : 0
  name            = "${var.prefix}-infra-destroy"
  description     = "Manual: terraform destroy de la infraestructura"
  service_account = google_service_account.cloudbuild.id

  source_to_build {
    uri       = "https://github.com/${var.github_owner}/${var.github_repo}"
    ref       = "refs/heads/main"
    repo_type = "GITHUB"
  }

  git_file_source {
    path      = "cloudbuild/infra-destroy.yaml"
    uri       = "https://github.com/${var.github_owner}/${var.github_repo}"
    revision  = "refs/heads/main"
    repo_type = "GITHUB"
  }

  substitutions = local.trigger_substitutions
  depends_on    = [google_project_iam_member.cloudbuild]
}
