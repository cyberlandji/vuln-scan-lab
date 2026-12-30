#!/bin/sh
# Emergency brake: remove the jumps into the VL chains (rules stay defined, just inactive)
iptables -D INPUT -j VL-INPUT 2>/dev/null
ip6tables -D INPUT -j VL-INPUT6 2>/dev/null
echo "VL firewall jumps removed"
