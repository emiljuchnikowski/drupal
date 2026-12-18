#!/usr/bin/env bash
# Installs a throwaway Drupal (SQLite) in the given image and checks PHP, hidden versions and closed paths.
set -uo pipefail
IMG=${1:?image}; N=drupal-image-test-$$; FAIL=0
trap 'docker rm -f "$N" >/dev/null 2>&1' EXIT
ok() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: got '$2', expected '$3'"; FAIL=1; fi; }
docker run -d --name "$N" --platform linux/amd64 -p 127.0.0.1::80 "$IMG" >/dev/null || exit 1
U=http://$(docker port "$N" 80/tcp | head -1)
docker exec "$N" bash -c 'cd /opt/drupal/web && php core/scripts/drupal install standard --site-name=Test --langcode=en >/dev/null 2>&1; cat > /tmp/jsonapi.php <<"P"
<?php
chdir("/opt/drupal/web"); $a = require "autoload.php";
$r = Symfony\Component\HttpFoundation\Request::createFromGlobals();
$k = Drupal\Core\DrupalKernel::createFromRequest($r, $a, "prod"); $k->boot(); $k->preHandle($r);
$k->getContainer()->get("module_installer")->install(["jsonapi"]);
P
php /tmp/jsonapi.php; chown -R www-data:www-data sites
mkdir -p /srv/t; echo "<?php throw new Exception(\"boom /secret/path\");" > /srv/t/boom.php
echo "<?php echo PHP_VERSION, \"|\", ini_get(\"expose_php\"), \"|\", ini_get(\"display_errors\"), \"|\", ini_get(\"log_errors\");" > /srv/t/ini.php
printf "Alias /t /srv/t\n<Directory /srv/t>\nRequire all granted\n</Directory>\n" > /etc/apache2/conf-enabled/t.conf; apache2ctl graceful' >/dev/null 2>&1
sleep 3
code() { curl -s --path-as-is -o /dev/null -w '%{http_code}' "$U$1"; }
ok "PHP version and settings" "$(curl -s "$U/t/ini.php")" "${PHP_EXPECTED:-8.4.29}|||1"
ok "error not shown to visitors" "$(curl -s "$U/t/boom.php" | wc -c | tr -d ' ')" 0
ok "error in the container log" "$(docker logs "$N" 2>&1 | grep -c 'boom /secret/path')" 1
ok "Server header without version" "$(curl -sI "$U/" | tr -d '\r' | sed -n 's/^Server: //p')" Apache
ok "no X-Powered-By" "$(curl -sI "$U/" | grep -ci x-powered-by)" 0
ok "no Generator meta tag" "$(curl -s "$U/" | grep -ci 'name="generator"')" 0
ok "no Generator meta tag (gzip)" "$(curl -s --compressed "$U/" | grep -ci 'name="generator"')" 0
ok "no signature on error pages" "$(curl -s "$U/composer.json" | grep -ci 'apache/')" 0
# proves that JSON:API really runs, so its 403 below comes from the block
ok "JSON:API module enabled" "$(docker exec "$N" bash -c 'cd /opt/drupal/web && php -r "\$_SERVER[\"REQUEST_URI\"]=\"/jsonapi\";\$_SERVER[\"HTTP_HOST\"]=\"localhost\";\$_SERVER[\"SCRIPT_NAME\"]=\"/index.php\";require \"index.php\";" 2>/dev/null | grep -c "jsonapi.org"')" 1
for p in /core/install.php /CORE/Install.php /core/install.php/x //core/install.php /core/rebuild.php \
  /jsonapi /jsonapi/user/user /pl/jsonapi /index.php/jsonapi /index.php/jsonapi/user/user /index.php/pl/jsonapi /index.php//jsonapi /%6Asonapi \
  /core/CHANGELOG.txt /modules/README.txt /sites/README.txt /README.md /INSTALL.txt /example.gitignore; do ok "403 $p" "$(code "$p")" 403; done
for p in / /user/login /index.php/user/login /robots.txt /core/misc/drupal.js; do ok "200 $p" "$(code "$p")" 200; done
exit $FAIL
