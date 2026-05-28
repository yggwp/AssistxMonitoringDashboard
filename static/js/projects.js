// Project Dashboard Logic

document.addEventListener('DOMContentLoaded', () => {
    fetchAndRenderProjects();
    setInterval(fetchAndRenderProjects, 5000); // Auto-refresh every 5 seconds
});

async function fetchAndRenderProjects() {
    try {
        const response = await fetch(`/api/clients?t=${Date.now()}`);
        if (!response.ok) throw new Error('Network response was not ok');
        const clients = await response.json();

        // Group clients by name
        const projectsMap = new Map();
        
        let totalOnlineNodes = 0;
        let totalOfflineNodes = 0;
        let totalSystemQuota = 0;

        clients.forEach(c => {
            const projectName = c.name || 'Unknown Project';
            if (!projectsMap.has(projectName)) {
                projectsMap.set(projectName, {
                    name: projectName,
                    nodes: [],
                    totalCpu: 0,
                    totalMem: 0,
                    onlineCount: 0,
                    offlineCount: 0,
                    totalQuotaGb: 0
                });
            }
            
            const p = projectsMap.get(projectName);
            p.nodes.push(c);
            
            const isOnline = c.status === 'online' && c.anydesk_status === 1;
            if (isOnline) {
                p.onlineCount++;
                totalOnlineNodes++;
            } else {
                p.offlineCount++;
                totalOfflineNodes++;
            }

            // Calculate metrics (only for online nodes or average out of total)
            if (c.status === 'online') {
                p.totalCpu += (parseFloat(c.cpu_usage) || 0);
                p.totalMem += (parseFloat(c.memory_usage) || 0);
            }

            // Calculate quota
            let quotaVal = 0;
            if (c.quota_text) {
                const match = c.quota_text.match(/([0-9.]+)\s*GB/i);
                if (match) {
                    quotaVal = parseFloat(match[1]);
                }
            } else if (c.quota_gb) {
                quotaVal = parseFloat(c.quota_gb);
            }
            p.totalQuotaGb += quotaVal;
            totalSystemQuota += quotaVal;
        });

        const projects = Array.from(projectsMap.values());
        
        // Update Summary Cards
        setText('stat-projects', projects.length);
        setText('stat-online-nodes', totalOnlineNodes);
        setText('stat-offline-nodes', totalOfflineNodes);
        setText('stat-total-quota', totalSystemQuota.toFixed(1));

        // Render Cards
        renderProjectCards(projects);
        
    } catch (error) {
        console.error("Failed to load projects data:", error);
        const grid = document.getElementById('projects-grid');
        if (grid && !grid.querySelector('.client-card')) {
            grid.innerHTML = `<div class="loading-state"><p style="color: var(--error-red);">Failed to load data. Retrying...</p></div>`;
        }
    }
}

function renderProjectCards(projects) {
    const grid = document.getElementById('projects-grid');
    const template = document.getElementById('project-card-template');
    
    if (!grid || !template) return;

    // Clear loading state if present
    if (grid.querySelector('.loading-state')) {
        grid.innerHTML = '';
    }

    // Keep track of rendered projects for smart DOM updates
    const existingCards = new Set(Array.from(grid.children).map(c => c.id));
    const currentProjects = new Set();

    projects.forEach(p => {
        const cardId = `project-card-${p.name.replace(/[^a-zA-Z0-9]/g, '-')}`;
        currentProjects.add(cardId);
        
        let card = document.getElementById(cardId);
        if (!card) {
            const clone = template.content.cloneNode(true);
            card = clone.querySelector('.client-card');
            card.id = cardId;
            grid.appendChild(clone);
            card = document.getElementById(cardId);
        }

        // Calculate averages
        const onlineDivisor = p.onlineCount > 0 ? p.onlineCount : 1;
        const avgCpu = p.totalCpu / onlineDivisor;
        const avgMem = p.totalMem / onlineDivisor;
        const totalNodes = p.nodes.length;
        const isCompletelyOffline = p.onlineCount === 0;

        // Update UI
        card.querySelector('.client-name').textContent = p.name;
        card.querySelector('.project-nodes-count').textContent = `${totalNodes} Nodes`;
        card.querySelector('.project-online-count').textContent = `${p.onlineCount} Online`;
        
        const quotaValElem = card.querySelector('.project-quota-value');
        quotaValElem.textContent = `${p.totalQuotaGb.toFixed(1)} GB`;
        
        quotaValElem.classList.remove('quota-critical', 'quota-warning', 'quota-healthy');
        if (p.totalQuotaGb > 0) {
            if (p.totalQuotaGb <= 1 * totalNodes) quotaValElem.classList.add('quota-critical');
            else if (p.totalQuotaGb < 5 * totalNodes) quotaValElem.classList.add('quota-warning');
            else quotaValElem.classList.add('quota-healthy');
        }

        const statusBadge = card.querySelector('.status-badge');
        const metricsCont = card.querySelector('.metrics-container');
        
        if (isCompletelyOffline) {
            statusBadge.className = 'status-badge status-offline';
            statusBadge.querySelector('.text').textContent = 'Offline';
            metricsCont.style.display = 'none';
        } else {
            if (p.offlineCount > 0) {
                statusBadge.className = 'status-badge status-warning';
                statusBadge.querySelector('.text').textContent = 'Partial Online';
            } else {
                statusBadge.className = 'status-badge status-online';
                statusBadge.querySelector('.text').textContent = 'All Online';
            }
            metricsCont.style.display = 'flex';
            
            updateProgressBar(card.querySelector('.cpu-fill'), card.querySelector('.cpu-text'), avgCpu, 'cpu');
            updateProgressBar(card.querySelector('.mem-fill'), card.querySelector('.mem-text'), avgMem, 'ram');
        }

        // Render individual PC quota usage list
        const pcListElem = card.querySelector('.pc-quota-list');
        if (pcListElem) {
            pcListElem.innerHTML = p.nodes.map(node => {
                const isOnline = node.status === 'online';
                const statusDot = isOnline ? '🟢' : '🔴';
                const quotaDisplay = node.quota_text || '0.0 GB';
                const quotaLinkSpan = node.quota_link 
                    ? `<span style="color: #10b981; cursor: pointer; text-decoration: underline;" onclick="window.open('${node.quota_link}', '_blank')">${quotaDisplay}</span>`
                    : `<span>${quotaDisplay}</span>`;
                return `<li style="display: flex; justify-content: space-between; font-size: 13px; color: var(--text-primary); padding: 2px 0;">
                    <span style="color: var(--text-secondary); display: flex; align-items: center; gap: 6px;">
                        <span>${statusDot}</span>
                        <span>${node.location || 'Unknown Location'}</span>
                    </span>
                    <strong style="font-family: monospace;">${quotaLinkSpan}</strong>
                </li>`;
            }).join('');
        }
    });

    // Remove old cards
    existingCards.forEach(id => {
        if (!currentProjects.has(id)) {
            const el = document.getElementById(id);
            if (el) el.remove();
        }
    });
}

function updateProgressBar(fillElem, textElem, value, type) {
    if (!fillElem || !textElem) return;
    
    let val = parseFloat(value) || 0;
    if (val < 0) val = 0;
    if (val > 100) val = 100;
    
    textElem.textContent = val.toFixed(1) + '%';
    fillElem.style.width = val + '%';
    
    fillElem.classList.remove('low', 'medium', 'high', 'critical');
    textElem.classList.remove('value-normal', 'value-critical');
    
    let criticalThreshold = 95;
    if (type === 'cpu') criticalThreshold = 97;
    else if (type === 'ram') criticalThreshold = 98;
    else if (type === 'disk' || type === 'storage') criticalThreshold = 97;

    if (val < 50) {
        fillElem.classList.add('low');
        textElem.classList.add('value-normal');
    } else if (val < 80) {
        fillElem.classList.add('medium');
        textElem.classList.add('value-normal');
    } else if (val < criticalThreshold) {
        fillElem.classList.add('high');
        textElem.classList.add('value-normal'); // Changed to normal since it hasn't reached critical yet
    } else {
        fillElem.classList.add('critical');
        textElem.classList.add('value-critical');
    }
}

function setText(id, value) {
    const el = document.getElementById(id);
    if (el) el.textContent = value;
}
