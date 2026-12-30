# VL Debrief 01 — Scanner Setup (Stage 0–2)

Vulnerability Scan & Patch Lab · Phase 1
Sessions: 2026-11-20 · 2026-11-25 · 2026-11-26 · 2026-12-03
Result: `vl-scanner01` running Greenbone Community Edition, feeds current, UI reachable only through an SSH tunnel.
Restore point: snapshot **`02-baseline-greenbone`** (2026-12-03 03:31)

---

## 1. What was built

| Component | State |
|---|---|
| Host | Ubuntu (gaming laptop, 16 GB RAM, 12 threads), VMware Workstation 25.0.0 |
| Scan network | **vmnet4**, host-only, 192.168.77.0/24, DHCP on, **no host adapter** |
| VM | `vl-scanner01` — Ubuntu Server 24.04.5 LTS · 4 vCPU · 6 GB RAM · **120 GB** disk (no LVM) |
| NIC1 `ens32` | vmnet8 NAT · DHCP 172.16.251.141 · **only default route** · management + feeds |
| NIC2 `ens33` | vmnet4 · **static 192.168.77.10/24, no gateway** · scan plane |
| Access | user `cyberlandji` · SSH **key-only** (`~/.ssh/vl-scanner01`, ed25519) · alias `vl-scanner-01` |
| Time | Europe/Berlin · NTP synced · RTC on UTC |
| Docker | Docker CE (official apt repo, deb822 `docker.sources`) · used with `sudo` |
| Greenbone | Community Containers · gvmd 26.43.0 · GSA 28.7.0 · nginx (TLS) in front · autostart on boot |
| Feeds | all **Current** — NVT 20261202T1345 · SCAP 20261202T0224 · CERT 20261202T0742 · GVMD_DATA 20261202T0503 · **196,161 NVTs** |
| Web UI | `https://127.0.0.1:4000` on the host, via `LocalForward 4000 127.0.0.1:443` |

**Session routine:** start VM → `ssh vl-scanner-01` (tunnel opens) → `https://127.0.0.1:4000`

---

## 2. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | Greenbone/OpenVAS, not Nessus | Open source, no IP cap, no activation; the multi-container setup shows how a scanner is built. Greenbone **is** OpenVAS (engine + manager + UI + feeds). |
| D2 | Nessus **parked** | Disk too tight on one VM. Possible later as a standalone VM, never running in parallel → comparison exercise still possible. |
| D3 | Dedicated vmnet4 without host adapter | Daily PC never touches the vulnerable segment; the only way in is through the scanner. |
| D4 | Ubuntu 24.04, not 22.04 / 26.04 | 24.04 is the version Greenbone's container docs target; 22.04 EOL 2027; 26.04 not yet documented. Do **not** `do-release-upgrade`. |
| D5 | Naming: `vl-` prefix | `vm-` would collide with "virtual machine". Hostname = VM name → matches `host.name` in Elastic (phase 2). |
| D6 | Static IP on scan NIC | Stable scan source IP → recognisable in Elastic during phase 2 triage. |
| D7 | No gateway on `ens33` | One default route only (via NAT). vmnet4 DHCP gave no default route — kept it that way. |
| D8 | Own config files instead of editing cloud-init's | `01-vuln-config-hard-2026.conf` (sshd), `80-own-netplan-ens33-static.yaml` (netplan), `99-disable-network-config.cfg` (cloud-init) — survive cloud-init, clearly named. |
| D9 | No `docker` group, use `sudo` | Security implication of the group still to research (see open items). |
| D10 | UI via SSH tunnel, not an exposed port | UI bound to 127.0.0.1 on scanner **and** host → never reachable on any network; exists only while the SSH session is open. |
| D11 | Disk 60 → 80 → **120 GB** | Measured, not estimated: images 12.8 GB + **volumes 42.5 GB** (feeds + DB) → 79 % full at 80 GB. |
| D12 | Time zone Europe/Berlin (scanner + GSA user) | Readability; correctness comes from NTP sync. |

---

## 3. Findings

**F1 — Docker turns the scanner into a router.**

| | Before Docker | After Docker |
|---|---|---|
| `net.ipv4.ip_forward` | 0 | **1** |
| `FORWARD` policy | ACCEPT | **DROP** |
| Chains | — | `DOCKER-USER`, `DOCKER-FORWARD` |

Before: the FORWARD policy allowed everything, but the kernel didn't route → `ip_forward=0` was the protection.
After: Docker enabled routing for containers and compensated with a DROP policy. Protection moved from the kernel switch to the firewall policy. If that policy ever returns to ACCEPT, the dual-homed scanner could forward between vmnet8 and vmnet4.

**F2 — No EPSS data in Greenbone.** Log: `update_epss_scores: EPSS scores file ... not found`. The NVT list has EPSS Score/Percentile columns, all **N/A**. Prioritisation must therefore look up EPSS (FIRST) and KEV (CISA) manually during triage.

**F3 — Greenbone needs far more disk than expected.** ~59 GB used after the first full feed import; volumes are the bulk, nothing reclaimable.

**F4 — UI only on localhost by design.** Since 23.11, the container setup binds gsad to 127.0.0.1; the current compose file adds nginx (TLS) publishing 443 + 9392 on 127.0.0.1 only.

**F5 — Harmless first-start noise.** `No SCAP/CERT database found`, GPG key generation, `gpg-data` container `Exited` (one-shot), one `Failed to create user: Invalid characters in user name` right after `User created.` → `gvmd --get-users` lists only `admin`.

---

## 4. Accepted risks / open security decisions

| Risk | Status |
|---|---|
| Scanner is dual-homed and routes (`ip_forward=1`), protected only by Docker's FORWARD DROP policy | **Open** — accept, or add explicit rule in `DOCKER-USER`? Stage 4 isolation test will show behaviour |
| No host firewall rules yet (inbound vmnet4 / host-only management / outbound egress) | **Open** — design done (see checklist), rules to be written |
| Self-signed TLS certificate on the UI | Accepted (lab, localhost only) |
| Default username `admin` in Greenbone | Accepted (password changed; UI not network-reachable) |
| SSH username = public handle `cyberlandji` | Accepted — key-only auth makes the username irrelevant |
| Only one restore point (`02-baseline-greenbone`) | Accepted — `01-base-os` had to be deleted to expand the disk |
| No EPSS in tool | Accepted — manual FIRST/CISA lookup |

---

## 5. Problems & fixes

| Problem | Cause | Fix / lesson |
|---|---|---|
| Whole laptop froze during Ubuntu install (soft lockup `CPU#2 stuck for 26s`); also happened before with np-* installs | Not RAM (12 GB available, no OOM in logs). Suspected VMware kernel modules / host state after 8 days uptime | Rebuilt modules (`vmware-modconfig --console --install-all`), libaio symlink, fresh reboot, `kernel.sysrq=1` for REISUB → no recurrence |
| `ssh-copy-id`: "Too many authentication failures" | Agent offered every key; each counts against `MaxAuthTries` (6) | `-o PubkeyAuthentication=no` for the copy; `IdentitiesOnly yes` in config |
| Saw `Accepted password` after key setup | That line was the `ssh-copy-id` step itself | `ssh -v` → `Authenticated using "publickey"` |
| Password auth still on after editing | cloud-init's `50-cloud-init.conf` sets `yes` | Own `01-…conf` with `PasswordAuthentication no` — **sshd: first value wins** |
| Couldn't save file in `/etc/ssh/sshd_config.d/` | Folder is `root`-writable only | `sudo` — by design: no user may change who can log in |
| Netplan YAML invalid | `staticipadress`, `-adresses` | Key is `addresses` (double d) as a YAML list; dash belongs to the value |
| Static IP not active after editing | `netplan generate` only validates | `netplan try` / `apply` activates — **netplan: later file wins** (opposite of sshd) |
| Browser at `127.0.0.1` refused | `127.0.0.1` on the host = the host | SSH local port forward |
| `sshd -T | grep "a|b"` returned nothing | Plain `grep` treats `|` literally | `grep -iE` |
| Disk at 79 % after feed import | Volumes 42.5 GB | Expanded to 120 GB: delete snapshot → Expand → `growpart /dev/sda 2` → `resize2fs` (online) |

---

## 6. Lessons learned

1. **Enforce controls where the attacker has no control.** The scanner protects itself; a rule on a compromised target protects nothing.
2. **Management plane ≠ scan plane.** UI and SSH on NAT/localhost, scanning on vmnet4 only.
3. **Stateful filtering** distinguishes new connections from replies (conntrack states) — that's how "deny inbound from target" doesn't break scanning.
4. **Config precedence differs per tool:** sshd = first value wins; netplan = last file wins. Always check the effective config (`sshd -T`, `ip a`/`ip route`).
5. **Validate ≠ apply** (`netplan generate` vs `try`; `sshd -t` vs restart).
6. **Measure before and after** a change (ip_forward baseline) — that's how F1 became visible.
7. **Capacity: measure, don't estimate.** 60 → 80 → 120 GB.
8. **VMware cannot expand a disk with snapshots** — plan disk size before building a snapshot chain.
9. **Record feed versions** with every scan report; findings depend on them.

---

## 7. Gaps found

Concepts I met for the first time — explained in detail in `vl-concepts-gaps.md`:

- **Stateful filtering / conntrack states** — NEW, ESTABLISHED, **RELATED**, INVALID. I reasoned my way to "block SYN, allow SYN-ACK" but didn't know the mechanism or that ICMP errors need RELATED.
- **UDP replies** — connectionless, but still tracked; closed ports answer with ICMP.
- **Docker's firewall side effects** — `ip_forward`, FORWARD DROP, `DOCKER-USER`, iptables-only.
- **Config precedence** — sshd first-wins vs netplan last-wins; cloud-init ownership.
- **Loopback & SSH port forwarding** — `127.0.0.1` = this machine.
- **VMware snapshots vs disk expansion.**

The gaps were knowledge, not reasoning: the right questions came up ("UDP is stateless — how do replies work?"), the vocabulary was missing.

---

## 8. Open items

- [x] CD/DVD: "Connected" + "Connect at power on" unticked — ISO path only remembered, drive kept for a possible rescue ISO
- [ ] Research: what does `docker` group membership mean security-wise?
- [ ] Decide `DOCKER-USER` rule vs accepting the DROP policy
- [ ] Write firewall rules (inbound vmnet4 stateful · management from host vmnet8 IP only · optional egress: 80/443, DNS, NTP — check TCP/UDP)
- [ ] Stage 3: Metasploitable 2 on vmnet4 (NIC set **before** first boot) → snapshot `pristine`
- [ ] Stage 4: isolation tests (target → internet fails · host → target fails · scanner → target works · re-check forwarding)

**Next session:** Stage 3 — Metasploitable.
