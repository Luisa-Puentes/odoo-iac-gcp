# ---------- Cloud Run: Odoo contenerizado ----------
resource "google_cloud_run_v2_service" "odoo" {
  name                = "${var.prefix}-erp"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false
  labels              = local.labels

  # Acceso público sin usar allUsers (evita la política de dominio restringido)
  invoker_iam_disabled = true

  template {
    service_account                  = google_service_account.odoo_run.email
    execution_environment            = "EXECUTION_ENVIRONMENT_GEN2"
    timeout                          = "900s" # crear la base de datos de Odoo tarda 1-3 min
    max_instance_request_concurrency = 40

    scaling {
      min_instance_count = 0 # escala a cero: no cobra CPU cuando no hay tráfico
      max_instance_count = 2
    }

    # Direct VPC egress: Cloud Run llega a la IP privada de Cloud SQL
    vpc_access {
      network_interfaces {
        network    = google_compute_network.odoo.id
        subnetwork = google_compute_subnetwork.odoo.id
      }
      egress = "PRIVATE_RANGES_ONLY"
    }

    containers {
      image = var.image

      ports {
        container_port = 8069
      }

      resources {
        limits = {
          cpu    = "2"
          memory = "2Gi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      env {
        name  = "DB_HOST"
        value = google_sql_database_instance.odoo.private_ip_address
      }
      env {
        name  = "DB_PORT"
        value = "5432"
      }
      env {
        name  = "DB_USER"
        value = google_sql_user.odoo.name
      }
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = "latest"
          }
        }
      }
      env {
        name = "ODOO_MASTER_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.odoo_master.secret_id
            version = "latest"
          }
        }
      }

      volume_mounts {
        name       = "filestore"
        mount_path = "/var/lib/odoo"
      }

      startup_probe {
        initial_delay_seconds = 5
        period_seconds        = 10
        timeout_seconds       = 5
        failure_threshold     = 24
        tcp_socket {
          port = 8069
        }
      }
    }

    volumes {
      name = "filestore"
      gcs {
        bucket    = google_storage_bucket.filestore.name
        read_only = false
      }
    }
  }

  depends_on = [
    google_project_iam_member.odoo_run,
    google_secret_manager_secret_iam_member.db_password,
    google_secret_manager_secret_iam_member.odoo_master,
    google_secret_manager_secret_version.db_password,
    google_secret_manager_secret_version.odoo_master,
    google_storage_bucket_iam_member.filestore,
  ]
}
