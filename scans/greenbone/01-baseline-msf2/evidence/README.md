# Evidence index — cycle 01

Screenshots (`.png`) are taken on the target (msf2 console) or the scanner; text files (`.txt`) are raw output saved on the scanner with `-oN` / `tee`. Numbering follows the fix order in [`../triage.md`](../triage.md) §5.1.

| # | Fix / topic | Before | After | Proves |
|---|---|---|---|---|
| 00 | Baseline | `00-nmap-before.png` | — | 21, 1524, 3632, 8180 open before any change |
| 01 | vsftpd backdoor | `01-vsftpd-netstat-before.png` | `01-vsftpd-config-netstat-after.png` · `01-vsftpd-nmap-after.{png,txt}` | 21 and 6200 closed |
| 02 | DistCC | `02-distcc-netstat-before.png` | `02-distcc-config-changed.png` · `02-distcc-nmap-still-open.png` · `02-distcc-config-netstat-after.png` · `02-distcc-nmap-scan-after.png` · `02-distcc-nmap-after.txt` · `02-after-reboot-21-3632.txt` | config set ≠ process stopped (still open) → closed after bypassing the sabotaged init script, survives reboot |
| 03 | Ingreslock root shell | `03-ingreslock-config-netstat-before.png` | `03-ingreslock-config-netstat-after.png` · `03-ingreslock-nmap-after.txt` | 1524 closed |
| 04 | Tomcat default credentials | `04-tomcat-config-before.png` · `04-tomcat-curl-before.{png,txt}` (`200`) | `04-tomcat-config-after.png` · `04-tomcat-curl-after.txt` (`401`) | default login rejected, Tomcat still serving |
| 05 | PHP-CGI (CVE-2012-1823, KEV) | `05-phpcgi-404-rollback-before.png` · `05-phpcgi-curl-before.txt` (`VULN-CHECK-1823`) | `05-phpcgi-rules-nano-reload.png` · `05-phpcgi-config-after.png` · `05-phpcgi-curl-after.{png,txt}` (`no` / `403` / `200`) | exploit blocked, PHP pages still work |
| 05 | — failed first attempt | `05-phpcgi-attempt1-binaries-moved.png` · `05-phpcgi-attempt1-invalid-payload.png` · `05-phpcgi-rollback-php-conf.png` | | removing php-cgi broke PHP (404) → rollback → wiring found (`Action php5-cgi`) → mitigation instead |
| 06 | Persistence | | `06-post-reboot-verification.{png,txt}` | all 5 fixes hold after reboot |
| 07 | Tomcat crash during rescan | `07-tomcat-hang-curl-000.png` · `07-tomcat-hang-syslog.png` | `07-jsvc-kill-17-08-31-12-26.png` · `07-jsvc-respawn-kill-17-15-31-12-26.png` · `07-jsvc-absolut-kill-17-23-31-12-26.png` | hang (`000`) → NullPointerException in syslog → jsvc respawns child → parents stopped |
| 08 | Tomcat retest | | `08-tomcat-retest-start-17-55.png` · `08-tomcat-retest-load.{png,txt}` | clean restart, 50 × `401`, still `200` afterwards |

Timestamps in file names (`HH-MM-DD-MM-YY`) are real host time — the target's clock was ~18 h behind.
