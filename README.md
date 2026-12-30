# vuln-scan-lab

Hands-on vulnerability management lab: **scan → prioritise → remediate → verify**, end to end, on an isolated VMware network.

Scanner: **Greenbone Community Edition (OpenVAS)** · Target: **Metasploitable 2** · Prioritisation beyond CVSS: **CISA KEV, EPSS, exposure**

> Status: lab environment built and isolation-tested (Stages 0–4). Next: scan cycle 01.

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
configs/                     scanner host firewall script + systemd unit
scans/
├── greenbone/               one folder per scan cycle (report, triage, prioritisation, verify)
└── nessus/                  reserved — planned comparison on a standalone VM
comparison/                  Greenbone vs Nessus, same target, same state
```

## Debriefs

- [01 — Scanner setup (Stages 0–2)](docs/debriefs/01-scanner-setup.md)
- [02 — Host firewall & isolation tests (Stage 4)](docs/debriefs/02-firewall-isolation.md)

## Roadmap

- [x] Stage 0–1: network design, scanner VM, SSH hardening, static scan IP
- [x] Stage 2: Docker CE, Greenbone, feeds, UI via SSH tunnel, disk sizing (60 → 80 → 120 GB)
- [x] Stage 3: Metasploitable 2 on the isolated segment, `pristine` snapshot
- [x] Stage 4: host firewall (stateful, default deny, IPv4 + IPv6, Docker-aware) + 7 isolation tests passed
- [ ] Cycle 01: baseline scan → triage (CVSS + KEV + EPSS + exposure) → patch → verify
- [ ] Phase 2: authenticated scan of a Windows endpoint, triaged from the Elastic Defend side ("scan or attack?")
