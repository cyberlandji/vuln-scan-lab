# vuln-scan-lab

Hands-on vulnerability management lab: **scan → prioritise → remediate → verify**, end to end, on an isolated VMware network.

Scanner: **Greenbone Community Edition (OpenVAS)** · Target: **Metasploitable 2** · Prioritisation beyond CVSS: **CISA KEV, EPSS, exposure**

> Status: lab built and isolation-tested (Stages 0–4) · **Cycle 01 complete**: baseline scan → triage → 5 fixes → verification rescan.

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
configs/                     scanner host firewall script + systemd unit · msf2-remediation.md (exact target changes)
scans/
├── greenbone/
│   ├── 01-baseline-msf2/    baseline report, triage.md, evidence/
│   ├── 02-verify-msf2/      verification rescan report
│   └── 03-verify-tomcat/    targeted 8180 rescan
└── nessus/                  reserved — planned comparison on a standalone VM
comparison/                  Greenbone vs Nessus, same target, same state
```

## Cycle 01 at a glance

| | Critical | High | Medium | Low | Total |
|---|---|---|---|---|---|
| Baseline `01-baseline-msf2` | 13 | 7 | 39 | 6 | **65** |
| Verification `02-verify-msf2` | 6 | 5 | 36 | 6 | **53** |

**The steps:**
1. **Scan** — unauthenticated Greenbone *Full and fast* scan of the target.
2. **Triage** — shortlist scored on CVSS, CISA KEV, EPSS (looked up at FIRST) and exposure. The top item by risk (PHP-CGI, CVSS 7.5, KEV-listed, EPSS 0.99999) was ranked ~10th by CVSS alone.
3. **Remediate / mitigate** — vsftpd backdoor, DistCC, ingreslock root shell, Tomcat default accounts removed; PHP-CGI mitigated with an Apache rewrite rule (the binary is the `.php` handler and can't be removed on this EOL box).
4. **Verify** — before/after evidence per fix, reboot persistence test, full rescan. 12 findings gone, 0 new. A Tomcat crash during the rescan made the 8180 results invalid → documented, then closed with a clean retest and a targeted rescan.
5. **Document** — decisions, accepted risks (OS end of life, residual PHP), deferred items, lessons.

Details: [triage](scans/greenbone/01-baseline-msf2/triage.md) · [debrief](docs/debriefs/03-cycle01-remediation.md) · [evidence](scans/greenbone/01-baseline-msf2/evidence/)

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
- [ ] Cycle A1: authenticated vs unauthenticated scan of msf2, deferred quick wins, scanner overrides
- [ ] Cycle 02: real patching on a target with working updates — SLAs, change ticket, staged patch window, rescan
- [ ] Comparison: Greenbone vs Nmap NSE (`--script "vuln and not dos"`) on the same target state — coverage, false positives, speed (replaces the parked Nessus comparison)
- [ ] Phase 2: authenticated scan of a Windows endpoint, triaged from the Elastic Defend side ("scan or attack?")
