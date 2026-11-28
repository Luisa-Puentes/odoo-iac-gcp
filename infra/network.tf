# ---------- Red privada (VPC) ----------
# El proyecto tiene la política constraints/sql.restrictPublicIp, que prohíbe
# IP pública en Cloud SQL. Por eso la base de datos usa solo IP privada:
#   Cloud Run --(Direct VPC egress)--> VPC --(Private Service Access)--> Cloud SQL

resource "google_compute_network" "odoo" {
  name                    = "${var.prefix}-vpc"
  auto_create_subnetworks = false
}

# Subred que usa Cloud Run para salir hacia la red privada
resource "google_compute_subnetwork" "odoo" {
  name                     = "${var.prefix}-subnet"
  ip_cidr_range            = "10.10.0.0/24"
  region                   = var.region
  network                  = google_compute_network.odoo.id
  private_ip_google_access = true
}

# Rango reservado para los servicios gestionados de Google (Cloud SQL)
resource "google_compute_global_address" "sql_private_range" {
  name          = "${var.prefix}-sql-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 20
  network       = google_compute_network.odoo.id
}

# Peering entre la VPC y la red de servicios de Google
resource "google_service_networking_connection" "sql" {
  network                 = google_compute_network.odoo.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.sql_private_range.name]
  deletion_policy         = "ABANDON"
}
