#!/bin/bash

# --- AssistX Node Installer (Fixed & Robust) ---
# Auto-setup telemetry exporter for PC Client

set -e

echo "------------------------------------------------"
echo "   ASSISTX MONITORING - NODE INSTALLER"
echo "------------------------------------------------"

# 1. Check Root
if [ "$EUID" -ne 0 ]; then 
  echo "Please run as root (use sudo bash client/install_node.sh)"
  exit 1
fi

# 2. Install System Dependencies
echo "[1/4] Installing system dependencies..."
apt-get update -qq
apt-get install -y python3 python3-pip python3-venv curl -qq

# 3. Setup Workspace
INSTALL_DIR="/opt/assistx-monitor"
mkdir -p $INSTALL_DIR
echo "[2/4] Workspace created at $INSTALL_DIR"

# 4. Create Exporter Script
cat << 'EOF' > $INSTALL_DIR/anydesk_exporter.py
from flask import Flask, Response
import psutil
import threading
import time
import os

app = Flask(__name__)
def get_serial_number():
    try:
        if os.name == 'posix':
            for path in ['/sys/class/dmi/id/product_serial', '/sys/class/dmi/id/board_serial', '/sys/firmware/devicetree/base/serial-number']:
                if os.path.exists(path):
                    try:
                        with open(path, 'r') as f:
                            sn = f.read().strip('\x00\n\r ')
                            if sn and sn.lower() not in ['none', 'default string', '0000000000000000']: 
                                return sn
                    except:
                        pass
            if os.path.exists('/proc/cpuinfo'):
                try:
                    with open('/proc/cpuinfo', 'r') as f:
                        for line in f:
                            if line.lower().startswith('serial'):
                                parts = line.split(':')
                                if len(parts) > 1:
                                    sn = parts[1].strip()
                                    if sn and sn.lower() not in ['none', '0000000000000000']:
                                        return sn
                except:
                    pass
        return "N/A"
    except: return "N/A"

metrics_cache = {"anydesk_status": 0, "cpu_usage": 0.0, "memory_usage": 0.0, "storage_usage": 0.0, "pc_serial": get_serial_number()}

def check_anydesk_status():
    try:
        for proc in psutil.process_iter(['name', 'status']):
            if proc.info.get('name') and proc.info.get('name').lower() in ['anydesk', 'anydesk.exe']:
                if proc.info.get('status') in [psutil.STATUS_RUNNING, psutil.STATUS_SLEEPING]:
                    return 1
    except: pass
    return 0

def update_metrics_loop():
    while True:
        try:
            metrics_cache["anydesk_status"] = check_anydesk_status()
            metrics_cache["cpu_usage"] = psutil.cpu_percent(interval=1)
            metrics_cache["memory_usage"] = psutil.virtual_memory().percent
            path = '/' if os.name == 'posix' else 'C:\\'
            metrics_cache["storage_usage"] = psutil.disk_usage(path).percent
        except: pass
        time.sleep(4)

@app.route('/metrics')
def metrics():
    data = f"anydesk_status {metrics_cache['anydesk_status']}\ncpu_usage {metrics_cache['cpu_usage']}\nmemory_usage {metrics_cache['memory_usage']}\nstorage_usage {metrics_cache['storage_usage']}\npc_info{{serial=\"{metrics_cache['pc_serial']}\"}} 1\n"
    return Response(data, mimetype='text/plain')

if __name__ == '__main__':
    threading.Thread(target=update_metrics_loop, daemon=True).start()
    app.run(host='0.0.0.0', port=9800)
EOF

# 5. Build Virtual Environment
echo "[3/4] Setting up virtual environment..."
python3 -m venv $INSTALL_DIR/venv
$INSTALL_DIR/venv/bin/pip install flask psutil --quiet

# 6. Setup Firewall & Service
echo "[4/4] Configuring firewall and background service..."
ufw allow 9800/tcp || iptables -A INPUT -p tcp --dport 9800 -j ACCEPT || true

cat <<EOF > /etc/systemd/system/assistx-node.service
[Unit]
Description=AssistX Monitoring Node
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=$INSTALL_DIR
ExecStart=$INSTALL_DIR/venv/bin/python $INSTALL_DIR/anydesk_exporter.py
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# 7. Start
systemctl daemon-reload
systemctl enable assistx-node --quiet
systemctl restart assistx-node

# 8. Success Message
IP_ADDR=$(hostname -I | awk '{print $1}')
echo "------------------------------------------------"
echo "INSTALLATION SUCCESSFUL!"
echo "Node IP: $IP_ADDR"
echo "Port: 9800"
echo "------------------------------------------------"
echo "Test manually with: curl http://localhost:9800/metrics"
echo "------------------------------------------------"
