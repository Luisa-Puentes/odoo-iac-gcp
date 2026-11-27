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

variable "image" {
  description = "Imagen Docker de Odoo (Artifact Registry) que despliega Cloud Run"
  type        = string
}

variable "alert_email" {
  description = "Correo que recibe las alertas"
  type        = string
}

variable "db_tier" {
  description = "Tamaño de la instancia de Cloud SQL (el más pequeño para minimizar costo)"
  type        = string
  default     = "db-f1-micro"
}

variable "enable_load_balancer" {
  description = "Crea el balanceador HTTP externo delante de Cloud Run"
  type        = bool
  default     = true
}
