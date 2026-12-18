# smartsoft001/drupal

Drupal image with production PHP settings, hidden versions and closed paths.

| Tag | PHP | Drupal files | Change |
|---|---|---|---|
| `10.6.20-php8.4.29` | 8.4.29 | 10.6.20 | PHP security release, production PHP settings, hidden versions, closed paths |
| `10.6.20` | 8.4.27 | 10.6.20 | |

## Build and test

```bash
docker build --platform linux/amd64 -t smartsoft001/drupal:10.6.20-php8.4.29 .
./test.sh smartsoft001/drupal:10.6.20-php8.4.29
```

## PHP settings (`conf/zz-hardening.ini`)

The base image has no `php.ini`, so PHP ran with built-in defaults.

| Setting | Before | Now | Why |
|---|---|---|---|
| `expose_php` | On | Off | no PHP version in `X-Powered-By` |
| `display_errors`, `display_startup_errors` | On | Off | visitors must not see errors and file paths |
| `log_errors` | Off | On | errors go to the container log |
| `error_reporting` | all | all without deprecations | contrib modules flood the log on PHP 8.4 |
| `zend.exception_ignore_args` | Off | On | no passwords or personal data in stack traces |
| `enable_dl` | On | Off | no loading of extensions at run time |

`memory_limit` stays as it was: the sites set it in their own `.htaccess`.

## Apache (`conf/zz-hardening.conf`)

Hidden: the Apache version (header and error pages) and the `Generator` meta tag.

Closed with 403:

| Path | Why |
|---|---|
| `/core/install.php`, `/core/rebuild.php` | SA-CORE-2026-017 and -019, exploited in the wild |
| `/jsonapi`, also under `/index.php/` and a language prefix | SA-CORE-2026-020, exploited in the wild |
| `.txt` and `.md` files in `core`, `modules`, `themes`, `profiles`, `libraries`; root `README`, `INSTALL.txt`, `example.gitignore` | they give away Drupal and module versions |

`/update.php`, `/core/authorize.php` and `/user/login` stay open: administrators need them, and
Drupal checks the permissions itself.

The blocks close the known ways in; they do not remove the flaws. Keep Drupal core up to date.
To use JSON:API or reinstall Drupal, remove the matching `LocationMatch`.

Remove the remaining headers (`Server`, `X-Generator`, `X-Drupal-*`) at the reverse proxy.
