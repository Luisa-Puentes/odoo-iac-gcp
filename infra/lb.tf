# ---------- Balanceador HTTP externo (capa frontend) ----------
# Usuario -> IP global :80 -> URL map -> backend (serverless NEG) -> Cloud Run

resource "google_compute_global_address" "lb" {
  count = var.enable_load_balancer ? 1 : 0
  name  = "${var.prefix}-lb-ip"
}

resource "google_compute_region_network_endpoint_group" "odoo" {
  count                 = var.enable_load_balancer ? 1 : 0
  name                  = "${var.prefix}-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = google_cloud_run_v2_service.odoo.name
  }
}

resource "google_compute_backend_service" "odoo" {
  count                 = var.enable_load_balancer ? 1 : 0
  name                  = "${var.prefix}-backend"
  protocol              = "HTTP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec           = 600 # la creación de la base de Odoo puede tardar varios minutos

  backend {
    group = google_compute_region_network_endpoint_group.odoo[0].id
  }

  # Logs de cada petición: alimentan el dashboard y la pestaña de logs
  log_config {
    enable      = true
    sample_rate = 1.0
  }
}

resource "google_compute_url_map" "odoo" {
  count           = var.enable_load_balancer ? 1 : 0
  name            = "${var.prefix}-urlmap"
  default_service = google_compute_backend_service.odoo[0].id
}

resource "google_compute_target_http_proxy" "odoo" {
  count   = var.enable_load_balancer ? 1 : 0
  name    = "${var.prefix}-http-proxy"
  url_map = google_compute_url_map.odoo[0].id
}

resource "google_compute_global_forwarding_rule" "odoo" {
  count                 = var.enable_load_balancer ? 1 : 0
  name                  = "${var.prefix}-http-rule"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb[0].id
  port_range            = "80"
  target                = google_compute_target_http_proxy.odoo[0].id
  labels                = local.labels
}
