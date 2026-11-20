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

: "${WORDPRESS_DB_PASSWORD:?Completa WORDPRESS_DB_PASSWORD en scripts/.env}"
: "${WORDPRESS_URL:?Completa WORDPRESS_URL en scripts/.env}"
WORDPRESS_URL=${WORDPRESS_URL%/}

if [[ ! $WORDPRESS_DB_NAME =~ ^[a-zA-Z0-9_]+$ ||
      ! $WORDPRESS_DB_USER =~ ^[a-zA-Z0-9_]+$ ||
      ! $IP_CLIENTE_MYSQL =~ ^[a-zA-Z0-9_.:%-]+$ ]]; then
  echo "Revisa el nombre de la base de datos, el usuario y el host de MySQL" >&2
  exit 1
fi

WEB_ROOT=/var/www/html
case "${1:-}" in
  root)
    WP_DIR=$WEB_ROOT
    OTHER_DIR=$WEB_ROOT/wordpress
    WP_SITEURL=$WORDPRESS_URL
    ;;
  own)
    WP_DIR=$WEB_ROOT/wordpress
    OTHER_DIR=$WEB_ROOT
    WP_SITEURL=$WORDPRESS_URL/wordpress
    ;;
  *)
    echo "Selecciona root u own" >&2
    exit 1
    ;;
esac
export WP_DIR WP_SITEURL WP_HOME="$WORDPRESS_URL"

if [[ -d $OTHER_DIR/wp-includes ]]; then
  echo "Ya hay un despliegue de WordPress en $OTHER_DIR. Usa un servidor limpio para probar la otra variante." >&2
  exit 1
fi

TEMP_DIR=$(mktemp -d)
trap 'rm -rf -- "$TEMP_DIR"' EXIT

# Se conserva la base de datos y su usuario si ya existen.
SQL_PASSWORD=${WORDPRESS_DB_PASSWORD//\'/\'\'}
mysql -u root <<SQL
SET SESSION sql_mode='NO_BACKSLASH_ESCAPES';
CREATE DATABASE IF NOT EXISTS \`$WORDPRESS_DB_NAME\` CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS '$WORDPRESS_DB_USER'@'$IP_CLIENTE_MYSQL' IDENTIFIED BY '$SQL_PASSWORD';
GRANT ALL PRIVILEGES ON \`$WORDPRESS_DB_NAME\`.* TO '$WORDPRESS_DB_USER'@'$IP_CLIENTE_MYSQL';
SQL

if [[ ! -f $WP_DIR/wp-load.php ]]; then
  curl -fsSL --retry 3 https://wordpress.org/latest.tar.gz -o "$TEMP_DIR/wordpress.tar.gz"
  tar -xzf "$TEMP_DIR/wordpress.tar.gz" -C "$TEMP_DIR"
  install -d "$WP_DIR"
  cp -a "$TEMP_DIR/wordpress/." "$WP_DIR/"
fi

if [[ ! -f $WP_DIR/wp-config.php ]]; then
  curl -fsSL --retry 3 https://api.wordpress.org/secret-key/1.1/salt/ -o "$TEMP_DIR/salts"
  WP_SALTS="$TEMP_DIR/salts" php > "$TEMP_DIR/wp-config.php" <<'PHP'
<?php
echo "<?php\n";
foreach (['DB_NAME', 'DB_USER', 'DB_PASSWORD', 'DB_HOST'] as $key) {
    printf("define('%s', %s);\n", $key, var_export(getenv('WORDPRESS_' . $key), true));
}
echo "define('DB_CHARSET', 'utf8mb4');\ndefine('DB_COLLATE', '');\n";
echo file_get_contents(getenv('WP_SALTS')), "\n";
echo <<<'CONFIG'
$table_prefix = 'wp_';
define('WP_DEBUG', false);
defined('ABSPATH') || define('ABSPATH', __DIR__ . '/');
require_once ABSPATH . 'wp-settings.php';
CONFIG;
PHP
  php -l "$TEMP_DIR/wp-config.php"
  install -m 640 -o root -g www-data "$TEMP_DIR/wp-config.php" "$WP_DIR/wp-config.php"
fi

if [[ $WP_DIR != "$WEB_ROOT" ]]; then
  sed 's#wp-blog-header.php#wordpress/wp-blog-header.php#' "$WP_DIR/index.php" > "$TEMP_DIR/index.php"
  install -m 644 -o www-data -g www-data "$TEMP_DIR/index.php" "$WEB_ROOT/index.php"
fi

install -m 644 -o www-data -g www-data "$SCRIPT_DIR/../htaccess/.htaccess" "$WEB_ROOT/.htaccess"
chown -R www-data:www-data "$WP_DIR"
chown root:www-data "$WP_DIR/wp-config.php"
chmod 640 "$WP_DIR/wp-config.php"

# Completa el instalador desde CLI y ajusta las URL para la variante elegida.
runuser --preserve-environment -u www-data -- php <<'PHP'
<?php
define('WP_INSTALLING', true);
$_SERVER['HTTP_HOST'] = parse_url(getenv('WP_SITEURL'), PHP_URL_HOST);
$_SERVER['REQUEST_URI'] = (parse_url(getenv('WP_SITEURL'), PHP_URL_PATH) ?? '') . '/';
$_SERVER['HTTPS'] = str_starts_with(getenv('WP_SITEURL'), 'https://') ? 'on' : 'off';
require getenv('WP_DIR') . '/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/upgrade.php';

if (!is_blog_installed()) {
    $user = getenv('WORDPRESS_ADMIN_USER');
    $password = getenv('WORDPRESS_ADMIN_PASSWORD');
    $email = getenv('WORDPRESS_ADMIN_EMAIL');
    if (!$user || !$password || !is_email($email)) {
        fwrite(STDERR, "Completa el usuario, la contraseña y el correo de WordPress en scripts/.env.\n");
        exit(1);
    }
    add_filter('pre_wp_mail', '__return_true');
    wp_install(getenv('WORDPRESS_TITLE'), $user, $email, true, '', $password, 'es_ES');
}

update_option('siteurl', getenv('WP_SITEURL'));
update_option('home', getenv('WP_HOME'));
update_option('permalink_structure', '/%postname%/');
$wp_rewrite->init();
flush_rewrite_rules(false);
printf("WordPress %s disponible en %s\n", get_bloginfo('version'), get_option('home'));
PHP
