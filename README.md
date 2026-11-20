# Práctica 1.6 · Instalación de WordPress en AWS

**Alumno** · Alejandro Gallego Sánchez

**Curso** · 2.º de Desarrollo de Aplicaciones Web (DAW)

El objetivo de la práctica es automatizar con Bash la instalación de WordPress en una instancia EC2 y comprobar que el sitio se puede abrir desde el navegador. [Enunciado de la práctica](https://josejuansanchez.org/iaw/practica-01-06/index.html)

## 1. Instancia EC2

Para esta práctica reutilicé la instancia **Docker-Despliegue**, que ya tenía preparada en AWS. Me conecté por SSH con la clave que ya usaba y trabajé sobre Ubuntu Server 26.04.1 LTS. La instancia está en la región `us-east-1`, tiene la IP pública `34.206.165.128` y usa el grupo de seguridad `launch-wizard-1`.

Comprobé el acceso por SSH (22), HTTP (80) y HTTPS (443). Los metadatos de la instancia identifican la AMI como `ami-0547ecbf0e9b4aeb5`. Queda por confirmar en la consola de AWS que la imagen es una *Community AMI* y que la IP pública está asignada como IP elástica.

## 2. Instalación de la pila LAMP

Partí del script de la práctica 1.5 y le añadí las extensiones de PHP que necesita WordPress. El script instala Apache, MySQL y PHP. También copia la configuración de Apache, activa `mod_rewrite` y permite usar el archivo `.htaccess` para los enlaces permanentes.

Desde la carpeta del repositorio ejecuté:

```bash
sudo bash scripts/install_lamp.sh
```

Después comprobé las versiones de Apache, PHP y MySQL. En la captura se ve que Apache y MySQL están activos y que la IP pública responde con `HTTP 200 OK`.

![Comprobación de las versiones, los servicios y la respuesta por HTTP](capturas/Captura1.png)

## 3. Instalación de WordPress

Preparé el archivo `scripts/.env` a partir de la plantilla y configuré los datos de MySQL, la cuenta de administración y la URL inicial `http://34.206.165.128`. El archivo con los valores reales está excluido de Git porque contiene contraseñas.

```bash
cp scripts/.env.example scripts/.env
chmod 600 scripts/.env
nano scripts/.env
```

La práctica incluye dos formas de instalar WordPress:

| Variante | Script | Dónde se instala |
| --- | --- | --- |
| En el directorio raíz | `scripts/deploy_wordpress_root_directory.sh` | Los archivos de WordPress quedan en `/var/www/html`. |
| En su propio directorio | `scripts/deploy_wordpress_own_directory.sh` | Los archivos quedan en `/var/www/html/wordpress` y el `index.php` de la raíz carga el sitio. |

Los dos scripts descargan WordPress, crean la base de datos y su usuario, generan el archivo `wp-config.php` con las claves de seguridad y preparan los enlaces permanentes.

En el servidor dejé instalada la variante de directorio propio. Probé la instalación en la raíz por separado con un directorio y una base de datos temporales.

```bash
sudo bash scripts/deploy_wordpress_own_directory.sh
```

Abrí `http://34.206.165.128/` en el navegador y comprobé que se cargaba la portada del blog. La indicación «No es seguro» que aparece en la captura corresponde al acceso directo por HTTP.

![Portada del blog abierta desde la IP pública de la instancia](capturas/Captura2.png)

## 4. Configuración de HTTPS

Para esta práctica usé `practica16.34-206-165-128.nip.io`, que apunta a la IP de la instancia. Así pude usar un nombre distinto del que tenía configurado para la práctica 1.5.

Configuré el dominio y el correo de contacto en `scripts/.env` mediante las variables `LETS_ENCRYPT_DOMAIN` y `LETS_ENCRYPT_EMAIL`. Después ejecuté el script que configura el sitio en Apache, solicita el certificado a Let's Encrypt y redirige a HTTPS las peticiones HTTP al dominio.

```bash
sudo bash scripts/setup_letsencrypt_https.sh
```

Cambié `WORDPRESS_URL` a `https://practica16.34-206-165-128.nip.io` y volví a ejecutar `deploy_wordpress_own_directory.sh` para actualizar las direcciones de WordPress.

## 5. Comprobaciones finales

Abrí la entrada **¡Hola Mundo!** desde el dominio para comprobar que funcionaba el enlace permanente `/hello-world/`. [Ver la entrada](https://practica16.34-206-165-128.nip.io/hello-world/)

![Entrada de ejemplo abierta mediante su enlace permanente](capturas/Captura3.png)

También comprobé que se cargaba el formulario de acceso de WordPress bajo `/wordpress`. [Ver el formulario de acceso](https://practica16.34-206-165-128.nip.io/wordpress/wp-login.php)

![Formulario de inicio de sesión de WordPress](capturas/Captura4.png)

Por último, ejecuté `sudo certbot certificates` para consultar el certificado instalado. En la captura aparece el nombre del dominio y la fecha de caducidad, el **18 de febrero de 2027**.

![Certificado del dominio consultado con Certbot](capturas/Captura5.png)
