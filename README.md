# vuln-scan-lab

Hands-on vulnerability management lab: **scan → prioritise → remediate → verify**, end to end, on an isolated VMware network.

Scanner: **Greenbone Community Edition (OpenVAS)** · Target: **Metasploitable 2** · Prioritisation beyond CVSS: **CISA KEV, EPSS, exposure**

> Status: lab built and isolation-tested (Stages 0–4) · **Cycle 01 complete**: baseline scan → triage → 5 fixes → verification rescan · **Cycle 01b**: authenticated scan, fixes and verification done, triage and debrief in progress.

---

## Architecture

| Component | Details |
|---|---|
| Host | Ubuntu laptop, 16 GB RAM, VMware Workstation |
| `vl-scanner01` | Ubuntu Server 24.04 LTS · 4 vCPU · 6 GB · 120 GB · Docker CE + Greenbone Community Containers |
| `vl-target-msf2` | Metasploitable 2 (Ubuntu 8.04, 2008) — intentionally vulnerable |
| Scan network | vmnet4, host-only, 192.168.77.0/24, **no host adapter** — the host never touches the vulnerable segment |
| Management | scanner NIC on NAT (feeds/updates) · SSH key-only · web UI bound to localhost, reached only through an SSH tunnel |
| Host firewall | stateful, default deny, IPv4 + IPv6, Docker-aware, loaded before the network at boot — see [`configs/`](configs/) |

Design principles: management plane ≠ scan plane · controls enforced on the machine the attacker doesn't control · default deny.

## Repository layout

```
docs/
├── install-checklist.md     step-by-step build log with decisions
└── debriefs/                one debrief per session: findings, decisions, accepted risks
configs/                     scanner host firewall script + systemd unit · msf2-remediation.md (exact target changes) · scanner SSH exception + check script
scans/
├── greenbone/
│   ├── cycle01/
│   │   ├── triage.md            decisions and rescan comparison
│   │   ├── evidence/            before/after per fix
│   │   ├── 01-baseline-msf2/    baseline report
│   │   ├── 02-verify-msf2/      verification rescan
│   │   └── 03-verify-tomcat/    targeted 8180 rescan
│   ├── cycle01b/
│   │   ├── evidence/            before/after per fix
│   │   ├── 04-unauth-msf2/      scan without login
│   │   ├── 05-auth-msf2/        scan with SSH login
│   │   ├── 06-unauth-ssh/       port 22 only, without login
│   │   └── 07-verify-msf2-auth/ verification after the fixes
│   └── cycle02/                 planned
└── nmap-nse/
    └── cycle02/                 planned
comparison/                      Greenbone vs Nmap NSE (cycle 02)
```

## Cycle 01 at a glance

| | Critical | High | Medium | Low | Total |
|---|---|---|---|---|---|
| Baseline `01-baseline-msf2` | 13 | 7 | 39 | 6 | **65** |
| Verification `02-verify-msf2` | 6 | 5 | 36 | 6 | **53** |

**The steps:**
1. **Scan** — unauthenticated Greenbone *Full and fast* scan of the target.
2. **Triage** — shortlist scored on CVSS, CISA KEV, EPSS (looked up at FIRST) and exposure. The top item by risk (PHP-CGI, CVSS 7.5, KEV-listed, EPSS 0.99999) was only about 12th by CVSS alone.
3. **Remediate / mitigate** — vsftpd backdoor, DistCC, ingreslock root shell, Tomcat default accounts removed; PHP-CGI mitigated with an Apache rewrite rule (the binary is the `.php` handler and can't be removed on this EOL box).
4. **Verify** — before/after evidence per fix, reboot persistence test, full rescan. 12 findings no longer reported, 0 new: 10 fixed, 1 mitigated (PHP-CGI) and 1 missing only because Tomcat had crashed (`cal2.jsp` XSS, back in the targeted rescan). The crash made the 8180 results invalid → documented, then closed with a clean retest and a targeted rescan.
5. **Document** — decisions, accepted risks (OS end of life, residual PHP), deferred items, lessons.

Details: [triage](scans/greenbone/cycle01/triage.md) · [debrief](docs/debriefs/03-cycle01-remediation.md) · [evidence](scans/greenbone/cycle01/evidence/)

## Cycle 01b at a glance

Same target, but one question: **what does a scan see with a login that it misses without one?**

| | Critical | High | Medium | Low | Total |
|---|---|---|---|---|---|
| `04-unauth-msf2` (without login) | 7 | 5 | 37 | 6 | **55** |
| `05-auth-msf2` (with SSH login) | 34 | 40 | 140 | 16 | **230** |
| `07-verify-msf2-auth` (after the fixes) | 29 | 38 | 131 | 15 | **213** |

- **Most of the difference are missing updates.** 162 of the 175 additional findings are Ubuntu security advisories, which an end-of-life system can no longer install.
- **A failed login looks like a clean result.** The first authenticated scan never logged in, because the scanner refused the target's old SSH algorithms. Only the target's own `auth.log` showed it.
- **The same problem hid a real finding.** Once SSH worked, a scan *without* credentials (`06`) also found the weak login `user:user`. Earlier scans had missed it silently.
- **A High finding without a CVE was really critical.** `/dav/` allowed uploads without a login, and a harmless test proved that uploaded PHP code was executed. EPSS and KEV cannot flag this.
- **Verification:** 16 findings fixed, 0 new. One more (`cal2.jsp` XSS) is missing only because Tomcat hung during the scan, so it counts as not tested.

### How scan 06 proved it

`user:user` first appeared in the authenticated scan. Was it found because of the login, or because SSH finally worked? Scan `06-unauth-ssh` answers that: port 22 only, no credential.

| Scan | Credential | Scanner can open SSH | `user:user` found |
|---|---|---|---|
| `04-unauth-msf2` | no | no | no |
| `05-auth-msf2` | yes | yes | yes |
| `06-unauth-ssh` | **no** | **yes** | **yes** |

So the login was not the reason. Anyone on the network could have used this account. The fair split is **56 findings visible without a login** and **174 visible only with one**.

Changes: [`configs/msf2-remediation.md`](configs/msf2-remediation.md) · Evidence: [`cycle01b/evidence/`](scans/greenbone/cycle01b/evidence/)

## Debriefs

- [01 — Scanner setup (Stages 0–2)](docs/debriefs/01-scanner-setup.md)
- [02 — Host firewall & isolation tests (Stage 4)](docs/debriefs/02-firewall-isolation.md)
- [03 — Cycle 01: baseline, remediation, verification](docs/debriefs/03-cycle01-remediation.md)

## Roadmap

- [x] Stage 0–1: network design, scanner VM, SSH hardening, static scan IP
- [x] Stage 2: Docker CE, Greenbone, feeds, UI via SSH tunnel, disk sizing (60 → 80 → 120 GB)
- [x] Stage 3: Metasploitable 2 on the isolated segment, `pristine` snapshot
- [x] Stage 4: host firewall (stateful, default deny, IPv4 + IPv6, Docker-aware) + 7 isolation tests passed
- [x] Cycle 01: baseline scan → triage (CVSS + KEV + EPSS + exposure) → remediate/mitigate → verify
- [ ] Cycle 01b: authenticated vs unauthenticated scan of msf2 ✔ · fixes and verification ✔ · triage, scanner override and debrief still open
- [ ] Cycle 02: real patching on a target with working updates — SLAs, change ticket, staged patch window, rescan · includes the Greenbone vs Nmap NSE comparison · final test: does a fully patched server with an unsafe WebDAV setting have the same hole?
- [ ] Phase 2: authenticated scan of a Windows endpoint, triaged from the Elastic Defend side ("scan or attack?")
