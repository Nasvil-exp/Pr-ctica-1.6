# Práctica 1.6 · WordPress en AWS

**Alejandro Gallego Sánchez · 2.º de Desarrollo de Aplicaciones Web**

Instalé WordPress en una instancia EC2 con Apache, MySQL y PHP. Dejé el blog en HTTPS. [Enunciado de la práctica](https://josejuansanchez.org/iaw/practica-01-06/index.html)

## 1. Entrar en la instancia

Reutilicé mi instancia Ubuntu en EC2. En AWS revisé que el grupo de seguridad permitiera SSH (22) desde mi IP y HTTP (80) y HTTPS (443) para la web. En el primer comando hay que poner la ruta de la clave y la IP pública de la instancia.

~~~bash
ssh -i ~/.ssh/CLAVE.pem ubuntu@IP_PUBLICA
~~~

Ya dentro de la instancia, descargué el repositorio y consulté la AMI y la IP pública.

~~~bash
sudo apt update
sudo apt install -y git curl dnsutils
git clone https://github.com/Nasvil-exp/Pr-ctica-1.6.git Practica1.6
cd Practica1.6

imds=http://169.254.169.254/latest
token=$(curl -fsS -X PUT "$imds/api/token" -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')
curl -fsS -H "X-aws-ec2-metadata-token: $token" "$imds/meta-data/ami-id"
printf '\n'
ip=$(curl -fsS -H "X-aws-ec2-metadata-token: $token" "$imds/meta-data/public-ipv4")
domain=practica16.${ip//./-}.nip.io
printf 'IP: %s\nDominio: %s\n' "$ip" "$domain"
hostname
~~~

## 2. Instalar Apache, MySQL y PHP

Ejecuté [el script de instalación](scripts/install_lamp.sh). El script instala los paquetes, copia la configuración de Apache y activa `mod_rewrite` para los enlaces permanentes.

~~~bash
sudo bash scripts/install_lamp.sh
apache2 -v
php -v | head -1
mysql --version
systemctl is-active apache2 mysql
sudo apache2ctl -M | grep rewrite
~~~

![Versiones y estado de los servicios](capturas/Captura1.png)

## 3. Instalar WordPress por HTTP

Copié [la plantilla](scripts/.env.example) a `scripts/.env`. En el editor puse las contraseñas de MySQL y del administrador de WordPress, el correo del administrador y el correo de Let’s Encrypt. Puse en `LETS_ENCRYPT_DOMAIN` el dominio mostrado en el paso 1. En `nano` guardé con `Ctrl+O` y `Enter` y salí con `Ctrl+X`.

~~~bash
cp scripts/.env.example scripts/.env
chmod 600 scripts/.env
sed -i "s|^WORDPRESS_URL=.*|WORDPRESS_URL=http://$ip|" scripts/.env
nano scripts/.env
git check-ignore scripts/.env
~~~

En mi instancia usé la instalación en directorio propio. Probé la variante raíz por separado. El script guarda los archivos en `/var/www/html/wordpress` y sirve la portada desde la raíz. El [script de despliegue](scripts/deploy_wordpress.sh) descarga WordPress, crea la base de datos, genera `wp-config.php` y configura los enlaces permanentes.

~~~bash
sudo bash scripts/deploy_wordpress_own_directory.sh
curl -I "http://$ip/"
~~~

Para probar la variante con todos los archivos en `/var/www/html`, uso este script en una instalación limpia. Cada variante usa el mismo sitio de Apache.

~~~bash
sudo bash scripts/deploy_wordpress_root_directory.sh
~~~

## 4. Activar HTTPS y comprobar el sitio

Comprobé que el dominio resolvía a la IP de la instancia. Después ejecuté [el script de HTTPS](scripts/setup_letsencrypt_https.sh) para configurar Apache, solicitar el certificado y activar la redirección. Actualicé `WORDPRESS_URL` y repetí el script de mi variante. Para la instalación raíz, uso `sudo bash scripts/deploy_wordpress_root_directory.sh` en ese paso.

~~~bash
dig +short A "$domain"
sudo bash scripts/setup_letsencrypt_https.sh
sed -i "s|^WORDPRESS_URL=.*|WORDPRESS_URL=https://$domain|" scripts/.env
sudo bash scripts/deploy_wordpress_own_directory.sh
sudo apache2ctl configtest
systemctl is-active apache2 mysql certbot.timer
~~~

En la variante raíz, la ruta de inicio de sesión es `/wp-login.php`.

~~~bash
curl -I "http://$domain/"
curl -I "https://$domain/"
curl -I "https://$domain/hello-world/"
curl -I "https://$domain/wordpress/wp-login.php"
sudo certbot certificates
sudo openssl x509 -in "/etc/letsencrypt/live/$domain/fullchain.pem" \
  -noout -issuer -dates -ext subjectAltName
~~~

El dominio por HTTP me redirigió a HTTPS. En el navegador comprobé la portada, la entrada de ejemplo y el formulario de acceso.

![Entrada abierta mediante su enlace permanente](capturas/Captura3.png)
![Certificado instalado en Apache](capturas/Captura5.png)

<details>
<summary>Comprobaciones de los enlaces permanentes</summary>

Con la base de datos `wordpress` de la plantilla, estos comandos permiten ver el nombre de la entrada publicada y los ajustes de WordPress.

~~~bash
sudo mysql --batch --skip-column-names -e \
  "SELECT post_name FROM wordpress.wp_posts WHERE post_status='publish' AND post_type='post'"
sudo mysql --batch --skip-column-names -e \
  "SELECT option_name, LEFT(option_value,100), LENGTH(option_value) FROM wordpress.wp_options WHERE option_name IN ('permalink_structure','rewrite_rules','siteurl','home')"
for script in scripts/*.sh; do bash -n "$script"; done
~~~

</details>
