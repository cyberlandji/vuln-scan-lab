#!/bin/sh
# vl-scanner01 host firewall — own chains only, Docker's chains untouched
# Installed at /usr/local/sbin/vl-firewall.sh (chmod 700), loaded at boot by vl-firewall.service
set -e
HOST_IP=172.16.251.1      # host's vmnet8 IP (only allowed SSH source)

# --- IPv4 ---
iptables -N VL-INPUT 2>/dev/null || iptables -F VL-INPUT
iptables -A VL-INPUT -i lo -j ACCEPT                                         # SSH tunnel exit + local services
iptables -A VL-INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT    # replies to scanner-started traffic (incl. ICMP errors)
iptables -A VL-INPUT -m conntrack --ctstate INVALID -j DROP
iptables -A VL-INPUT -i ens32 -s "$HOST_IP" -p tcp --dport 22 -j ACCEPT      # management: SSH from host only
iptables -A VL-INPUT -j DROP                                                 # default deny (last rule, not chain policy)
iptables -C INPUT -j VL-INPUT 2>/dev/null || iptables -I INPUT 1 -j VL-INPUT

# --- IPv6 (link-local exists on both NICs and on the target) ---
ip6tables -N VL-INPUT6 2>/dev/null || ip6tables -F VL-INPUT6
ip6tables -A VL-INPUT6 -i lo -j ACCEPT
ip6tables -A VL-INPUT6 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ip6tables -A VL-INPUT6 -p ipv6-icmp -j ACCEPT                                # neighbour discovery
ip6tables -A VL-INPUT6 -j DROP
ip6tables -C INPUT -j VL-INPUT6 2>/dev/null || ip6tables -I INPUT 1 -j VL-INPUT6
