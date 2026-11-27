#!/bin/bash
# Arranque de Odoo en Cloud Run.
# Variables inyectadas por Terraform (Cloud Run + Secret Manager):
#   PORT                  -> puerto HTTP que asigna Cloud Run (8069)
#   DB_HOST               -> /cloudsql/<proyecto>:<region>:<instancia> (socket Unix)
#   DB_PORT, DB_USER      -> conexión a Cloud SQL PostgreSQL
#   DB_PASSWORD           -> secreto (Secret Manager)
#   ODOO_MASTER_PASSWORD  -> secreto (Secret Manager), clave del gestor de bases de datos
set -euo pipefail

CONF=/tmp/odoo.conf
cat > "$CONF" <<EOF
[options]
admin_passwd = ${ODOO_MASTER_PASSWORD}
db_host = ${DB_HOST}
db_port = ${DB_PORT:-5432}
db_user = ${DB_USER}
db_password = ${DB_PASSWORD}
data_dir = /var/lib/odoo
http_interface = 0.0.0.0
http_port = ${PORT:-8069}
proxy_mode = True
workers = 0
list_db = True
without_demo = all
log_level = info
EOF

echo "Iniciando Odoo en el puerto ${PORT:-8069} (DB host: ${DB_HOST})"
exec odoo -c "$CONF"
