# Práctica 1.6 · WordPress en AWS

**Alejandro Gallego Sánchez · 2.º de Desarrollo de Aplicaciones Web**

Instalé WordPress en una instancia EC2 con Apache, MySQL y PHP. [Enunciado de la práctica](https://josejuansanchez.org/iaw/practica-01-06/index.html)

## 1. Conectarme a EC2 y preparar el repositorio

En AWS comprobé que el grupo de seguridad permitía SSH (22) desde mi IP y HTTP (80) y HTTPS (443) para la web.

**En mi equipo ·** Cambio `CLAVE.pem` e `IP_PUBLICA` por mi clave y la IP de EC2.

~~~bash
ssh -i ~/.ssh/CLAVE.pem ubuntu@IP_PUBLICA
~~~

**En EC2 ·** Instalo las herramientas y entro en la carpeta del repositorio. Continúo en esta misma sesión SSH para conservar las variables que voy definiendo.

~~~bash
sudo apt update
sudo apt install -y git curl dnsutils
git clone https://github.com/Nasvil-exp/Pr-ctica-1.6.git Practica1.6
cd Practica1.6
~~~

**Obtener la IP y el dominio ·** Consulto los metadatos de AWS. Guardo la IP en `$ip` y el dominio de nip.io en `$domain`.

~~~bash
imds=http://169.254.169.254/latest
token=$(curl -fsS -X PUT "$imds/api/token" -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')
curl -fsS -H "X-aws-ec2-metadata-token: $token" "$imds/meta-data/ami-id"
printf '\n'
ip=$(curl -fsS -H "X-aws-ec2-metadata-token: $token" "$imds/meta-data/public-ipv4")
domain=practica16.${ip//./-}.nip.io
printf 'IP: %s\nDominio: %s\n' "$ip" "$domain"
hostname
~~~

## 2. Instalar y comprobar Apache, MySQL y PHP

**Instalar LAMP ·** Ejecuto el [script de instalación](scripts/install_lamp.sh), que también configura Apache y activa `mod_rewrite`.

~~~bash
sudo bash scripts/install_lamp.sh
~~~

**Comprobar la instalación ·** Consulto las versiones, el estado de Apache y MySQL y el módulo de reescritura.

~~~bash
apache2 -v
php -v | head -1
mysql --version
systemctl is-active apache2 mysql
sudo apache2ctl -M | grep rewrite
~~~

![Versiones y estado de los servicios](capturas/Captura1.png)

## 3. Configurar e instalar WordPress por HTTP

**Preparar las variables ·** En una instalación nueva, copio [la plantilla](scripts/.env.example). En `nano` relleno `WORDPRESS_DB_PASSWORD`, `WORDPRESS_ADMIN_PASSWORD`, `WORDPRESS_ADMIN_EMAIL`, `LETS_ENCRYPT_EMAIL` y `LETS_ENCRYPT_DOMAIN`. Para el dominio uso el valor del paso 1. Guardo con `Ctrl+O`, `Enter` y `Ctrl+X`.

~~~bash
cp scripts/.env.example scripts/.env
chmod 600 scripts/.env
sed -i "s|^WORDPRESS_URL=.*|WORDPRESS_URL=http://$ip|" scripts/.env
nano scripts/.env
git check-ignore scripts/.env
~~~

**Variante A · Directorio propio.** Es la que usé en mi instancia. El [script](scripts/deploy_wordpress.sh) instala WordPress en `/var/www/html/wordpress` y la portada queda accesible desde la raíz.

~~~bash
sudo bash scripts/deploy_wordpress_own_directory.sh
~~~

<details>
<summary>Variante B · Instalar WordPress en la raíz</summary>

En una instalación limpia, este comando instala WordPress directamente en `/var/www/html`. Elijo esta variante o la A según dónde quiera guardar los archivos.

~~~bash
sudo bash scripts/deploy_wordpress_root_directory.sh
~~~

</details>

**Comprobar la portada por HTTP ·** La misma comprobación sirve para las dos variantes.

~~~bash
curl -I "http://$ip/"
~~~

## 4. Activar HTTPS

**Comprobar DNS ·** El dominio tiene que devolver la IP pública del paso 1.

~~~bash
dig +short A "$domain"
~~~

**Emitir el certificado y cambiar la URL ·** El [script de HTTPS](scripts/setup_letsencrypt_https.sh) pide el certificado a Let’s Encrypt y configura la redirección en Apache.

~~~bash
sudo bash scripts/setup_letsencrypt_https.sh
sed -i "s|^WORDPRESS_URL=.*|WORDPRESS_URL=https://$domain|" scripts/.env
~~~

**Aplicar la nueva URL en WordPress ·** Vuelvo a ejecutar el script de la variante que elegí en el paso 3. En mi caso usé el del directorio propio.

~~~bash
sudo bash scripts/deploy_wordpress_own_directory.sh
~~~

<details>
<summary>Si elegí la variante raíz, aplico la URL con este comando</summary>

~~~bash
sudo bash scripts/deploy_wordpress_root_directory.sh
~~~

</details>

## 5. Comprobar la web y el certificado

**Servicios ·** Reviso la configuración de Apache y el estado de los servicios.

~~~bash
sudo apache2ctl configtest
systemctl is-active apache2 mysql certbot.timer
~~~

**Portada y enlace permanente ·** La primera petición comprueba la redirección a HTTPS. Las otras dos comprueban la portada y la entrada de ejemplo.

~~~bash
curl -I "http://$domain/"
curl -I "https://$domain/"
curl -I "https://$domain/hello-world/"
~~~

**Inicio de sesión · Variante A.** Compruebo el formulario de la instalación en directorio propio.

~~~bash
curl -I "https://$domain/wordpress/wp-login.php"
~~~

<details>
<summary>Variante B · Comprobar el inicio de sesión en la raíz</summary>

~~~bash
curl -I "https://$domain/wp-login.php"
~~~

</details>

**Certificado de Apache ·** Consulto el dominio, el emisor y las fechas.

~~~bash
sudo certbot certificates
sudo openssl x509 -in "/etc/letsencrypt/live/$domain/fullchain.pem" \
  -noout -issuer -dates -ext subjectAltName
~~~

![Entrada abierta mediante su enlace permanente](capturas/Captura3.png)
![Certificado instalado en Apache](capturas/Captura5.png)

<details>
<summary>Diagnóstico · Enlaces permanentes y scripts</summary>

**Base de datos ·** Consulto el nombre de la entrada publicada y los ajustes de URL y enlaces permanentes en la base `wordpress` de la plantilla.

~~~bash
sudo mysql --batch --skip-column-names -e \
  "SELECT post_name FROM wordpress.wp_posts WHERE post_status='publish' AND post_type='post'"
sudo mysql --batch --skip-column-names -e \
  "SELECT option_name, LEFT(option_value,100), LENGTH(option_value) FROM wordpress.wp_options WHERE option_name IN ('permalink_structure','rewrite_rules','siteurl','home')"
~~~

**Scripts ·** Compruebo la sintaxis Bash.

~~~bash
for script in scripts/*.sh; do bash -n "$script"; done
~~~

</details>
