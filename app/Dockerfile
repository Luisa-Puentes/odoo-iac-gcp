# Imagen de Odoo 18 Community adaptada a Cloud Run.
# La imagen oficial usa la variable PORT como puerto de PostgreSQL,
# pero Cloud Run reserva PORT para el puerto HTTP. Por eso se reemplaza
# el entrypoint por uno propio que lee DB_HOST / DB_PORT / DB_USER / DB_PASSWORD.
FROM odoo:18.0

# Se ejecuta como root porque el volumen de Cloud Storage (filestore)
# se monta con permisos de root dentro de Cloud Run.
USER root

COPY entrypoint.sh /usr/local/bin/cloudrun-entrypoint.sh
RUN chmod +x /usr/local/bin/cloudrun-entrypoint.sh

EXPOSE 8069
ENTRYPOINT ["/usr/local/bin/cloudrun-entrypoint.sh"]
