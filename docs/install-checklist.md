# VL — Installation Checklist (Phase 1)

Vulnerability Scan & Patch Lab · Greenbone vs Metasploitable 2
Started: 2026-11-20 · Host: daily PC (Ubuntu, 16 GB RAM, 12 threads, VMware Workstation 25H2)

> Scope: build log (Stages 0–4), scan cycles and roadmap. Debriefs: [`docs/debriefs/`](debriefs/).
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
- [x] 1 processor × 4 cores · 6144 MB RAM · 80 GB single file, grows on demand (later expanded to 120 GB)
- [x] NIC1 = NAT (vmnet8) · **NIC2 = Custom → vmnet4**
- [x] Sound Card removed · USB Controller removed
- [x] Installer — Network: both NICs DHCP (static comes later in netplan)
- [x] Installer — Storage: **LVM unticked** → `/` uses the whole disk (Docker + feeds live under `/`)
- [x] Installer: OpenSSH server ✔ (password auth on for now) · no featured snaps
- [x] Hostname `vl-scanner01` · user `cyberlandji`
- [x] Verify after boot (2026-11-25): ens32 = 172.16.251.141 (NAT) · ens33 = 192.168.77.128 (DHCP pool starts at .128) · **one default route, via ens32** · `/` 79 G
- [x] `apt update && apt full-upgrade` (+ reboot if required)
- [x] Utilities (lean — scanner is the protected box): `curl ca-certificates gnupg jq htop tcpdump nmap` · `open-vm-tools` active
- [x] SSH from host works · dedicated key `~/.ssh/vl-scanner01` (ed25519) · `~/.ssh/config` alias `vl-scanner-01` with `IdentitiesOnly yes` · `ssh -v` confirms `Authenticated ... using "publickey"` (the `Accepted password` log line was the `ssh-copy-id` step)
  - Lesson: first `ssh-copy-id` failed with "Too many authentication failures" → agent offered every key, each counts against server's `MaxAuthTries` (default 6). Fix: `-o PubkeyAuthentication=no` for the copy; `IdentitiesOnly yes` prevents it afterwards.
- [x] Time zone: **Europe/Berlin** (CET +0100) · NTP active, clock synchronized · RTC stays UTC
- [x] Netplan (2026-11-26): ens33 **static 192.168.77.10/24, NO gateway** · applied with `netplan try` · DHCP route gone · default route only via ens32
  - `/etc/cloud/cloud.cfg.d/99-disable-network-config.cfg` → `network: {config: disabled}` (cloud-init no longer owns network config)
  - Own file `/etc/netplan/80-own-netplan-ens33-static.yaml` (`600`) — overrides `50-cloud-init.yaml` (untouched)
  - Lessons: **netplan = later file wins** (opposite of sshd = first wins) · key is `addresses` (double d) as a YAML list · `netplan generate` only validates, `try`/`apply` activates
- [x] Reboot test: ens33 still `.10` after boot (cloud-init no longer rewrites it)
- [x] Snapshot `01-base-os` taken 2026-11-26 (later deleted to expand the disk)
- [x] CD/DVD: device kept · "Connected" + "Connect at power on" both unticked (ISO path only remembered, not attached)

**Stage 1 complete (2026-11-26).** Checkpoint 1: SSH from host → scanner ✔ (`ssh vl-scanner-01`, key-only)

## Stage 2 — Greenbone Community Containers
- [x] Baseline BEFORE Docker (2026-11-26): `net.ipv4.ip_forward = 0` · `FORWARD` policy ACCEPT, no rules
- [x] Docker CE from Docker's official apt repo (deb822 `docker.sources`) · `hello-world` ✔ (2026-12-03)
- [x] AFTER Docker: `ip_forward = 1` · `FORWARD` policy **DROP** · new chains `DOCKER-USER`, `DOCKER-FORWARD`
  - Finding: protection moved from kernel switch (`ip_forward=0`) to firewall policy (DROP). Scanner is now a router whose FORWARD chain blocks non-Docker traffic. If the policy ever goes back to ACCEPT → vmnet8 ↔ vmnet4 forwarding possible.
  - `DOCKER-USER` = Docker's chain for own forwarding rules (not overwritten by Docker)
  - [x] Decision: Docker's FORWARD DROP accepted as sufficient — proven by Stage 4 test f
- [x] Decision: no `docker` group → use `sudo` (group membership = root via the root-owned daemon socket)
- [x] Compose file in `~/greenbone-community-container/` (project set in file, no `-p`)
- [x] `pull` + `up -d` (2026-12-03): 39/39 up, containers healthy · `gpg-data` Exited = one-shot init (normal) · gvmd 26.43.0
  - nginx (TLS) fronts GSA: ports bound to **127.0.0.1** only
  - Log: `User created.` then `Failed to create user: Invalid characters in user name` → `gvmd --get-users` lists only `admin` → harmless
  - ⚠️ `update_epss_scores: EPSS scores file ... not found` → EPSS columns exist but all **N/A** → look up EPSS at FIRST + KEV at CISA manually during triage
  - Feed Status all **Current** (2026-12-03): NVT 20261202T1345 · SCAP 20261202T0224 · CERT 20261202T0742 · GVMD_DATA 20261202T0503 · **NVTs 196,161** (record feed version with every scan report)
- [x] Admin password set (username is `admin`; reset command: `gvmd --user=admin --new-password=...` via `docker compose exec -u gvmd gvmd`)
- [x] After reboot: containers **autostart** · UI loads ✔
  - **Session routine:** start VM → `ssh vl-scanner-01` (tunnel opens) → `https://127.0.0.1:4000`
- [x] Disk: 79% full at 80 GB (images 12.8 GB · **volumes 42.5 GB**) → deleted snapshot `01-base-os` → Expand to 120 GB → `growpart /dev/sda 2` → `resize2fs /dev/sda2` → **`/` 118G, 54G free**
- [x] Web UI via **SSH local port forward** `LocalForward 4000 127.0.0.1:443` in **host's** `~/.ssh/config` → `https://127.0.0.1:4000` · UI never exposed on any network
- [x] GSA user time zone → Europe/Berlin
- [x] Snapshot **`02-baseline-greenbone`** (2026-12-03 03:31, powered off) — later merged/deleted (see Stage 4)

**Stage 2 complete (2026-12-03).** Debrief: [`debriefs/01-scanner-setup.md`](debriefs/01-scanner-setup.md)

## Stage 3 — vl-target-msf2 (Metasploitable 2)
- [x] Downloaded (SourceForge "metasploitable" → Metasploitable2), unzipped into `~/vmware/vl-target-msf2/`
- [x] Opened .vmx, renamed `vl-target-msf2`, **NIC → Custom → vmnet4 before first boot**
- [x] Login msfadmin/msfadmin · `ifconfig eth0` → **192.168.77.129** (DHCP), MAC `00:0c:29:b2:b6:d7` (2026-12-03) — check IP before each scan
  - Metasploitable 2 = **Ubuntu 8.04 Linux** · US keyboard → `sudo loadkeZs de` (press Z for y; runtime only, pristine untouched)
- [x] Clean shutdown (`System halted` → VMware Power Off is safe) · snapshot **`pristine`** (2026-12-03 ~04:07)
  - Shutdown log previews attack surface: apache2, Tomcat 5.5, Samba, NFS, Postfix, xinetd, MySQL, PostgreSQL 8.3, ProFTPD, BIND

**Stage 3 complete (2026-12-03).**

## GitHub — own repo `vuln-scan-lab`
- **Pushed early (2026-12-30)** instead of after Stage 4 (portfolio urgency) — README states "Stage 4 in progress" honestly · then one push per stage / scan cycle
- Before push: no Greenbone admin password, no private keys, no real `~/.ssh/config` paths (private lab IPs are fine)
- [x] Local repo `~/GitHub/vuln-scan-lab` · `notes-private/` (gap notes) ignored via `.gitignore`
- [x] Debrief 01 reference to private notes removed (line 119)
- [x] Repo-local author: `Yohan Landji <260392332+cyberlandji@users.noreply.github.com>` (no `--global`; GitHub "Keep email private" + "Block pushes that expose my email" on) · both commits rewritten with `git rebase --root --exec "git commit --amend --reset-author --no-edit"`
- [x] Empty public repo (no README/.gitignore/license, SHA-1) · description + topics set · pushed: `a997aaf` Stages 0-3 · `7aa5118` Debrief 01 fix
- Push auth: fine-grained token, only `vuln-scan-lab`, **Contents: Read and write** (+ Metadata read-only), expiry 30–90 days → least privilege
- Structure:
```
vuln-scan-lab/
├── README.md
├── docs/ (install-checklist.md, debriefs/)
├── scans/
│   ├── greenbone/cycle01/ · cycle01b/ · cycle02/   ← triage, evidence and reports per cycle
│   └── nmap-nse/cycle02/        ← planned, same cycle names
└── comparison/                  ← Greenbone vs Nmap NSE, same target/state
```
- [x] Repo cleanup (2027-01-01): replace `scans/nessus/` with `scans/nmap-nse/` and remove any "Nessus later" mentions from the README
- Faster plan (2026-12-30): **A** feed update + Stage 4 short version + isolation tests · **B** baseline scan + triage top findings (CVSS + KEV + EPSS + exposure) · **C** fix 3–5 findings, rescan/verify, final README explaining every step

## Stage 4 — Firewall + isolation tests (must pass before first scan)

INPUT rule plan on vl-scanner01 (iptables, Docker-aware):
1. allow `lo`
2. allow ESTABLISHED + RELATED
3. allow TCP 22 on `ens32`, only from host `172.16.251.1`
4. drop INVALID
5. default policy: DROP
+ DOCKER-USER decision · persistence via own file + `iptables-restore --noflush` after `docker.service` · apply with `iptables-apply` · snapshot first

- [x] (2026-12-30) `/usr/local/sbin/vl-firewall.sh` + `vl-firewall-off.sh` + `vl-firewall.service` (before `network-pre.target`) · IPv6 mirror added (link-local path) · reboot test ✔
- [x] All isolation tests passed: scanner→target ping + nmap ✔ · target→scanner ping/nc dropped ✔ · target→internet unreachable ✔ · target via scanner as gateway dropped ✔ (DOCKER-USER decision: Docker's FORWARD DROP accepted, tested) · host→target fails ✔
- [x] Snapshot **`03-firewall`** (scanner) · `02-baseline-greenbone` deleted to save disk · target keeps `pristine`
- [x] Pushed: README (Stage 4), `docs/debriefs/02-firewall-isolation.md`, `configs/`

**Stage 4 complete (2026-12-30).** Debrief: [`debriefs/02-firewall-isolation.md`](debriefs/02-firewall-isolation.md)

---

## Cycle 01 — baseline, remediation, verification (2026-12-30/31)
- [x] Baseline scan `01-baseline-msf2` (Full and fast, unauth): 65 findings (13 C / 7 H / 39 M / 6 L) · triage with CVSS + KEV + EPSS + exposure
- [x] Fixes: vsftpd · DistCC (sabotaged init script bypassed) · ingreslock · Tomcat default accounts removed · PHP-CGI mitigated (mod_rewrite, php-cgi is the `.php` handler)
- [x] Post-reboot verification ✔ (`06-post-reboot-verification.txt`)
- [x] Rescan `02-verify-msf2`: 65 → 53 findings, 12 gone, 0 new · Tomcat crashed mid-scan (61 plugin timeouts) → 8180 results invalid, documented in triage 5.2
- [x] Tomcat retest: clean restart + 50-request load test passed (empty realm alone is not the trigger)
- [x] Cycle 01 debrief ([`debriefs/03-cycle01-remediation.md`](debriefs/03-cycle01-remediation.md)) · README · evidence 00–08 · **pushed 2026-12-31**
- [x] Targeted rescan `03-verify-tomcat` (T:8180, 18:52–18:59): 0 C / 0 H / 2 M / 2 L · Tomcat stable · all three default-credential findings absent → **Fix 4 verified by scanner** · unfixed cal2.jsp XSS back, as expected · pushed `038dcf6`
- [x] Evidence index, exact remediation changes (`configs/msf2-remediation.md`) and README roadmap pushed (last commit `0c5976a`)

**Cycle 01 complete and pushed (2026-12-31).** Local follow-up:
- [x] Snapshots (2026-12-31, powered off): scanner **`04-cycle01`** (post-cycle-01 state; `03-firewall` deleted to save disk) · msf2 **`pristine`** + **`cycle01`** (fixed state) both kept

## Roadmap (decided 2026-12-31)
- **Order (decided 2027-01-01): Cycle 01b / A1 first** (existing VMs, no build) → cycle 02 (new target, more preparation) → phase 2.
- **Cycle 02 — real patching:** new target `vl-target-ubu01` (old Ubuntu ISO, no updates at install → real pending CVEs), host-only + NAT only during patch window. Job-style cycle: asset context → SLA policy (e.g. KEV 7d / Critical 14d / High 30d) → **A2: authenticated vs unauthenticated** baseline → triage → change ticket + snapshot rollback → staged patching (reboot-required, kernel) → rescan → exceptions with review date → report (SLA compliance).
  - **Target (decided 2026-12-31):** `vl-target-ubu01` = internal document portal, Ubuntu Server 22.04 · **Apache + PHP (`mod_php`) · MySQL (localhost only) · Samba** (+ SSH). MySQL on localhost: network scans should not see it, the authenticated scan should.
  - Before the build: `df -h ~` on the host · decide which apt suites are active at install vs at patch time (`jammy` / `jammy-updates` / `jammy-security`) · check installer updates and `unattended-upgrades`
  - Before scan 1: create the SSH scan account (rights still to decide: normal user vs sudo; optional extra sudo scan in round 1 only) · take the unpatched snapshot · sync the Greenbone feed, then freeze it until round 2 is done
  - Triage: group findings by package, analyse only the top 5–10 in depth (KEV, EPSS, exposure) · EPSS changes daily and KEV can change → record the lookup date for round 1 and round 2 separately
  - PHP: 5 critical CVEs fixed upstream 2026-12-17 → check Ubuntu's fix status and whether each one is really exposed here (2 of them need `mod_php`)
  - **Extra test at the end: "patched ≠ secure".** After round 2: snapshot, add the unsafe WebDAV setting on purpose, repeat the harmless upload test, scan, fix, verify, roll back
  - Still open: asset context (owner, users, data, impact of downtime) → SLA deadlines
- **Later cycles (ideas):** Squid or BIND as additional services
- **Cycle 01b = A1 — on msf2 (own mini-cycle; naming confirmed 2027-01-01: cycles follow the target → 01b = msf2 follow-up, 02 = ubu01 incl. A2):** **unauthenticated vs authenticated (SSH) Greenbone scan only — no Nmap NSE** (msf2 too old / too many vulnerabilities for a meaningful NSE comparison; NSE runs in cycle 02). Package versions visible from inside, patches impossible (EOL) · close deferred quick wins (r-services, dRuby, PostgreSQL) · Greenbone override for the mitigated PHP version finding. Start from msf2 snapshot `cycle01`.
  - **Progress 2027-01-01** · feeds frozen for the cycle: NVT 20270101T0548 · SCAP 20261231T0215 · CERT 20261231T0422 · GVMD_DATA 20270101T0502
    - [x] Scan account `gvmscan` (normal user, no sudo)
    - [x] `04-unauth-msf2`: 55 findings
    - [x] First run of `05-auth-msf2` stopped: no SSH login (old algorithms refused by libssh) and Tomcat hung (`OutOfMemoryError`)
    - [x] SSH exception in the scanner container, for msf2 only (`configs/ospd-openvas-ssh_config`)
    - [x] `05-auth-msf2`: 230 findings · `06-unauth-ssh`: `user:user` also found without a credential
    - [x] Fixes: WebDAV, AJP 8009, accounts `user`/`service`, dRuby, r-services, Telnet, TFTP, PostgreSQL, SSH `AllowUsers` · reboot test passed
    - [x] `07-verify-msf2-auth`: 213 findings, 16 fixed, 0 new, 1 not tested (Tomcat hung)
    - [ ] Decisions: Shellshock, VNC, TWiki, UnrealIRCd, EasyPHP/phpinfo, Pidgin, package advisories
    - [ ] Override for USN-1437-1 · triage 01b · debrief 04
- **Comparison: Greenbone vs Nmap NSE** (replaces the dropped Nessus comparison — no extra disk). **Decided 2026-12-31: runs inside cycle 02 on `vl-target-ubu01`** (msf2 too old, too many vulnerabilities). Core of cycle 02 together with A2: **3 scans per round, 6 reports in total**, one after the other, same order both rounds: (1) Nmap NSE → (2) Greenbone unauthenticated → (3) Greenbone authenticated. Round 1 before patching → compare → patch → round 2 → compare. Rules: `--script "vuln and not dos"`; `vulners` sends service versions to an external API → decide deliberately / document. Output → `comparison/`.
- **Last — Phase 2 (merges with SOC Labs):** authenticated scan of `pb-victim-win10` over WireGuard · Windows patching · "scan or attack?" from Elastic Defend.

---

## Hardening backlog
- [x] SSH key-only auth (2026-11-26): own drop-in `01-vuln-config-hard-2026.conf` in `/etc/ssh/sshd_config.d/` (sorted before `50-cloud-init.conf`) · password-only login → `Permission denied (publickey)` ✔
- Banner offers 26.04.1 LTS → **do not** `do-release-upgrade` (stay on 24.04, Greenbone-documented)
- [ ] Optional egress filtering (scanner → internet: 80/443, DNS, NTP — check TCP/UDP)

## DROPPED — Nessus Essentials
- 2026-12-03: parked, no Nessus on vl-scanner01 (disk too tight).
- 2026-12-31: **dropped entirely** — a standalone VM would need ~70–100 GB free on the host. Replaced by the Greenbone vs Nmap NSE comparison (see Roadmap).
