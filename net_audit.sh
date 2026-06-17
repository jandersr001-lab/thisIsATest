#!/bin/bash

# Network Connection & Security Audit Script
# Colors for cleaner output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}====================================================${NC}"
echo -e "${YELLOW}       LINUX NETWORK SECURITY & STABILITY AUDIT     ${NC}"
echo -e "${YELLOW}====================================================${NC}"

# Check for root privileges (required for accurate process/port mapping)
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}[!] Please run as root (sudo) to see all process names and ports.${NC}\n"
fi

# 1. NETWORK STABILITY & INTERNET CHECK
echo -e "\n${GREEN}[+] Checking Network Stability & External Connectivity...${NC}"
echo "----------------------------------------------------"

# Ping a reliable public DNS (Cloudflare) to test latency
TARGET_IP="1.1.1.1"
echo -n "Pinging $TARGET_IP to test packet loss and latency... "

PING_RESULT=$(ping -c 4 $TARGET_IP 2>&1)

if [ $? -eq 0 ]; then
    PACKET_LOSS=$(echo "$PING_RESULT" | grep -oP '\d+(?=% packet loss)')
    AVG_LATENCY=$(echo "$PING_RESULT" | tail -1 | awk -F '/' '{print $5}')
    echo -e "${GREEN}SUCCESS${NC}"
    echo -e "  - Packet Loss: ${YELLOW}$PACKET_LOSS%${NC}"
    echo -e "  - Avg Latency: ${YELLOW}$AVG_LATENCY ms${NC}"
    
    if [ "$PACKET_LOSS" -gt 0 ]; then
        echo -e "${RED}  [WARNING] High packet loss detected. Connection might be unstable.${NC}"
    fi
else
    echo -e "${RED}FAILED. Internal network or internet access is down.${NC}"
fi

# 2. LISTENING PORTS (Potential Security Risks)
echo -e "\n${GREEN}[+] Scanning for Open/Listening Ports...${NC}"
echo "----------------------------------------------------"
echo -e "Proto\tPort\tAddress\t\tProcess Name (PID)"

# Prefers 'ss' as netstat is deprecated, but falls back if needed
if command -v ss &> /dev/null; then
    ss -tulnp | awk 'NR>1 {print $1 "\t" $4 "\t" $7}' | sed 's/users:(("//g' | sed 's/"))//g' | sed 's/",pid=/, PID:/g'
elif command -v netstat &> /dev/null; then
    netstat -tulnp | awk 'NR>2 {print $1 "\t" $4 "\t" $7}'
else
    echo -e "${RED}[!] Neither 'ss' nor 'netstat' found. Cannot list open ports.${NC}"
fi

# 3. ESTABLISHED CONNECTIONS (Active Outbound/Inbound Traffic)
echo -e "\n${GREEN}[+] Active Established Connections...${NC}"
echo "----------------------------------------------------"
if command -v ss &> /dev/null; then
    EST_CONN=$(ss -tunp state established)
    if [ $(echo "$EST_CONN" | wc -l) -le 1 ]; then
        echo "No active established connections found."
    else
        echo "$EST_CONN" | awk 'NR>1 {print "Local: " $4 "  -->  Remote: " $5 "  [" $6 "]"}'
    fi
else
    echo "Skipping active connections ('ss' tool missing)."
fi

# 4. DNS RESOLUTION CHECK
echo -e "\n${GREEN}[+] Checking DNS Resolution...${NC}"
echo "----------------------------------------------------"
if command -v host &> /dev/null; then
    if host google.com &> /dev/null; then
        echo -e "DNS Resolution: ${GREEN}WORKING${NC}"
    else
        echo -e "DNS Resolution: ${RED}FAILED${NC} (Check your /etc/resolv.conf)"
    fi
else
    # Fallback to pinging a domain name
    if ping -c 1 google.com &> /dev/null; then
        echo -e "DNS Resolution: ${GREEN}WORKING${NC}"
    else
        echo -e "DNS Resolution: ${RED}FAILED${NC}"
    fi
fi

# 5. UNCOMMON/SUSPICIOUS LISTENING PORTS TIP
echo -e "\n${YELLOW}====================================================${NC}"
echo -e "${YELLOW}Quick Security Tip:${NC}"
echo "Check the 'Open/Listening Ports' section above. If you see "
echo "0.0.0.0:* or [::]:* attached to services you don't recognize "
echo "(like random web servers or database ports exposed publicly),"
echo "ensure your UFW/iptables firewall is configured to block them."
echo -e "${YELLOW}====================================================${NC}"
