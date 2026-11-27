# 10 Design — PHP Security Audit and Mitigation

**Date:** 23 October 2026  
**Project:** 10 Design (`https://10design.co`) — Statamic v5  
**Server:** DigitalOcean Droplet `10Design-Website` (`161.35.164.126`, LON1)  
**Status:** Temporary mitigation applied and tested; permanent PHP patch outstanding.

## 1. Reason for the review

Review the server following the October 2026 PHP security advisories **CVE-2026-109618** and **CVE-2026-109619**, using the existing project runbook. The first patched upstream PHP 8.3 release identified in that runbook is **8.3.36**.

## 2. Confirmed infrastructure

- **Host operating system:** Ubuntu 24.10 (Oracular Oriole), kernel `6.11.0-26-generic`. Ubuntu 24.10 is end-of-life and no longer receives normal security support.
- **10 Design web stack:** Host-installed Nginx and PHP 8.3-FPM; the Statamic site itself is **not** currently containerised.
- **PHP CLI:** `8.3.11`, built 18 March 2025.
- **PHP-FPM:** `8.3.11`, built 18 March 2025; service `php8.3-fpm`.
- **PHP packages:** `8.3.11-0ubuntu0.24.10.5`, sourced from Ubuntu Oracular repositories.
- **Nginx FastCGI socket:** `/run/php/php8.3-fpm.sock` for `10design.co`. The `backup.10sb.co` configuration also references this socket; PHP-FPM restarts can briefly affect both sites.
- **Other websites:** Separate Docker-based services share the Droplet. Their Apache processes were identified as container processes; the user reported that the other active Docker websites had already received PHP updates. One `php:7.4-apache` container (`php74`) was also listed and warrants a separate review; it was not changed in this work.

### PHP modules observed (CLI)

`bcmath`, `curl`, `gd`, `imagick`, `intl`, `mbstring`, `mysqli`, `pdo_mysql`, `openssl`, `xml`, `zip`, `Zend OPcache`, and other standard modules. The PHP-FPM module list has not yet been independently inventoried.

## 3. Repository and update findings

The configured APT repositories include Ubuntu Oracular (`oracular`, `oracular-updates`, `oracular-backports`, `oracular-security`), Docker's Ubuntu repository, and DigitalOcean agent repositories. No dedicated third-party PHP repository was found.

`apt-cache policy` and `apt-cache madison` showed **8.3.11-0ubuntu0.24.10.5** as the installed and candidate version of `php8.3-fpm`, `php8.3-cli`, and `php8.3-common`. No newer PHP package was offered by the configured APT metadata. The installed build has **not been verified as containing fixes for the two October 2026 CVEs**; given the unsupported OS and old package, it must not be assumed patched.

**No PHP package upgrade, new repository, OS upgrade, or Docker migration was performed during this investigation.**

## 4. Temporary mitigation — completed

### Initial state

The PHP-FPM runtime reported:

```text
session.upload_progress.enabled => On => On
session.upload_progress.cleanup => On => On
```

### Configuration change

Created the following PHP-FPM drop-in:

**Path:** `/etc/php/8.3/fpm/conf.d/99-disable-upload-progress.ini`

```ini
; Temporary mitigation for CVE-2026-109619
session.upload_progress.enabled = Off
```

A recursive check of `/etc/php/8.3/fpm/pool.d/` and `/etc/php/8.3/fpm/conf.d/` showed the new directive and no competing upload-progress settings in those directories.

The PHP-FPM service was restarted:

```bash
sudo systemctl restart php8.3-fpm
```

### Verification

After the restart, the following command:

```bash
php-fpm8.3 -i | grep 'session.upload_progress.enabled'
```

returned:

```text
session.upload_progress.enabled => Off => Off
```

**Result:** The temporary upload-progress mitigation is active according to the PHP-FPM binary's configuration output. A separate request-level check through the live Nginx → PHP-FPM path has not yet been recorded. This setting is a **partial mitigation** and is **not a permanent fix for either CVE**.

## 5. Post-change functional checks — passed

The following checks were reported successful after the PHP-FPM restart:

| Check | Result |
| --- | --- |
| `https://10design.co` frontend | Passed |
| Statamic control panel | Passed |
| Statamic asset uploads | Passed |
| `backup.10sb.co` | Passed |

No reported functional regressions from the mitigation. These are smoke tests, not a complete security or application audit.

## 6. Remaining risks and decisions

1. **Permanent PHP security update remains outstanding.** Current PHP 8.3.11 is older than the upstream patched PHP 8.3.36 release; no vendor backport for the installed package has been established.
2. **Ubuntu 24.10 is end-of-life.** Updating the PHP runtime alone will not resolve the host OS security-support problem.
3. **Shared host considerations:** Nginx and PHP-FPM on the host serve more than one hostname; Docker workloads share the same Droplet. Any future cutover must avoid changing their services or networking unexpectedly.
4. **Legacy container:** `php74` appears in the Docker inventory. Review separately to determine its purpose, exposure and upgrade/removal plan.
5. **Backups:** No new full application backup or Droplet snapshot was documented as part of the mitigation. Create and verify appropriate backups before any runtime migration or major upgrade.

## 7. Proposed next phase — not started

**Preferred interim approach:** Containerise the 10 Design Statamic PHP runtime **on the existing Droplet**, using an image with a verified patched PHP release, rather than compiling PHP directly into the unsupported Ubuntu host.

Proposed sequence:

1. Inspect the Statamic repository, `composer.json`, actual PHP-FPM extensions, Nginx configuration, filesystem layout, writable directories, database/storage configuration, queues and scheduled tasks. Do not share `.env` secrets.
2. Prepare a dedicated Dockerfile and Compose service with the required extensions (including image-processing support), volumes, user permissions and a host-local FastCGI endpoint.
3. Build and test in isolation, with a separate application/data copy where needed to avoid simultaneous writes to production content.
4. Take verified application/data backups and an appropriate DigitalOcean snapshot before production cutover.
5. Update only the 10 Design Nginx FastCGI routing after successful testing; retain a documented rollback path. Account separately for `backup.10sb.co`, which currently shares the host PHP-FPM socket.
6. Verify the actual PHP version and mitigation status through the web runtime; test frontend, Statamic CP, uploads, Glide transformations, forms, multilingual pages, queues and cron.
7. Establish a repeatable process for rebuilding and deploying patched PHP images.

**Separate project requiring client discussion:** Migrate the unsupported Ubuntu 24.10 host to a supported operating system / new Droplet. Dockerising Statamic does **not** patch the underlying host OS.

## 8. Rollback for the temporary configuration only

If this specific upload-progress setting causes a regression, and after assessing the security implications, the change can be reversed by removing the dedicated file and restarting PHP-FPM:

```bash
sudo rm /etc/php/8.3/fpm/conf.d/99-disable-upload-progress.ini
sudo php-fpm8.3 -t
sudo systemctl restart php8.3-fpm
```

**Security warning:** Reverting re-enables the exposure addressed by this partial mitigation. Do not leave it reverted without alternative protection and a remediation plan.

## 9. References

- Project runbook: `PHP-CVE-2026-109618-109619-Runbook.md` (21 October 2026)
- [CVE-2026-109618 — NVD](https://nvd.nist.gov/vuln/detail/CVE-2026-109618)
- [CVE-2026-109619 — NVD](https://nvd.nist.gov/vuln/detail/CVE-2026-109619)
- [PHP project](https://www.php.net/)

---

**Summary:** Investigation completed; temporary PHP-FPM mitigation successfully applied; frontend, control panel, uploads and backup hostname verified working. Permanent patched PHP deployment and unsupported-host remediation remain open.
