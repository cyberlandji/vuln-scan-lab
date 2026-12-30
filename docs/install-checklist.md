# VL — Installation Checklist (Phase 1)

Vulnerability Scan & Patch Lab · Greenbone (later Nessus) vs Metasploitable 2
Started: 2026-11-20 · Host: daily PC (Ubuntu, 16 GB RAM, 12 threads, VMware Workstation 25H2)

> Scope: installation and isolation only. First scan = next session.
> Rule: Metasploitable never on NAT/bridged. Don't run SocStation01 in parallel (RAM).

---

## Naming convention (fixed)

| Thing | Name |
|---|---|
| Scanner VM + hostname | `vl-scanner01` |
| Target VM | `vl-target-msf2` |
| Scan network | vmnet4 = "vl scan net" |
| Snapshots | `NN-description` (scanner), `pristine` (target) |
| Greenbone dir | `~/greenbone-community-container` (docs default) |

## Network plan (fixed)

| vmnet | Type | Subnet | Used by | VL role |
|---|---|---|---|---|
| vmnet1 | host-only (host adapter) | 192.168.252.0/24 | — | not used by VL |
| vmnet2 | host-only (host adapter) | 192.168.1.0/24 | OPNsense, np-* | not used by VL |
| vmnet3 | host-only | 172.16.148.0/24 | DMZ leg | not used by VL |
| **vmnet4** | **host-only, NO host adapter, DHCP on** | **192.168.77.0/24** | vl-scanner01 NIC2, vl-target-msf2 | **scan plane** |
| vmnet8 | NAT (only one allowed in VMware) | 172.16.251.0/24 | shared | scanner NIC1: feed sync, apt, SSH from host |

- Avoid 10.10.10.0/24 → Prism Box WireGuard (phase 2 conflict)
- Host has no adapter on vmnet4 → daily PC never touches the vulnerable segment

---

## Stage 0 — Network
- [x] vmnet4 created: host-only, DHCP on, 192.168.77.0/24, host adapter unticked
- [x] Saved in Virtual Network Editor

## Stage 1 — vl-scanner01
- [x] OS: Ubuntu Server **24.04 LTS** (version Greenbone's container docs target; 22.04 EOL 2027, 26.04 not in docs yet)
- [x] 1 processor × 4 cores · 6144 MB RAM · 80 GB single file, grows on demand
- [x] NIC1 = NAT (vmnet8) · **NIC2 = Custom → vmnet4**
- [x] CD/DVD → Ubuntu 24.04 ISO · [ ] "Connect at power on" ticked
- [x] Sound Card removed · USB Controller removed
- [x] Installer — Network: both NICs DHCP (static comes later in netplan)
- [x] Installer — Storage: **LVM unticked** → `/` uses the whole 80 GB (Docker + feeds live under `/`)
- [x] Installer: OpenSSH server ✔ (password auth on for now) · no featured snaps
- [x] Hostname `vl-scanner01` · user `cyberlandji`
- [x] Verify after boot (2026-11-25): ens32 = 172.16.251.141 (NAT) · ens33 = 192.168.77.128 (DHCP pool starts at .128) · **one default route, via ens32** · `/` 79 G
- [x] `apt update && apt full-upgrade` (+ reboot if required)
- [x] Utilities (lean — scanner is the protected box): `curl ca-certificates gnupg jq htop tcpdump nmap` · [ ] check `open-vm-tools`
- [x] SSH from host works · dedicated key `~/.ssh/vl-scanner01` (ed25519) · `~/.ssh/config` alias with `IdentitiesOnly yes` · [x] `ssh -v` confirms `Authenticated ... using "publickey"` (the `Accepted password` log line was the `ssh-copy-id` step)
- [x] Time zone: **Europe/Berlin** (CET +0100) · NTP active, clock synchronized · RTC stays UTC
  - Lesson: first `ssh-copy-id` failed with "Too many authentication failures" → agent offered every key, each counts against server's `MaxAuthTries` (default 6). Fix: `-o PubkeyAuthentication=no` for the copy; `IdentitiesOnly yes` prevents it afterwards.
- [x] Netplan (2026-11-26): ens33 **static 192.168.77.10/24, NO gateway** · applied with `netplan try` · DHCP route gone · default route only via ens32
  - `/etc/cloud/cloud.cfg.d/99-disable-network-config.cfg` → `network: {config: disabled}` (cloud-init no longer owns network config)
  - Own file `/etc/netplan/80-own-netplan-ens33-static.yaml` (`600`) — overrides `50-cloud-init.yaml` (untouched)
  - Lessons: **netplan = later file wins** (opposite of sshd = first wins) · key is `addresses` (double d) as a YAML list · `netplan generate` only validates, `try`/`apply` activates
- [x] Reboot test: ens33 still `.10` after boot (cloud-init no longer rewrites it)
- [x] Snapshot `01-base-os` taken 2026-11-26 05:55 (powered off) · [ ] fix typo "Ubutun" in description
- [x] CD/DVD: device kept · "Connected" + "Connect at power on" both unticked (ISO path only remembered, not attached)
- [x] `open-vm-tools`: active (running), enabled

**Stage 1 complete (2026-11-26).**

**Checkpoint 1:** SSH from host → scanner's vmnet8 IP works ✔ (`ssh vl-scanner-01`, key-only)

## Stage 2 — Greenbone Community Containers
- [x] Baseline BEFORE Docker (2026-11-26): `net.ipv4.ip_forward = 0` · `FORWARD` policy ACCEPT, no rules → **after Docker: re-run & compare**
  - Debrief question: policy is ACCEPT — so which value actually prevents routing vmnet8 ↔ vmnet4?
- [x] Docker CE from Docker's official apt repo (deb822 `docker.sources`) · `hello-world` ✔ (2026-12-03)
- [x] AFTER Docker: `ip_forward = 1` · `FORWARD` policy **DROP** · new chains `DOCKER-USER`, `DOCKER-FORWARD`
  - Finding: protection moved from kernel switch (`ip_forward=0`) to firewall policy (DROP). Scanner is now a router whose FORWARD chain blocks non-Docker traffic. If the policy ever goes back to ACCEPT → vmnet8 ↔ vmnet4 forwarding possible.
  - `DOCKER-USER` = Docker's chain for own forwarding rules (not overwritten by Docker)
  - [ ] Decision (debrief): accept DROP policy as sufficient, or add explicit DOCKER-USER rule? · Stage 4 test proves it
- [x] Decision: no `docker` group for now → use `sudo` · [ ] research what group membership means (debrief)
- [x] Compose file downloaded to `~/greenbone-community-container/` (project set in file, no `-p`)
- [x] `pull` + `up -d` (2026-12-03): 39/39 up, containers healthy · `gpg-data` Exited = one-shot init (normal) · gvmd 26.43.0
  - nginx (TLS) now fronts GSA: ports bound to **127.0.0.1** only (see `ps` PORTS column)
  - Log: `User created.` then `Failed to create user: Invalid characters in user name` → [x] `gvmd --get-users` lists only `admin` → failed 2nd attempt harmless (debrief note)
  - CERT feed done · SCAP done (CVE files + CVSS/CPE counts) · scan configs created · `Data objects feed sync finished` (2026-12-03 02:13 local)
  - ⚠️ `update_epss_scores: EPSS scores file ... not found` → no EPSS in Greenbone (check UI) · fallback: look up EPSS at FIRST + KEV at CISA manually during triage
  - [x] UI (2026-12-03 02:37): **NVTs 196,161** · "feed syncing" banner gone · [x] Feed Status all **Current**: NVT 20261202T1345 · SCAP 20261202T0224 · CERT 20261202T0742 · GVMD_DATA 20261202T0503 (record feed version with every scan report)
  - EPSS: NVT list has EPSS Score/Percentile columns → all **N/A** (column exists, data missing) → FIRST lookup during triage

**Checkpoint 2 passed (2026-12-03).**
- [ ] Watch `gvmd` logs until first feed load (NVT/SCAP/CERT) settles — long, don't scan before
- [x] Admin password changed (2026-12-03, leading space → not in history; quotes belong to the command, not the password)
- [x] After reboot: containers **autostart** (`compose ps` shows "Up 2 minutes" — `ps` only lists, never starts) · UI loads ✔
  - **Session routine:** start VM → `ssh vl-scanner-01` (tunnel opens) → `https://127.0.0.1:4000`
- ⚠️ Disk after feed import: **75.2%** of 78 GB (~19 GB free) · VMware cannot expand a disk that has snapshots → **Decision: grow to 120 GB now** (capacity story: 60 → 80 → 120 GB)
  - Before (2026-12-03): `docker system df` → images 12.8 GB · **volumes 42.5 GB** (feeds + DB) · reclaimable ~0 · `/` 59 G used, 16 G free (**79%**)
  - [x] (2026-12-03) poweroff → deleted snapshot `01-base-os` → Expand to 120 GB → `lsblk` (sda 120G, sda1 1M BIOS boot, sda2 80G = last partition) → `growpart /dev/sda 2` → `resize2fs /dev/sda2` (online) → **`/` 118G, 59G used, 54G free (53%)**
  - Note: no `01-base-os` snapshot anymore → `02-greenbone-synced` is the only restore point
- [ ] `df -h` checked
- [x] Web UI reachable from host (2026-12-03) via **SSH local port forward**: `ssh -L 4000:127.0.0.1:443 vl-scanner-01` → `https://127.0.0.1:4000` (self-signed cert)
  - nginx publishes 443 + 9392 on scanner's 127.0.0.1 only · forwarded port 4000 also bound to host's localhost only → **UI never exposed on any network**; tunnel exists only while SSH session is open
  - Lesson: `127.0.0.1` in the host browser = the host itself, not the scanner
  - [x] Permanent (2026-12-03): `LocalForward 4000 127.0.0.1:443` in **host's** `~/.ssh/config` (client config — no service restart needed) · verified with `ssh -G vl-scanner-01 | grep -i localforward` · plain `ssh vl-scanner-01` → UI loads ✔
  - Note: a 2nd parallel SSH session shows `bind: Address already in use` — harmless
  - Optional: `ssh -N vl-scanner-01` for a tunnel-only window
- [x] GSA user setting: time zone UTC → Europe/Berlin
- ⚠️ Disk: `/` at 65.9% of 78 GB after images + feeds (was 8.7%) → watch `df -h /`, `docker system df` · Nessus parked (see below)
- [x] Snapshot **`02-baseline-greenbone`** (2026-12-03 03:31, powered off) — only restore point

**Stage 2 complete (2026-12-03).** Debrief: `claude/vl-debrief-01-scanner-setup.md`

**Checkpoint 2:** GSA loads in host browser · SecInfo → NVTs count is large, not 0

## GitHub — own repo `vuln-scan-lab`
- Commit locally after every stage · **first push after Stage 4** (complete, tested environment) · then one push per scan cycle
- Before push: no Greenbone admin password, no private keys, no real `~/.ssh/config` paths (private lab IPs are fine)
- Structure:
```
vuln-scan-lab/
├── README.md
├── docs/ (architecture.md + draw.io, install-checklist.md, debriefs/)
├── scans/
│   ├── greenbone/01-baseline-msf2/
│   └── nessus/.gitkeep          ← same cycle names later
└── comparison/                  ← Greenbone vs Nessus, same target/state
```

## Stage 3 — vl-target-msf2 (Metasploitable 2)
- [ ] Downloaded from SourceForge (project "metasploitable" → Metasploitable2), unzipped into `~/vmware/vl-target-msf2/`
- [ ] Opened .vmx (NOT started) · renamed to `vl-target-msf2` · extra NICs removed · optional: remove USB/Sound
- [ ] First start: "I copied it" (own MAC) · keyboard is US layout (y/z swapped)
- [ ] **Before first boot:** NIC → Custom → vmnet4
- [x] Login msfadmin/msfadmin · `ifconfig eth0` → **192.168.77.129** (DHCP), MAC `00:0c:29:b2:b6:d7` (2026-12-03) — check IP before each scan
  - Metasploitable 2 = **Ubuntu 8.04 Linux** (not FreeBSD like OPNsense) · US keyboard → `sudo loadkeys de` (runtime only, pristine untouched)
- [x] Clean shutdown (old kernel stops at `System halted` → VMware Power Off is safe then) · snapshot **`pristine`** taken (2026-12-03 ~04:07)
  - Shutdown log already previews attack surface: apache2, Tomcat 5.5, Samba, NFS, Postfix, xinetd, MySQL, PostgreSQL 8.3, ProFTPD, BIND

**Stage 3 complete (2026-12-03).**

## Stage 4 — Isolation tests (must pass before first scan)

| Test | Expected | Result |
|---|---|---|
| Target → internet (`ping 8.8.8.8`) | fails | |
| Host → target | fails | |
| Scanner → target | works | |
| Scanner: `sysctl net.ipv4.ip_forward` (after Docker!) | ? → investigate | |

- [ ] **Open question:** what does Docker do to `ip_forward` and the FORWARD chain policy? Accept (document) or harden?

---

## Firewall design on vl-scanner01 (write rules AFTER Docker install)

Principle: enforce on the machine the attacker does NOT control → the scanner protects itself. Management plane ≠ scan plane. Default deny.

| Direction | Rule | Status |
|---|---|---|
| Target → scanner (vmnet4, inbound) | allow replies to scanner-started connections (stateful/conntrack), deny NEW | design ✔ |
| Scanner → target (vmnet4, outbound) | allow all (scanning = random source ports, many dest ports) | design ✔ |
| Host → scanner (vmnet8, inbound) | SSH + ? (depends on gsad solution) · **from host's vmnet8 IP only**, not whole vmnet8 | open |
| Scanner → internet (vmnet8, outbound) | 80, 443, DNS, NTP — **check TCP/UDP per service** · optional at basics level (else accepted risk) | open |

Traps to remember:
- Docker writes its own iptables rules → published ports (GSA) bypass INPUT; `ufw deny` may not work as expected. **Test from the other side.**
- Nessus (later) listens on all interfaces by default → reachable from vmnet4 → covered by the inbound rule above?

---

## Hardening backlog
- [x] SSH key-only auth (2026-11-26): own drop-in `.conf` in `/etc/ssh/sshd_config.d/` sorted before `50-cloud-init.conf` · password-only login → `Permission denied (publickey)` ✔ · key login ✔ · [ ] confirm with `sshd -T | grep -iE "passwordauth|kbdinteractive"`
- Note: banner offers 26.04.1 LTS → **do not** `do-release-upgrade` (stay on 24.04, Greenbone-documented)
  - Check `/etc/ssh/sshd_config.d/` too (read first, first value wins) · `sshd -t` · `sshd -T | grep -i passwordauth` · keep a session open, test in a new one · `ssh -o PubkeyAuthentication=no` must be refused

## PARKED — Nessus Essentials
- Decision (2026-12-03): **no Nessus on vl-scanner01** — disk too tight after Greenbone (~66% of 78 GB). Phase 1 = OpenVAS/Greenbone only.
- Possible later: **standalone Nessus VM**, never running in parallel with vl-scanner01 → comparison exercise still possible (both scanners, one after the other, vs same `pristine` target). Decide after phase 1.

## Debrief notes (fill during session)
- Decisions:
- Accepted risks:
- Problems / fixes:
