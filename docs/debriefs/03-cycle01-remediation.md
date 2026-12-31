# Debrief 03 — Cycle 01: baseline scan, remediation, verification

**Dates:** 2026-12-30 → 2026-12-31 · **Target:** `vl-target-msf2` (Metasploitable 2, 192.168.77.129) · **Scanner:** Greenbone Community Edition, unauthenticated, *Full and fast*

Full triage, decision table and rescan comparison: [`scans/greenbone/01-baseline-msf2/triage.md`](../../scans/greenbone/01-baseline-msf2/triage.md)

---

## 1. What was done

| Step | Result |
|---|---|
| Feed update | NVT / SCAP / CERT / GVMD_DATA current (2026-12-30) · Greenbone delivers no EPSS data → looked up manually at FIRST |
| Baseline scan `01-baseline-msf2` | 52 min · **65 findings** (13 Critical / 7 High / 39 Medium / 6 Low) at QoD ≥ 70 |
| Triage | 12-item shortlist scored on CVSS + **CISA KEV** + **EPSS** + **exposure** |
| Remediation | 5 fixes (4 remediations, 1 mitigation), each with before/after evidence |
| Persistence check | msf2 rebooted → all 5 fixes re-verified (`06-post-reboot-verification.txt`) |
| Verification scan `02-verify-msf2` | **53 findings** (6 / 5 / 36 / 6) · 12 gone, 0 new · Tomcat crashed mid-scan → 8180 results invalid |
| Tomcat retest | clean restart, 50-request load test passed · targeted rescan `03-verify-tomcat` (7 min, Tomcat stable): default credentials absent → **Fix 4 verified by scanner**; unfixed cal2.jsp XSS back → report 02's "gone" confirmed false |

## 2. Prioritisation — why these five

| # | Finding | CVSS | EPSS | KEV | Exposure |
|---|---|---|---|---|---|
| 1 | vsftpd 2.3.4 backdoor (21, 6200) | 9.8 | 0.977 | ✗ | unauth → root shell |
| 2 | DistCC RCE (3632) | 9.3 | 0.882 | ✗ | unauth → command execution |
| 3 | Ingreslock root shell (1524) | 10.0 | — (no CVE) | — | unauth → root shell |
| 4 | Tomcat Manager default credentials (8180) | 9.8 | 0.784 | ✗ | default login → WAR deploy → RCE |
| 5 | PHP-CGI argument injection (80) | **7.5** | **0.99999** | **✅** | unauth → code execution |

Key observations:
- **CVSS alone would have buried the most urgent item.** PHP-CGI is "only" High (7.5) but is the one KEV-listed CVE and has the highest EPSS of the whole report.
- **Not in KEV ≠ safe.** vsftpd: EPSS 0.977, public exploits, no KEV entry.
- **CVE-less backdoors are invisible to KEV/EPSS.** Ingreslock only made the list through exposure reasoning.

## 3. Remediation — what changed on the target

| Fix | Action | Type |
|---|---|---|
| vsftpd | `/etc/xinetd.d/vsftpd` → `disable = yes`, xinetd restarted | remediate |
| DistCC | `STARTDISTCC="false"` had no effect — the init script is sabotaged (`stop` → "not implemented", `restart` → "hah!"). Process killed, `update-rc.d -f distcc remove`, `chmod -x /etc/init.d/distcc` | remediate |
| Ingreslock | `/etc/inetd.conf` line 8 commented out (xinetd reads it in inetd-compat mode) | remediate |
| Tomcat | all `<user>` entries removed from `tomcat-users.xml` — no admin use case on this host. Tomcat keeps serving. | remediate |
| PHP-CGI | `php-cgi` is Apache's `.php` handler (`Action php5-cgi /cgi-bin/php`) → cannot be removed. mod_rewrite rule in the VirtualHost returns 403 for query strings with no `=` and a `-` (PHP's official workaround) | **mitigate** |

## 4. What went wrong — and what it taught

| Problem | How it was caught | Lesson |
|---|---|---|
| DistCC config set to `false`, port still open | netstat / nmap after the change | **Configured ≠ applied.** Verify the effect, not the config file. |
| Tomcat hung after the edit (closing `</tomcat-users>` deleted → malformed XML) | service check: `000` instead of `401` | A remediation can break the service. Validate config, keep a rollback path. |
| PHP pages returned 404 after moving the php-cgi binaries | service check on `dvwa/login.php` | Investigate the wiring before removing anything. Rolled back from the backup, switched to a mitigation. |
| First PHP-CGI exploit check returned `no` on the vulnerable system | re-run with Greenbone's full payload (`cgi.force_redirect=0`) | **A test is only valid if it can succeed.** A broken test looks exactly like a successful fix. |
| `/cgi-bin/php5` was an identical, unreported entry point | reading the directory, not just the report | The scan report is a starting point, not the scope. |
| Tomcat crashed during the verification scan (61 plugin timeouts vs 1 in the baseline) | error count + curl `000` + syslog `NullPointerException` | **A missing finding is only proof if its check ran.** An unfixed Tomcat XSS "disappeared" from report 02 too. |
| Killing the Tomcat JVM kept producing new PIDs | `ps` after each kill | **Supervisors restart what you kill** — the root `jsvc` parents had to be stopped. |
| Target clock ~18 h behind | syslog timestamps vs real time | Time sync matters for any log correlation. |

## 5. Decisions and accepted risks

**Accepted:**
- **OS end of life (Ubuntu 8.04).** No patches exist. Compensating control: isolated host-only segment, scanner firewall drops everything inbound from the target, no route out.
- **Residual PHP 5.2.4.** Stays installed behind the rewrite rule; any config change that drops the rule reopens CVE-2012-1823.

**Deferred to a later cycle:** dRuby (8787), r-services (512–514), PostgreSQL default credentials, VNC weak password, TWiki, UnrealIRCd, Medium/Low crypto findings.

**Production note:** account removal and the Apache rule would go through change management and the application owner first.

## 6. Evidence

All in [`scans/greenbone/01-baseline-msf2/evidence/`](../../scans/greenbone/01-baseline-msf2/evidence/), numbered per fix:
`00` baseline nmap · `01` vsftpd · `02` DistCC · `03` ingreslock · `04` Tomcat · `05` PHP-CGI (including the failed first attempt) · `06` post-reboot verification · `07` Tomcat crash during scan · `08` Tomcat retest.

Reports: `01-baseline-msf2.{csv,pdf}` · `../02-verify-msf2/02-verify-msf2.{csv,pdf}` · `../03-verify-tomcat/` (targeted 8180 rescan).

## 7. Next

- **Cycle A1 (msf2):** authenticated (SSH) scan vs unauthenticated · close the deferred quick wins · Greenbone overrides for mitigated findings.
- **Cycle 02:** new target with working updates → real patching, SLAs, change ticket, staged patch window, authenticated vs unauthenticated baseline.
- **Phase 2:** authenticated scan of a Windows endpoint, triaged from the Elastic Defend side.
