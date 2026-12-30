# VL Debrief 02 — Host Firewall & Isolation (Stage 4)

Vulnerability Scan & Patch Lab · Phase 1
Session: 2026-12-30
Result: `vl-scanner01` enforces a stateful, default-deny host firewall (IPv4 + IPv6) that survives reboots; all isolation tests passed.
Restore point: snapshot **`03-firewall`**

---

## 1. Goal

Before the first scan, prove three things:
1. The scanner can scan the target (replies come back).
2. The target can **never** start a connection to the scanner.
3. The target cannot use the dual-homed scanner as a router to reach anything else.

Design principles carried over from debrief 01: enforce on the machine the attacker doesn't control · management plane ≠ scan plane · default deny.

---

## 2. What was built

**Rules** (`configs/vl-firewall.sh`, own chains `VL-INPUT` / `VL-INPUT6`, jumped to from INPUT):

| # | Rule | Why |
|---|---|---|
| 1 | accept `lo` | the SSH tunnel's last leg (`sshd` → `127.0.0.1:443`) arrives on loopback |
| 2 | accept `ESTABLISHED,RELATED` | replies to scanner-started traffic — incl. ICMP "port unreachable" from UDP scans (RELATED) |
| 3 | drop `INVALID` | packets that belong to no sane connection |
| 4 | accept TCP 22 on `ens32` from `172.16.251.1` only | management from the host, nobody else on vmnet8 |
| 5 | drop everything else | default deny as last rule (if the chain is ever unhooked, nothing locks up) |

IPv6 mirror: lo · ESTABLISHED,RELATED · ICMPv6 (neighbour discovery) · drop.

**Persistence:** `vl-firewall.service` (oneshot) runs the script **before `network-pre.target`** → no unprotected window at boot. Docker never touches INPUT, so no ordering against Docker and no save-everything tool (`iptables-persistent`) that would collide with Docker's chains.

**Safety net:** `vl-firewall-off.sh` removes the jumps; the VMware console works regardless of the firewall.

---

## 3. Test results

| # | From → to | Test | Expected | Result |
|---|---|---|---|---|
| — | reboot | `systemctl status vl-firewall` + rule listing | rules loaded at boot | ✅ `active (exited)`, status 0, v4 + v6 chains present |
| — | host → scanner | new SSH session + UI via tunnel | works | ✅ |
| a | scanner → target | `ping -c3 192.168.77.129` | works | ✅ 3/3 |
| b | scanner → target | `nmap -sS -p 21,22,80` | ports open | ✅ 21, 22, 80 open |
| c | target → scanner | `ping -c3 192.168.77.10` | dropped | ✅ 100 % loss |
| d | target → scanner | `nc -v -w 3 192.168.77.10 22` | dropped | ✅ connection timed out |
| e | target → internet | `ping -c3 8.8.8.8` | no route | ✅ Network is unreachable |
| f | target → internet **via scanner** | `route add default gw 192.168.77.10` + ping | dropped | ✅ 100 % loss |
| g | host → target | `ping -c3 192.168.77.129` | no path | ✅ 100 % loss |

---

## 4. Decisions

| # | Decision | Why |
|---|---|---|
| D13 | iptables (not ufw / raw nftables) | Docker only supports iptables (nft or legacy backend); own chains keep my rules separate from Docker's |
| D14 | Final DROP rule instead of INPUT policy DROP | unhooking the chain fails open instead of locking out |
| D15 | Load before the network, not after Docker | INPUT is never touched by Docker → protect from the first packet |
| D16 | **Accept Docker's FORWARD DROP** as routing protection — no extra `DOCKER-USER` rule | **tested** in f: the target deliberately routing through the scanner gets nothing through |
| D17 | Push the repo before Stage 4 | portfolio urgency; README stated the status honestly |

---

## 5. Findings

- **F6 — IPv6 was an unguarded path.** Both scanner NICs and the target have link-local `fe80::` addresses and `sshd` listens on IPv6. An IPv4-only firewall would have left target → scanner open over IPv6. Fixed with the `VL-INPUT6` mirror. ICMPv6 counter showed traffic immediately (neighbour discovery) → that rule is necessary.
- **F7 — The attacker test matters most.** Tests c–e only show the target is cut off by default. Test f simulates what an attacker on the target would actually do (use the dual-homed scanner as gateway) and is what proves the forwarding risk from debrief 01 (F1) is closed.

---

## 6. Accepted risks

| Risk | Status |
|---|---|
| Scanner routes (`ip_forward=1`), protected by Docker's FORWARD DROP | **Accepted — tested (f)** |
| No egress filtering (scanner → internet) | Accepted at basics level — outbound only to feeds/updates |
| ICMPv6 accepted from any source | Accepted — needed for IPv6 neighbour discovery; no services exposed |

---

## 7. Lessons

1. The firewall rules came straight out of the concepts from session 1: conntrack states (ESTABLISHED/RELATED), loopback for the tunnel, management from one IP.
2. **Check every address family** — IPv6 link-local exists even when nobody configured IPv6.
3. **Test like an attacker**, not only like an admin: "can the target reach me?" is not enough; "can the target *use* me?" is the real question.
4. Make the default-deny fail **open** on unhook and keep an out-of-band path (console) — lockouts are the most common firewall mistake.

---

## 8. Next

Cycle 01: baseline scan of `vl-target-msf2` (`pristine`) → triage top findings with CVSS + CISA KEV + EPSS + exposure.
