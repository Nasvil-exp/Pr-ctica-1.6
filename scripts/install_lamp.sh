#!/bin/bash
set -euo pipefail

# Comprobamos que el identificador del usuario efectivo es root
if [ "$EUID" -ne 0 ]; then
  echo "Este script debe ejecutarse con sudo"
  exit 1
fi

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# Evitamos que apt haga preguntas durante la instalación
export DEBIAN_FRONTEND=noninteractive

# Actualizamos los repositorios
apt update

# Instalamos el servidor web apache
apt install apache2 -y

# Copiamos el archivo de configuración de Apache
install -m 644 "$SCRIPT_DIR/../conf/000-default.conf" /etc/apache2/sites-available/000-default.conf

# Habilitamos el módulo de reescritura de Apache
a2enmod rewrite

# Instalamos PHP y las extensiones necesarias
apt install php libapache2-mod-php php-mysql php-curl php-gd php-mbstring php-xml php-zip curl -y

# Reiniciamos el servicio de Apache para aplicar los cambios
systemctl restart apache2

# Eliminamos la página por defecto de Apache
rm -f /var/www/html/index.html

# Instalamos MySQL
apt install mysql-server -y
