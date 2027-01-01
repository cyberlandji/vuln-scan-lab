# Cycle 01 — Baseline scan triage: `vl-target-msf2`

| | |
|---|---|
| Target | `vl-target-msf2` (Metasploitable 2, Ubuntu 8.04) · `192.168.77.129` · snapshot `pristine` |
| Scanner | Greenbone Community Edition · gvmd 26.43 · GSA 28.10 · OpenVAS Default |
| Scan config | Full and fast · port list "All TCP and Nmap top 100 UDP" · **unauthenticated** |
| Date | 2026-12-30 · duration ~52 min |
| Feeds | NVT 20261230T0600 · SCAP 20261230T0215 · CERT 20261230T0419 · GVMD_DATA 20261230T0502 |
| Report filter | `levels=chml min_qod=70 apply_overrides=0` |
| Results | **65 findings** (of 621 raw results incl. log level / low QoD): **13 Critical · 7 High · 39 Medium · 6 Low** |
| Raw data | `01-baseline-msf2/01-baseline-msf2.csv`, `01-baseline-msf2/01-baseline-msf2.pdf` |

---

## 1. Method

CVSS alone ranks 13 findings as "Critical" — that doesn't tell you where to start. Each candidate is scored on four inputs:

| Input | Question | Source |
|---|---|---|
| **CVSS** | How bad if exploited? | Greenbone report |
| **KEV** | Is it *known* to be exploited in the wild? | CISA Known Exploited Vulnerabilities catalog |
| **EPSS** | How *likely* is exploitation in the next 30 days? (score + percentile) | FIRST EPSS (Greenbone feed delivers no EPSS data — looked up manually) |
| **Exposure** | Who can reach it, with what, and what do they get? | scan result (port, auth needed?, impact) |

Priority rule: **unauthenticated network RCE / backdoor first**, then default credentials leading to code execution, then everything else. KEV listing or high EPSS raises priority; a missing CVE does **not** lower it (see note on backdoors).

---

## 2. Shortlist (deduplicated, Critical + relevant High)

| # | Finding | Port | CVSS | QoD | CVE(s) | KEV | EPSS (score / pct) | Exposure | Fixable on msf2? |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **vsftpd 2.3.4 backdoor** (scanner triggered the bind shell on 6200) | 21, 6200 | 9.8 | 99 | CVE-2011-2523 | ✗ | **0.977** / 99.9 % | unauthenticated → **root shell** | yes — stop/disable vsftpd |
| 2 | **Ingreslock backdoor** (root shell listening) | 1524 | 10.0 | 99 | — none — | n/a | n/a | unauthenticated → **root shell** | yes — remove from inetd |
| 3 | **DistCC RCE** | 3632 | 9.3 | 99 | CVE-2004-2687 | ✗ | **0.882** / 99.8 % | unauthenticated → command execution | yes — stop/disable distccd |
| 4 | **dRuby (DRb) RCE** | 8787 | 10.0 | 99 | — none listed — | n/a | n/a | unauthenticated → code execution | yes — stop the DRb service |
| 5 | **rexec service** (r-services, cleartext) | 512 | 10.0 | 80 | CVE-1999-0618 | ✗ | 0.019 / 80.5 % | remote command execution with weak/cleartext auth | yes — remove from inetd |
| 6 | **Tomcat Manager default credentials** | 8180 | 10.0 / 9.8 | 98 | CVE-2009-3548 (+ more) | ✗ | **0.784** / 99.6 % | default login → deploy WAR → **code execution** | yes — change/remove credentials |
| 7 | **PostgreSQL default credentials** | 5432 | 9.0 | 99 | — | n/a | n/a | default login → DB superuser (→ file read/write) | yes — change password / bind locally |
| 8 | **VNC weak password** (brute force) | 5900 | 9.0 | 70 | (generic) | n/a | n/a | guessable password → desktop as root | yes — change password / stop VNC |
| 9 | **TWiki command execution** | 80 | 10.0 | 80 | CVE-2008-5304, CVE-2008-5305 | ✗ | 0.022 / 84.0 % · 0.046 / 92.2 % | unauthenticated web → command execution | partly — disable TWiki |
| 10 | **PHP-CGI argument injection** | 80 | 7.5 | 95 | CVE-2012-1823 | **✅ listed** (added 2022-03-25) | **0.99999** / 99.99 % | unauthenticated web → code execution | mitigate only — php-cgi is Apache's `.php` handler, cannot be removed |
| 11 | UnrealIRCd auth spoofing | 6667, 6697 | 8.1 | 80 | CVE-2016-7144 | ✗ | 0.013 / 71.6 % | spoofing, not RCE | yes — stop IRCd |
| 12 | **OS End of Life** (Ubuntu 8.04) | — | 10.0 | 80 | — | n/a | n/a | root cause: no patches exist for anything above | **no** → accepted risk / decommission |

Duplicates merged: vsftpd (21 + 6200), Tomcat credentials (3 results on 8180), UnrealIRCd (2 ports).

---

## 3. Lookups (to fill KEV / EPSS columns)

- **EPSS** — all CVEs in one request (open in browser):
  `https://api.first.org/data/v1/epss?cve=CVE-2011-2523,CVE-2004-2687,CVE-1999-0618,CVE-2009-3548,CVE-2008-5304,CVE-2008-5305,CVE-2012-1823,CVE-2016-7144`
  → note `epss` (probability, 0–1) and `percentile` per CVE.
- **KEV** — search each CVE at `https://www.cisa.gov/known-exploited-vulnerabilities-catalog` → listed / not listed (+ date added).

---

KEV: checked 2026-12-30 two ways — CISA catalog web search (by CVE and product name) **and** the full catalog file from CISA's GitHub (`cisagov/kev-data`, catalogVersion **2026.12.29**, 1,874 entries). Only CVE-2012-1823 listed (ransomware use: unknown; due date 2022-04-15). ✗ = not listed. (CVE-2010-2075, the UnrealIRCd backdoor, also not listed.)
EPSS values: FIRST API, all dated **2026-12-30** (score = probability of exploitation activity in the next 30 days; percentile = rank among all scored CVEs).

## 4. Observations

- **EPSS reorders the CVSS ranking.** PHP-CGI (CVE-2012-1823) is only CVSS 7.5 "High" (#10 by CVSS) but has the **highest EPSS of all: 0.99999** — practically certain to see exploitation attempts. TWiki (CVSS 10.0) sits at 2–5 %. Sorting by CVSS alone would have put PHP-CGI behind a dozen "Criticals".
- **Only 1 of 8 CVEs is in KEV** — PHP-CGI, the same one EPSS ranks highest. KEV only lists CVEs with confirmed in-the-wild exploitation that CISA has documented; **not listed ≠ not exploited**: vsftpd has an EPSS of 0.977 and public exploits, but no KEV entry.
- **Four CVEs above 0.78 EPSS:** PHP-CGI 0.99999 · vsftpd 0.977 · DistCC 0.882 · Tomcat 0.784 — all unauthenticated network paths to code execution.

- **Backdoors have no CVE → invisible to KEV and EPSS.** Ingreslock (#2) and dRuby (#4) score 10.0 with near-certain detection (QoD 99) but would drop out of a CVE-driven prioritisation. Exposure-based reasoning catches them.
- **The scanner actively triggered the vsftpd backdoor** ("Active Check" → shell on 6200). Active checks prove exploitability but are intrusive — relevant for production scanning policies.
- **Root cause is #12.** Every other finding exists because the OS and its packages are 18 years out of support. Real-world answer: decommission/replace; until then, mitigate and isolate (this lab's vmnet4 + scanner firewall is exactly that compensating control).
- **Mediums cluster around weak crypto** (SSLv2/v3, TLS 1.0/1.1, weak ciphers/keys, expired certs on 25 and 5432) — real, but not first-week work.

---

## 5. Decision — what to remediate in cycle 01

### 5.1 Picks and order

Rule applied: **unauthenticated network RCE first, ordered by exploitation likelihood (EPSS), KEV as a hard override, backdoors without CVE judged on exposure.** Order of work was easiest-first within that set, so the quick wins closed while the harder fix (PHP-CGI) was investigated.

| Pick | # | Finding | Why picked | Action | Type | Evidence |
|---|---|---|---|---|---|---|
| 1 | 1 | vsftpd 2.3.4 backdoor (21, 6200) | EPSS 0.977, unauth → root shell, scanner already triggered it | `/etc/xinetd.d/vsftpd`: `disable = yes`, xinetd restarted | remediate (service off) | `01-vsftpd-*` |
| 2 | 3 | DistCC RCE (3632) | EPSS 0.882, unauth command execution | `STARTDISTCC="false"`; init script sabotaged (`stop` → "not implemented", `restart` → "hah!") → process killed, `update-rc.d -f distcc remove`, `chmod -x /etc/init.d/distcc` | remediate (service off) | `02-distcc-*` |
| 3 | 2 | Ingreslock root shell (1524) | no CVE → invisible to KEV/EPSS, but CVSS 10 + unauth root shell | `/etc/inetd.conf` line 8 commented (read by xinetd in inetd-compat mode), xinetd restarted | remediate (service off) | `03-ingreslock-*` |
| 4 | 6 | Tomcat Manager default credentials (8180) | EPSS 0.784, default login → WAR deploy → RCE | all 3 `<user>` entries removed from `/etc/tomcat5.5/tomcat-users.xml` (no admin use case on this host); Tomcat itself kept running | remediate (access removed) | `04-tomcat-*` |
| 5 | 10 | PHP-CGI argument injection (80) | **KEV-listed**, EPSS 0.99999 (highest of all) | Apache runs every `.php` through `/cgi-bin/php` (`Action php5-cgi /cgi-bin/php` in `mods-enabled/php.conf`) → binary must stay. mod_rewrite rule in the VirtualHost returns 403 for query strings with no `=` and a `-`/`%2d` (PHP's official workaround) | **mitigate** (attack path blocked, vulnerable PHP 5.2.4 unchanged) | `05-phpcgi-*` |

Verified each fix twice: **vulnerability gone** (nmap closed / curl 401 / exploit check `no`) **and service still working** where it should keep running (Tomcat `/` 200, `dvwa/login.php` 200). All five re-checked after a reboot of msf2 → `06-post-reboot-verification.txt`.

### 5.2 Verification rescan

Task `02-verify-msf2` — same target, same scan config (Full and fast), unauthenticated. 2026-12-31 14:00–17:30 (3 h 30 min vs 52 min baseline). Report: `02-verify-msf2/02-verify-msf2.{csv,pdf}`, same filter (`levels=chml min_qod=70`).

**Totals**

| | Critical | High | Medium | Low | Total | Raw results | Error messages |
|---|---|---|---|---|---|---|---|
| 01 baseline | 13 | 7 | 39 | 6 | 65 | 621 | 1 |
| 02 verify | 6 | 5 | 36 | 6 | 53 | 598 | **61** |

**Findings gone (12) — no new findings appeared**

| Finding | Port | CVSS | Why gone | Verified by |
|---|---|---|---|---|
| vsftpd backdoor (Active Check) | 21 | 9.8 | Fix 1 | scan ✔ + nmap/manual ✔ |
| vsftpd backdoor (Active Check) | 6200 | 9.8 | Fix 1 | scan ✔ + nmap ✔ |
| FTP brute force default credentials | 21 | 7.5 | side effect of Fix 1 (no FTP on 21) | scan ✔ |
| Anonymous FTP login | 21 | 6.4 | side effect of Fix 1 | scan ✔ |
| FTP unencrypted cleartext login | 21 | 4.8 | side effect of Fix 1 | scan ✔ |
| DistCC RCE | 3632 | 9.3 | Fix 2 | scan ✔ + nmap ✔ |
| Ingreslock backdoor | 1524 | 10.0 | Fix 3 | scan ✔ + nmap ✔ |
| PHP-CGI argument injection (Active Check, CVE-2012-1823) | 80 | 7.5 | Fix 5 (mitigation) | scan ✔ + manual exploit check ✔ |
| Tomcat Server Administration default credentials | 8180 | 10.0 | Fix 4 | manual ✔ + targeted rescan 03 ✔ |
| Tomcat Manager/Host Manager default credentials | 8180 | 9.8 | Fix 4 | manual ✔ + targeted rescan 03 ✔ |
| HTTP brute force default credentials | 8180 | 9.8 | Fix 4 | manual ✔ + targeted rescan 03 ✔ |
| Tomcat cal2.jsp XSS (Active Check) | 8180 | 4.3 | **not fixed** — gone only because Tomcat was down | ✗ false "gone" — back in rescan 03 |

**Scan quality issue — port 8180.** Tomcat (Java process under `jsvc`) crashed during the scan (~14:27, `NullPointerException` in `RealmBase.findSecurityConstraints` in syslog), was respawned by its jsvc supervisor in a hung state, and HTTP plugins against it timed out (61 errors vs 1 in the baseline). Tomcat was stopped completely at 17:08 for the rest of the scan. Consequence: every 8180 result in report 02 is **not a valid verification** — the cal2.jsp XSS proves it (nothing was changed there, yet it "disappeared"). Fix 4 rests on the manual checks (`04-tomcat-curl-after.txt`, `06-post-reboot-verification.txt`) until a targeted 8180 rescan (`03-verify-tomcat`) is done.

**Tomcat retest (17:55):** clean restart, then `/` 200 · manager with `tomcat:tomcat` 401 · 50 rapid requests all 401 · `/` still 200 (`08-tomcat-retest-load.txt`). The empty user database alone does not crash Tomcat — the crash needs scanner-specific load.

**Targeted rescan `03-verify-tomcat` (18:52–18:59, port list `T:8180`, Full and fast):** 0 Critical / 0 High / 2 Medium / 2 Low · Tomcat stayed up the whole time. All three default-credential findings absent → **Fix 4 verified by the scanner**. `cal2.jsp XSS` is back (CVSS 4.3, never fixed) → confirms the plugins ran and that its absence in report 02 was false. Remaining 8180 finding: cleartext Basic Auth (Medium) — Tomcat still prompts for a login over HTTP, it just has no accounts. Report: `03-verify-tomcat/03-verify-tomcat.{csv,pdf}`.

**Expected vs actual:** a version-based PHP finding was expected to remain after the mitigation; the baseline only had the *active* check, so nothing version-based was left to stay. Prediction recorded as wrong.

### 5.3 Not fixed in cycle 01

**Deferred** (fixable, out of scope for this cycle — candidates for cycle 02):

| # | Finding | Reason for deferring | Planned fix |
|---|---|---|---|
| 4 | dRuby RCE (8787) | unauth RCE, but no CVE/EPSS; cycle 01 capped at 5 fixes | stop DRb service |
| 5 | rexec / r-services (512–514) | EPSS 0.019; same file as ingreslock (`/etc/inetd.conf`) → quick win next cycle | comment out `exec`, `login`, `shell` |
| 7 | PostgreSQL default creds (5432) | authenticated-by-default, no CVE | change password, bind to localhost |
| 8 | VNC weak password (5900) | QoD 70 (brute-force based) | strong password or stop VNC |
| 9 | TWiki command execution (80) | EPSS 0.02–0.05 | disable TWiki |
| 11 | UnrealIRCd auth spoofing | spoofing, not RCE; EPSS 0.013 | stop IRCd |
| — | 39 Medium / 6 Low (mostly weak TLS/SSH crypto) | not first-week work | — |

**Accepted risk:**

| # | Finding | Why accepted | Compensating control | Review |
|---|---|---|---|---|
| 12 | OS End of Life (Ubuntu 8.04) | no patches exist; repos dead; target has no internet | isolated host-only segment (vmnet4), scanner firewall drops all inbound from target, no route out | revisit if the target is ever connected elsewhere — real-world answer is decommission/replace |
| 10 | Residual: vulnerable PHP 5.2.4 remains installed | upgrade impossible (EOL) | rewrite rule blocks the known exploit path; any new path (e.g. a vhost without the rule) would reopen it | re-check whenever Apache config changes |

### 5.4 Process notes for the debrief

- **Configured ≠ applied.** DistCC's config said `false` while the process kept listening; its init script ignored the setting. Verify the effect (netstat/nmap), never only the config file.
- **Remediation can break the service.** Tomcat hung after a malformed `tomcat-users.xml` (closing tag deleted); PHP pages returned 404 after the php-cgi binaries were moved. Both caught by a service check, both rolled back. → always test config (`configtest`), keep a backup/rollback path, verify the service still works.
- **The report is a starting point, not the scope.** Greenbone tested `/cgi-bin/php`; `/cgi-bin/php5` was an identical, unreported door, and every `.php` page was reachable through the same handler.
- **A test is only valid if it can fail and succeed.** The first PHP-CGI check returned `no` on the vulnerable system (payload missing `cgi.force_redirect=0`) — a false negative that would have looked like a fix.
- **A missing finding is only proof if its check ran.** The Tomcat crash made every 8180 result unreliable; a finding nobody fixed (cal2.jsp XSS) "disappeared" too. Check the scan's error count before trusting a "gone".
- **Supervisors restart what you kill.** Killing the Tomcat JVM three times only produced new PIDs (13447 → 14680 → 15230 → 15692) — the root `jsvc` parents respawned it. Stopping a service means stopping its supervisor (same idea as systemd, Docker restart policies, malware persistence).
- **Clock drift.** msf2's clock was ~18 h behind (showed Dec 30 22:50 at real Dec 31 16:50) — every log timestamp on the target had to be translated.
- In production, account removal (Tomcat) and the rewrite rule would go through change management and the application owner first.

---

## Addendum, 2027-01-01

The original triage above is unchanged. A later review of the baseline CSV found these points:

- **Three High findings had no decision:** HTTP PUT/DELETE on `/dav/` (80), EasyPHP (80) and OpenSSL CCS (5432).
- **`/dav/` was the important one.** It has no CVE, so EPSS and KEV say nothing about it. A harmless test in cycle 01b showed that an uploaded PHP file is executed without a login. The scanner rated it 7.5; own rating: Critical (9.8). Fixed in cycle 01b.
- **The Tomcat EPSS value (0.784) does not apply.** CVE-2009-3548 describes the Windows installer of Tomcat; this target runs Linux. The fix was still right, because the scanner logged in with default credentials. The reason is exposure, not EPSS.
- **End of life is not the root cause of everything.** Backdoors, weak passwords and unsafe settings would also exist on a patched system.
- **SSH was not fully tested.** The scanner could not open an SSH connection to this old server, so the weak login `user:user` was missing from scans 01 and 02. Found and fixed in cycle 01b.

**Method change:** every Critical and High finding gets a written decision (fix, defer or accept). Findings without a CVE are judged on exposure.
