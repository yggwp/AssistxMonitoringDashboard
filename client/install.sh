#!/bin/bash

# --- AssistX Node Installer (Full Auto) ---
# TARGET: Linux (Ubuntu/Debian)
# Master Server: 192.168.224.28

set -e

echo "------------------------------------------------"
echo "   ASSISTX MONITORING - NODE INSTALLER"
echo "------------------------------------------------"

# 1. Check Root
if [ "$EUID" -ne 0 ]; then 
  echo "Please run as root (use sudo)"
  exit 1
fi

# 2. Install Python Dependencies
echo "[1/4] Installing system dependencies..."
apt-get update -qq
apt-get install -y python3 python3-pip python3-venv curl -qq

# 3. Setup Directory
echo "[2/4] Setting up workspace..."
INSTALL_DIR="/opt/assistx-monitor"
mkdir -p $INSTALL_DIR

# 4. Create Requirements
cat <<EOF > $INSTALL_DIR/requirements.txt
flask
psutil
EOF

# 5. Create Venv and Install
echo "[3/4] Building virtual environment..."
python3 -m venv $INSTALL_DIR/venv
$INSTALL_DIR/venv/bin/pip install -r $INSTALL_DIR/requirements.txt --quiet

# 6. Copy Exporter Script (Assuming it exists in the current dir or we download it)
# Since we are creating this on the user's workspace, we will inject the code here too.
cat <<EOF > $INSTALL_DIR/anydesk_exporter.py
from flask import Flask, Response
import psutil
import threading
import time
import os

app = Flask(__name__)
metrics_cache = {"anydesk_status": 0, "cpu_usage": 0.0, "memory_usage": 0.0, "storage_usage": 0.0}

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
    data = f"anydesk_status {metrics_cache['anydesk_status']}\ncpu_usage {metrics_cache['cpu_usage']}\nmemory_usage {metrics_cache['memory_usage']}\nstorage_usage {metrics_cache['storage_usage']}\n"
    return Response(data, mimetype='text/plain')

if __name__ == '__main__':
    threading.Thread(target=update_metrics_loop, daemon=True).start()
    app.run(host='0.0.0.0', port=9800)
EOF

# 7. Configure Firewall
echo "[4/5] Opening firewall port 9800..."
if command -v ufw >/dev/null 2>&1; then
    ufw allow 9800/tcp || true
elif command -v iptables >/dev/null 2>&1; then
    iptables -A INPUT -p tcp --dport 9800 -j ACCEPT || true
fi

# 8. Create Systemd Service
echo "[5/5] Configuring background service..."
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

# 8. Start Service
systemctl daemon-reload
systemctl enable assistx-node --quiet
systemctl restart assistx-node

# 9. Final Check
IP_ADDR=$(hostname -I | awk '{print $1}')
echo "------------------------------------------------"
echo "INSTALLATION SUCCESSFUL!"
echo "Node IP: $IP_ADDR"
echo "Port: 9800"
echo "Master Dashboard: http://192.168.224.28:5060"
echo "------------------------------------------------"
echo "Please add this IP to your Android App settings."
echo "------------------------------------------------"
