from flask import Flask, Response
import psutil
import threading
import time
import os
import re

app = Flask(__name__)

# Cache metrics global for performance
metrics_cache = {
    "anydesk_status": 0,
    "cpu_usage": 0.0,
    "memory_usage": 0.0,
    "storage_usage": 0.0,
    "pc_serial": "N/A"
}

def get_serial_number():
    """Gets the hardware serial number (Linux/Windows)."""
    try:
        if os.name == 'posix':
            # Linux: try common paths
            for path in ['/sys/class/dmi/id/product_serial', '/sys/class/dmi/id/board_serial']:
                if os.path.exists(path):
                    with open(path, 'r') as f:
                        sn = f.read().strip()
                        if sn and sn.lower() not in ['none', 'default string', '00000000']:
                            return sn
        else:
            # Windows: wmic command
            import subprocess
            output = subprocess.check_output('wmic bios get serialnumber', shell=True).decode()
            return output.split('\n')[1].strip()
    except:
        pass
    return "N/A"

# Set SN once at startup
metrics_cache["pc_serial"] = get_serial_number()

def check_anydesk_status():
    """
    Optimized AnyDesk status check.
    Supports Linux and Windows.
    """
    try:
        for proc in psutil.process_iter(['name', 'status']):
            try:
                name = proc.info.get('name')
                status = proc.info.get('status')
                if name and name.lower() in ['anydesk', 'anydesk.exe']:
                    if status in [psutil.STATUS_RUNNING, psutil.STATUS_SLEEPING, psutil.STATUS_DISK_SLEEP]:
                        return 1
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                continue
    except Exception:
        pass
    return 0

def update_metrics_loop():
    """
    Background thread to refresh metrics every 5 seconds.
    """
    while True:
        try:
            # 1. AnyDesk Status
            metrics_cache["anydesk_status"] = check_anydesk_status()
            
            # 2. CPU Usage (Interval 1s for accuracy)
            metrics_cache["cpu_usage"] = psutil.cpu_percent(interval=1)
            
            # 3. RAM Usage
            metrics_cache["memory_usage"] = psutil.virtual_memory().percent
            
            # 4. Storage Usage (Root Partition)
            try:
                # Get usage of the main partition (usually / on Linux, C:\ on Windows)
                path = '/' if os.name == 'posix' else 'C:\\'
                metrics_cache["storage_usage"] = psutil.disk_usage(path).percent
            except Exception:
                metrics_cache["storage_usage"] = 0.0
                
        except Exception as e:
            print(f"Metrics Update Error: {e}")
        
        time.sleep(4) # Total cycle ~5s

@app.route('/metrics')
def metrics():
    """Expose metrics in Prometheus format."""
    data = f"""# HELP anydesk_status Status AnyDesk (1=running, 0=stopped)
# TYPE anydesk_status gauge
anydesk_status {metrics_cache['anydesk_status']}

# HELP cpu_usage CPU Usage %
# TYPE cpu_usage gauge
cpu_usage {metrics_cache['cpu_usage']}

# HELP memory_usage Memory Usage %
# TYPE memory_usage gauge
memory_usage {metrics_cache['memory_usage']}

# HELP storage_usage Storage Usage %
# TYPE storage_usage gauge
storage_usage {metrics_cache['storage_usage']}

# HELP pc_info Information about the PC
# TYPE pc_info gauge
pc_info{{serial="{metrics_cache['pc_serial']}"}} 1
"""
    return Response(data, mimetype='text/plain')

if __name__ == '__main__':
    # Start background thread
    threading.Thread(target=update_metrics_loop, daemon=True).start()
    
    # Run server on port 9800
    print("AssistX Node Exporter running on port 9800...")
    app.run(host='0.0.0.0', port=9800)
