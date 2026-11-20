#!/bin/bash
set -euo pipefail

if (( EUID != 0 )); then
  echo "Ejecuta este script con sudo" >&2
  exit 1
fi

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
set -a
source "$SCRIPT_DIR/.env"
set +a

: "${LETS_ENCRYPT_DOMAIN:?Completa LETS_ENCRYPT_DOMAIN en scripts/.env}"
: "${LETS_ENCRYPT_EMAIL:?Completa LETS_ENCRYPT_EMAIL en scripts/.env}"
if [[ ! $LETS_ENCRYPT_DOMAIN =~ ^[[:alnum:]][[:alnum:].-]*\.[[:alpha:]]{2,}$ ]]; then
  echo "Introduce un nombre de dominio válido" >&2
  exit 1
fi

apt-get update
apt-get install -y certbot python3-certbot-apache gettext-base

SITE="$LETS_ENCRYPT_DOMAIN.conf"
envsubst '${LETS_ENCRYPT_DOMAIN}' < "$SCRIPT_DIR/../conf/virtualhost.conf.template" \
  > "/etc/apache2/sites-available/$SITE"
a2ensite "$SITE"
apache2ctl configtest
systemctl reload apache2

certbot --apache -m "$LETS_ENCRYPT_EMAIL" --agree-tos --no-eff-email \
  -d "$LETS_ENCRYPT_DOMAIN" --non-interactive --redirect

echo "Pon WORDPRESS_URL=https://$LETS_ENCRYPT_DOMAIN en scripts/.env y ejecuta de nuevo la variante de WordPress instalada."
