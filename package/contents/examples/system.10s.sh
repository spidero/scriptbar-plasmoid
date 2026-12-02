#!/usr/bin/env bash
# Script Bar / xbar example: load, memory and disk usage. Refreshes every 10 s (".10s." in the file name).
# Lines before "---" go to the panel, the rest is the dropdown. Docs: https://github.com/spidero/scriptbar-plasmoid

read -r load1 load5 load15 _ < /proc/loadavg
cpus=$(nproc)
mem_total=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
mem_avail=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
mem_pct=$(( (mem_total - mem_avail) * 100 / mem_total ))
disk_pct=$(df --output=pcent / | tail -1 | tr -dc '0-9')

color() { # percent -> color
    if [ "$1" -ge 90 ]; then echo "#da4453"; elif [ "$1" -ge 75 ]; then echo "#f67400"; else echo ""; fi
}
load_pct=$(awk -v l="$load1" -v c="$cpus" 'BEGIN { printf "%d", l * 100 / c }')

# Panel
c=$(color "$mem_pct"); echo "RAM ${mem_pct}% | iconName=memory${c:+ color=$c}"
echo "---"
# Dropdown
echo "Load: $load1 $load5 $load15 ($cpus CPUs) | iconName=cpu$( [ -n "$(color "$load_pct")" ] && echo " color=$(color "$load_pct")")"
echo "Memory: ${mem_pct}% used of $(( mem_total / 1024 / 1024 )) GiB | iconName=memory"
c=$(color "$disk_pct"); echo "Disk /: ${disk_pct}% used | iconName=drive-harddisk${c:+ color=$c}"
echo "--$(df -h --output=used,size / | tail -1 | awk '{print $1 " of " $2}') | disabled=true"
echo "--Open in Dolphin | bash=dolphin param1=/ terminal=false iconName=system-file-manager"
echo "---"
echo "Top processes by CPU"
ps -eo pcpu,comm --sort=-pcpu --no-headers | awk '$2 != "ps"' | head -5 | while read -r pcpu comm; do
    echo "--${comm} (${pcpu}%) | font=monospace"
done
echo "Open htop | bash=htop terminal=true iconName=utilities-system-monitor"
echo "Refresh | refresh=true iconName=view-refresh"
