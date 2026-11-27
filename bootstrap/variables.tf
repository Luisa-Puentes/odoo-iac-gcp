variable "project_id" {
  description = "ID del proyecto de GCP"
  type        = string
}

variable "region" {
  description = "Región de GCP"
  type        = string
  default     = "us-central1"
}

variable "prefix" {
  description = "Prefijo para nombrar los recursos"
  type        = string
  default     = "odoo"
}

variable "alert_email" {
  description = "Correo que recibe las alertas de monitoreo"
  type        = string
}

variable "github_owner" {
  description = "Usuario u organización de GitHub dueña del repo (vacío = no crear triggers)"
  type        = string
  default     = ""
}

variable "github_repo" {
  description = "Nombre del repositorio de GitHub (vacío = no crear triggers)"
  type        = string
  default     = ""
}
