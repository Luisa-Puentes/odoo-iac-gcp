# =====================================================================
# OBSERVABILIDAD COMO CÓDIGO
#  - Canal de notificación por correo
#  - Uptime check sobre /web/health de Odoo
#  - Métrica basada en logs (errores de Odoo)
#  - 6 políticas de alerta
#  - Dashboard con secciones: Resumen, Incidentes, Front (LB), Back (Cloud Run),
#    Base de datos (Cloud SQL), Logs
# =====================================================================

locals {
  run_service  = google_cloud_run_v2_service.odoo.name
  run_host     = trimprefix(google_cloud_run_v2_service.odoo.uri, "https://")
  sql_db_id    = "${var.project_id}:${google_sql_database_instance.odoo.name}"
  lb_rule_name = "${var.prefix}-http-rule"

  f_run = "resource.type=\"cloud_run_revision\" AND resource.label.service_name=\"${local.run_service}\""
  f_sql = "resource.type=\"cloudsql_database\" AND resource.label.database_id=\"${local.sql_db_id}\""
  f_lb  = "resource.type=\"https_lb_rule\" AND resource.label.forwarding_rule_name=\"${local.lb_rule_name}\""
}

# ---------- Canal de notificación ----------
resource "google_monitoring_notification_channel" "email" {
  display_name = "Correo alertas Odoo"
  type         = "email"
  labels = {
    email_address = var.alert_email
  }
}

# ---------- Uptime check ----------
resource "google_monitoring_uptime_check_config" "odoo" {
  display_name = "Odoo /web/health"
  timeout      = "60s" # contempla el arranque en frío de Cloud Run
  period       = "300s"

  http_check {
    path         = "/web/health"
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = local.run_host
    }
  }
}

# ---------- Métrica basada en logs: errores de Odoo ----------
resource "google_logging_metric" "odoo_errors" {
  name   = "${var.prefix}_errors"
  filter = "${local.f_run} AND textPayload:\" ERROR \""
  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

# ---------- Políticas de alerta ----------
resource "google_monitoring_alert_policy" "uptime" {
  display_name          = "[Odoo] Servicio caído (uptime check)"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]

  conditions {
    display_name = "Uptime check fallando"
    condition_threshold {
      filter          = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND resource.type=\"uptime_url\" AND metric.label.check_id=\"${google_monitoring_uptime_check_config.odoo.uptime_check_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 1
      duration        = "600s"
      aggregations {
        alignment_period     = "1200s"
        per_series_aligner   = "ALIGN_NEXT_OLDER"
        cross_series_reducer = "REDUCE_COUNT_FALSE"
        group_by_fields      = ["resource.label.*"]
      }
    }
  }

  documentation {
    content   = "Odoo no responde en /web/health. Revisar revisiones de Cloud Run y conexión a Cloud SQL."
    mime_type = "text/markdown"
  }
}

resource "google_monitoring_alert_policy" "run_5xx" {
  display_name          = "[Odoo] Errores 5xx en Cloud Run"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]

  conditions {
    display_name = "Más de 5 respuestas 5xx en 5 minutos"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_count\" AND ${local.f_run} AND metric.label.response_code_class=\"5xx\""
      comparison      = "COMPARISON_GT"
      threshold_value = 5
      duration        = "0s"
      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_DELTA"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }
}

resource "google_monitoring_alert_policy" "run_latency" {
  display_name          = "[Odoo] Latencia alta (p95 > 8 s)"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]

  conditions {
    display_name = "p95 de latencia sobre 8 segundos"
    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_latencies\" AND ${local.f_run}"
      comparison      = "COMPARISON_GT"
      threshold_value = 8000
      duration        = "300s"
      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_PERCENTILE_95"
        cross_series_reducer = "REDUCE_MAX"
      }
    }
  }
}

resource "google_monitoring_alert_policy" "sql_cpu" {
  display_name          = "[Odoo] CPU de Cloud SQL > 80%"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]

  conditions {
    display_name = "CPU de PostgreSQL sobre 80%"
    condition_threshold {
      filter          = "metric.type=\"cloudsql.googleapis.com/database/cpu/utilization\" AND ${local.f_sql}"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.8
      duration        = "300s"
      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }
}

resource "google_monitoring_alert_policy" "sql_disk" {
  display_name          = "[Odoo] Disco de Cloud SQL > 80%"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]

  conditions {
    display_name = "Uso de disco sobre 80%"
    condition_threshold {
      filter          = "metric.type=\"cloudsql.googleapis.com/database/disk/utilization\" AND ${local.f_sql}"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.8
      duration        = "300s"
      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }
}

# Alerta basada en logs: avisa apenas Odoo escribe un ERROR
resource "google_monitoring_alert_policy" "odoo_log_errors" {
  display_name          = "[Odoo] Errores en el log de la aplicación"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]

  conditions {
    display_name = "Línea ERROR en logs de Odoo"
    condition_matched_log {
      filter = "${local.f_run} AND textPayload:\" ERROR \""
    }
  }

  alert_strategy {
    notification_rate_limit {
      period = "300s"
    }
    auto_close = "1800s"
  }
}

# ---------- Dashboard ----------
locals {
  alert_policy_names = [
    google_monitoring_alert_policy.uptime.name,
    google_monitoring_alert_policy.run_5xx.name,
    google_monitoring_alert_policy.run_latency.name,
    google_monitoring_alert_policy.sql_cpu.name,
    google_monitoring_alert_policy.sql_disk.name,
    google_monitoring_alert_policy.odoo_log_errors.name,
  ]

  dashboard = {
    displayName = "Odoo ERP - Observabilidad (${var.prefix})"
    labels      = { odoo = "" }
    mosaicLayout = {
      columns = 48
      tiles = [
        # ===== 1. RESUMEN =====
        { xPos = 0, yPos = 0, width = 48, height = 4, widget = {
          title         = "1. Resumen general"
          sectionHeader = { subtitle = "Disponibilidad y tráfico total de Odoo", dividerBelow = true }
        } },
        { xPos = 0, yPos = 4, width = 16, height = 12, widget = {
          title = "Disponibilidad (uptime check)"
          scorecard = {
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND resource.type=\"uptime_url\" AND metric.label.check_id=\"${google_monitoring_uptime_check_config.odoo.uptime_check_id}\""
              aggregation = { alignmentPeriod = "1200s", perSeriesAligner = "ALIGN_FRACTION_TRUE", crossSeriesReducer = "REDUCE_MEAN" }
            } }
            gaugeView = { lowerBound = 0, upperBound = 1 }
          }
        } },
        { xPos = 16, yPos = 4, width = 16, height = 12, widget = {
          title = "Peticiones/s a Cloud Run"
          scorecard = {
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"run.googleapis.com/request_count\" AND ${local.f_run}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_RATE", crossSeriesReducer = "REDUCE_SUM" }
            } }
            sparkChartView = { sparkChartType = "SPARK_LINE" }
          }
        } },
        { xPos = 32, yPos = 4, width = 16, height = 12, widget = {
          title = "Errores de Odoo (log metric)"
          scorecard = {
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.odoo_errors.name}\""
              aggregation = { alignmentPeriod = "300s", perSeriesAligner = "ALIGN_DELTA", crossSeriesReducer = "REDUCE_SUM" }
            } }
            sparkChartView = { sparkChartType = "SPARK_BAR" }
          }
        } },

        # ===== 2. INCIDENTES =====
        { xPos = 0, yPos = 16, width = 48, height = 4, widget = {
          title         = "2. Incidentes activos"
          sectionHeader = { subtitle = "Alertas definidas en Terraform", dividerBelow = true }
        } },
        { xPos = 0, yPos = 20, width = 48, height = 12, widget = {
          title        = "Incidentes"
          incidentList = { policyNames = local.alert_policy_names }
        } },

        # ===== 3. FRONT: BALANCEADOR =====
        { xPos = 0, yPos = 32, width = 48, height = 4, widget = {
          title         = "3. Front - Load Balancer"
          sectionHeader = { subtitle = "Tráfico de entrada por la IP pública", dividerBelow = true }
        } },
        { xPos = 0, yPos = 36, width = 24, height = 16, widget = {
          title = "Peticiones/s por código de respuesta"
          xyChart = { dataSets = [{
            plotType = "STACKED_BAR"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"loadbalancing.googleapis.com/https/request_count\" AND ${local.f_lb}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_RATE", crossSeriesReducer = "REDUCE_SUM", groupByFields = ["metric.label.response_code_class"] }
            } }
          }] }
        } },
        { xPos = 24, yPos = 36, width = 24, height = 16, widget = {
          title = "Latencia total p95 (ms)"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"loadbalancing.googleapis.com/https/total_latencies\" AND ${local.f_lb}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_PERCENTILE_95", crossSeriesReducer = "REDUCE_MAX" }
            } }
          }] }
        } },

        # ===== 4. BACK: CLOUD RUN =====
        { xPos = 0, yPos = 52, width = 48, height = 4, widget = {
          title         = "4. Back - Cloud Run (Odoo)"
          sectionHeader = { subtitle = "Contenedor de la aplicación", dividerBelow = true }
        } },
        { xPos = 0, yPos = 56, width = 24, height = 16, widget = {
          title = "Peticiones/s por clase de respuesta"
          xyChart = { dataSets = [{
            plotType = "STACKED_BAR"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"run.googleapis.com/request_count\" AND ${local.f_run}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_RATE", crossSeriesReducer = "REDUCE_SUM", groupByFields = ["metric.label.response_code_class"] }
            } }
          }] }
        } },
        { xPos = 24, yPos = 56, width = 24, height = 16, widget = {
          title = "Latencia p95 (ms)"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"run.googleapis.com/request_latencies\" AND ${local.f_run}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_PERCENTILE_95", crossSeriesReducer = "REDUCE_MAX" }
            } }
          }] }
        } },
        { xPos = 0, yPos = 72, width = 16, height = 16, widget = {
          title = "Instancias activas"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"run.googleapis.com/container/instance_count\" AND ${local.f_run}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MAX", crossSeriesReducer = "REDUCE_SUM", groupByFields = ["metric.label.state"] }
            } }
          }] }
        } },
        { xPos = 16, yPos = 72, width = 16, height = 16, widget = {
          title = "CPU del contenedor (p95)"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"run.googleapis.com/container/cpu/utilizations\" AND ${local.f_run}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_PERCENTILE_95", crossSeriesReducer = "REDUCE_MAX" }
            } }
          }] }
        } },
        { xPos = 32, yPos = 72, width = 16, height = 16, widget = {
          title = "Memoria del contenedor (p95)"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"run.googleapis.com/container/memory/utilizations\" AND ${local.f_run}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_PERCENTILE_95", crossSeriesReducer = "REDUCE_MAX" }
            } }
          }] }
        } },

        # ===== 5. BASE DE DATOS: CLOUD SQL =====
        { xPos = 0, yPos = 88, width = 48, height = 4, widget = {
          title         = "5. Base de datos - Cloud SQL PostgreSQL"
          sectionHeader = { subtitle = "Capa de persistencia relacional", dividerBelow = true }
        } },
        { xPos = 0, yPos = 92, width = 12, height = 16, widget = {
          title = "CPU"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"cloudsql.googleapis.com/database/cpu/utilization\" AND ${local.f_sql}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN" }
            } }
          }] }
        } },
        { xPos = 12, yPos = 92, width = 12, height = 16, widget = {
          title = "Memoria"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"cloudsql.googleapis.com/database/memory/utilization\" AND ${local.f_sql}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN" }
            } }
          }] }
        } },
        { xPos = 24, yPos = 92, width = 12, height = 16, widget = {
          title = "Disco"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"cloudsql.googleapis.com/database/disk/utilization\" AND ${local.f_sql}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN" }
            } }
          }] }
        } },
        { xPos = 36, yPos = 92, width = 12, height = 16, widget = {
          title = "Conexiones activas"
          xyChart = { dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = { timeSeriesFilter = {
              filter      = "metric.type=\"cloudsql.googleapis.com/database/postgresql/num_backends\" AND ${local.f_sql}"
              aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN", crossSeriesReducer = "REDUCE_SUM" }
            } }
          }] }
        } },

        # ===== 6. LOGS =====
        { xPos = 0, yPos = 108, width = 48, height = 4, widget = {
          title         = "6. Logs"
          sectionHeader = { subtitle = "Advertencias y errores de Odoo en Cloud Run", dividerBelow = true }
        } },
        { xPos = 0, yPos = 112, width = 48, height = 20, widget = {
          title = "Logs de Odoo (WARNING o superior)"
          logsPanel = {
            filter        = "${local.f_run} AND (severity>=WARNING OR textPayload:\" ERROR \" OR textPayload:\" WARNING \")"
            resourceNames = ["projects/${var.project_id}"]
          }
        } },
      ]
    }
  }
}

resource "google_monitoring_dashboard" "odoo" {
  dashboard_json = jsonencode(local.dashboard)
}
