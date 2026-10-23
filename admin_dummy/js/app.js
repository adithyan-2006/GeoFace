// ============================================================
// GeoFace Admin Panel — Application Logic
// ============================================================

let todayChart = null;
let failureChart = null;
let trendChart = null;
let teachersChart = null;
let rateGaugeChart = null;



/**
 * Initialize the admin app.
 * Checks for a stored token; shows login modal if not found.
 */
function initApp(page, onReady) {
  const isIndex = window.location.pathname.endsWith('index.html') ||
                  window.location.pathname.endsWith('/admin/') ||
                  window.location.pathname === '/admin';

  if (!getToken()) {
    if (isIndex) {
      showLoginModal();
    } else {
      window.location.href = 'index.html';
    }
    return;
  }

  hideLoginModal();

  if (page === 'dashboard') {
    loadDashboard();
  }

  if (typeof onReady === 'function') {
    onReady();
  }

  updateGlobalAlertBadge();

  // Populate navbar profile from sessionStorage cache immediately
  const adminStr = sessionStorage.getItem('geoface_admin_data');
  if (adminStr) {
    try {
      const adminData = JSON.parse(adminStr);
      updateNavbarProfileUI(adminData);
    } catch (e) { console.error('Error parsing admin data', e); }
  }

  // Asynchronously sync fresh admin data from backend /admin/me
  syncAdminData();

  // Initialize click-based profile dropdown
  initProfileDropdown();
}

function updateNavbarProfileUI(adminData) {
  const nameEl = document.getElementById('nav-profile-name');
  const roleEl = document.getElementById('nav-profile-role');
  const picEl = document.getElementById('nav-profile-pic');
  const manageAdminsEl = document.getElementById('nav-manage-admins');
  const manageAdminsDiv = document.getElementById('nav-manage-admins-divider');
  
  if (nameEl) nameEl.textContent = adminData.name;
  if (roleEl) roleEl.textContent = adminData.is_head_admin ? 'Head Admin' : 'Administrator';
  if (picEl) {
    if (adminData.profile_pic) {
      picEl.src = adminData.profile_pic.startsWith('data:') ? adminData.profile_pic : 'data:image/jpeg;base64,' + adminData.profile_pic;
    } else {
      picEl.src = 'images/default-avatar.svg';
    }
  }
  
  if (manageAdminsEl && manageAdminsDiv) {
    if (adminData.is_head_admin) {
      manageAdminsEl.style.display = 'flex';
      manageAdminsDiv.style.display = 'block';
    } else {
      manageAdminsEl.style.display = 'none';
      manageAdminsDiv.style.display = 'none';
    }
  }
}

async function syncAdminData() {
  try {
    const freshData = await api('/admin/me');
    if (freshData && freshData.id) {
      sessionStorage.setItem('geoface_admin_data', JSON.stringify(freshData));
      updateNavbarProfileUI(freshData);
    }
  } catch (e) {
    console.error('Failed to sync admin data from backend', e);
  }
}

function initProfileDropdown() {
  const profileContainer = document.querySelector('.nav-profile');
  if (!profileContainer) return;

  if (profileContainer.dataset.dropdownInitialized) return;
  profileContainer.dataset.dropdownInitialized = "true";

  profileContainer.addEventListener('click', (e) => {
    e.stopPropagation();
    profileContainer.classList.toggle('open');
  });

  // Close when clicking anywhere else
  document.addEventListener('click', (e) => {
    if (!profileContainer.contains(e.target)) {
      profileContainer.classList.remove('open');
    }
  });
}

async function updateGlobalAlertBadge() {
  try {
    const [alertsData, leavesData] = await Promise.all([
      api('/admin/alerts'),
      api('/admin/leaves?status=pending')
    ]);

    const securityCount = (alertsData && alertsData.alerts) ? alertsData.alerts.length : 0;
    
    let emergencyCount = 0;
    let normalCount = 0;
    if (leavesData && leavesData.leaves) {
      leavesData.leaves.forEach(l => {
        if (l.leave_type === 'emergency') emergencyCount++;
        else if (l.leave_type === 'normal') normalCount++;
      });
    }

    const bellContainer = document.querySelector('.nav-bell');
    if (!bellContainer) return;

    // Remove existing badge container or badges
    const existingContainer = bellContainer.querySelector('.badge-row-container');
    if (existingContainer) existingContainer.remove();
    const existingBadges = bellContainer.querySelectorAll('.nav-bell-badge');
    existingBadges.forEach(b => b.remove());

    const badgeContainer = document.createElement('div');
    badgeContainer.className = 'badge-row-container';
    badgeContainer.style.position = 'absolute';
    badgeContainer.style.bottom = '-8px';
    badgeContainer.style.right = '0';
    badgeContainer.style.display = 'flex';
    badgeContainer.style.flexDirection = 'row';
    badgeContainer.style.gap = '2px';
    badgeContainer.style.justifyContent = 'flex-end';
    badgeContainer.style.width = '100%';
    badgeContainer.style.pointerEvents = 'none'; // let clicks pass through to bell
    bellContainer.appendChild(badgeContainer);
    
    // Helper to create a badge
    const createBadge = (count, bg) => {
      if (count === 0) return;
      const badge = document.createElement('span');
      badge.className = 'nav-bell-badge';
      badge.textContent = count > 99 ? '99+' : count;
      badge.style.position = 'relative';
      badge.style.top = '0';
      badge.style.right = '0';
      badge.style.display = 'flex';
      badge.style.backgroundColor = bg;
      badge.style.border = `1px solid var(--surface, #1e1e1e)`;
      badge.style.padding = '1px 4px';
      badge.style.fontSize = '9px';
      badgeContainer.appendChild(badge);
    };

    // Create badges in order of priority (most critical on top/right)
    createBadge(normalCount, '#3b82f6'); // Blue for normal
    createBadge(emergencyCount, '#ef4444'); // Red for emergency
    createBadge(securityCount, '#f59e0b'); // Orange for security

  } catch (err) {
    console.error('Failed to update alert badges', err);
  }
}

// ── Dashboard ──────────────────────────────────────────────

function renderSparkline(elementId, dataArray, color) {
  const el = document.getElementById(elementId);
  if (!el) return;
  if (!dataArray || dataArray.length === 0) {
    el.innerHTML = '';
    return;
  }
  
  const width = 80;
  const height = 28;
  const max = Math.max(...dataArray, 1);
  const min = 0;
  const gradId = `spark-grad-${elementId}`;
  
  const points = dataArray.map((val, i) => {
    const x = (i / Math.max(dataArray.length - 1, 1)) * width;
    const y = Math.max(4, Math.min(height - 4, height - ((val - min) / (max - min)) * (height - 8) - 4));
    return `${x.toFixed(1)},${y.toFixed(1)}`;
  });

  const polylinePoints = points.join(' ');
  const areaPoints = `0,${height} ${polylinePoints} ${width},${height}`;

  el.innerHTML = `<svg width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" fill="none" xmlns="http://www.w3.org/2000/svg">
    <defs>
      <linearGradient id="${gradId}" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0%" stop-color="${color}" stop-opacity="0.3"/>
        <stop offset="100%" stop-color="${color}" stop-opacity="0.0"/>
      </linearGradient>
    </defs>
    <polygon points="${areaPoints}" fill="url(#${gradId})"/>
    <polyline points="${polylinePoints}" fill="none" stroke="${color}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
  </svg>`;
}

function renderStatChange(elementId, todayVal, yesterdayVal, isRate = false) {
  const el = document.getElementById(elementId);
  if (!el) return;
  
  if (yesterdayVal === undefined) {
    el.innerHTML = '<span style="color:var(--text-dim); font-size:11px;">No previous data</span>';
    return;
  }
  
  const diff = todayVal - yesterdayVal;
  if (diff === 0) {
    el.innerHTML = '<span style="color:var(--text-dim); font-size:11px;">0% from yesterday</span>';
    return;
  }
  
  let percentage = 0;
  if (yesterdayVal > 0) {
    percentage = ((diff / yesterdayVal) * 100).toFixed(1);
  } else {
    percentage = 100;
  }
  
  if (isRate) {
    percentage = diff.toFixed(1);
  }
  
  const isFailure = elementId.includes('failure');
  const isPositive = diff > 0;
  const isGood = isFailure ? !isPositive : isPositive;
  const color = isGood ? 'var(--success)' : 'var(--error)';
  const sign = isPositive ? '+' : '';
  const text = isRate ? `${sign}${percentage}% from yesterday` : `${sign}${diff} from yesterday`;
  
  el.innerHTML = `<span style="color:${color}; font-size:11px; font-weight:600; display:inline-flex; align-items:center; gap:2px;">${isGood ? '↑' : '↓'} ${text}</span>`;
}

async function loadDashboard() {
  const data = await api('/admin/stats');
  if (!data) return;

  // Stat cards
  const valFaculty = document.getElementById('val-teachers');
  const valSuccess = document.getElementById('val-success');
  const valFailure = document.getElementById('val-failure');
  const valRate = document.getElementById('val-rate');
  const rateLifetimeSub = document.getElementById('rate-lifetime-sub');

  if (valFaculty) valFaculty.textContent = data.total_teachers ?? '—';
  if (valSuccess) valSuccess.textContent = data.today_success ?? '—';
  if (valFailure) valFailure.textContent = data.today_failure ?? '—';
  if (valRate) valRate.textContent = data.overall_success_rate != null ? data.overall_success_rate + '%' : '—';
  if (rateLifetimeSub) {
    rateLifetimeSub.textContent = 'Lifetime Scans: ' + (data.total_logs != null ? data.total_logs.toLocaleString() : '—');
  }
    
  if (data.yesterday_success !== undefined) {
    const changeFaculty = document.getElementById('change-teachers');
    if (changeFaculty) {
      changeFaculty.innerHTML = '<span style="color:var(--text-muted)">All systems operational</span>';
    }
    renderStatChange('change-success', data.today_success, data.yesterday_success);
    renderStatChange('change-failure', data.today_failure, data.yesterday_failure);
    
    // Sparklines (using success_trend or failure_trend for others if they exist)
    renderSparkline('spark-success', data.success_trend, '#10b981');
    renderSparkline('spark-failure', data.failure_trend, '#ef4444');
    
    // Render small doughnut charts
    renderFacultyChart(data.total_teachers || 0, data.inactive_teachers || 0);
    renderRateGauge(data.overall_success_rate || 0);

    // Render Month Authentication Trend Area-Line Chart
    renderTrendChart(data.success_trend || [], data.failure_trend || [], data.trend_month, data.trend_days);
  }

  // Today's attendance chart
  renderTodayChart(data.today_success || 0, data.today_failure || 0);

  // Failure breakdown chart
  const stages = data.failure_by_stage || {};
  renderFailureChart(stages);

  // Recent logs
  loadRecentLogs();
}

// ── Interactive Telemetry & Chart Management ─────────────────────────

window._trendState = {
  range: '30d',
  style: 'line',
  successTrend: [],
  failureTrend: [],
  monthStr: '',
  daysCount: 30
};

async function refreshTelemetry() {
  const icon = document.getElementById('refresh-spinner-icon');
  if (icon) icon.style.animation = 'spin 0.8s linear infinite';
  try {
    await loadDashboard();
  } finally {
    if (icon) {
      setTimeout(() => { icon.style.animation = ''; }, 600);
    }
  }
}

function setTrendRange(range) {
  if (!window._trendState) return;
  window._trendState.range = range;
  document.getElementById('btn-trend-30d')?.classList.toggle('active', range === '30d');
  document.getElementById('btn-trend-7d')?.classList.toggle('active', range === '7d');
  rebuildTrendChart();
}

function setTrendStyle(style) {
  if (!window._trendState) return;
  window._trendState.style = style;
  document.getElementById('btn-trend-line')?.classList.toggle('active', style === 'line');
  document.getElementById('btn-trend-bar')?.classList.toggle('active', style === 'bar');
  rebuildTrendChart();
}

function renderTrendChart(successTrend, failureTrend, monthStr, daysCount) {
  window._trendState.successTrend = successTrend || [];
  window._trendState.failureTrend = failureTrend || [];
  window._trendState.monthStr = monthStr || '';
  window._trendState.daysCount = daysCount || successTrend.length || 30;

  const monthLabel = document.getElementById('trend-month-label');
  if (monthLabel && monthStr) {
    monthLabel.textContent = monthStr;
  }

  rebuildTrendChart();
}

function getChartThemeColors() {
  const isLight = document.documentElement.getAttribute('data-theme') === 'light';
  return {
    isLight,
    textColor: isLight ? '#64748b' : '#94a3b8',
    labelColor: isLight ? '#334155' : '#cbd5e1',
    gridColor: isLight ? 'rgba(15, 23, 42, 0.06)' : 'rgba(255, 255, 255, 0.04)',
    gridColorX: isLight ? 'rgba(15, 23, 42, 0.04)' : 'rgba(255, 255, 255, 0.03)',
    tooltipBg: isLight ? '#ffffff' : '#111118',
    tooltipTitle: isLight ? '#0f172a' : '#e2e8f0',
    tooltipBody: isLight ? '#475569' : '#94a3b8',
    tooltipBorder: isLight ? '#e2e8f0' : 'rgba(255, 255, 255, 0.08)',
    primary: isLight ? '#7c3aed' : '#8b5cf6',
    emptyTrack: isLight ? 'rgba(15, 23, 42, 0.06)' : 'rgba(255, 255, 255, 0.05)'
  };
}

function rebuildTrendChart() {
  const canvas = document.getElementById('trendChart');
  if (!canvas) return;
  if (trendChart) trendChart.destroy();

  const state = window._trendState;
  const is7d = state.range === '7d';
  const isLine = state.style === 'line';
  const daysInMonth = state.daysCount || state.successTrend.length || 30;

  let labels = [];
  let sData = [];
  let fData = [];

  if (is7d) {
    const sliceLen = Math.min(7, state.successTrend.length);
    const startIdx = Math.max(0, state.successTrend.length - sliceLen);
    sData = state.successTrend.slice(startIdx);
    fData = state.failureTrend.slice(startIdx);
    for (let i = 0; i < sData.length; i++) {
      labels.push(`Day ${startIdx + i + 1}`);
    }
  } else {
    sData = state.successTrend;
    fData = state.failureTrend;
    for (let i = 1; i <= daysInMonth; i++) {
      labels.push(i.toString());
    }
  }

  // Summary Metrics
  const totalSuccess = state.successTrend.reduce((a, b) => a + b, 0);
  const totalFailure = state.failureTrend.reduce((a, b) => a + b, 0);
  const totalScans = totalSuccess + totalFailure;

  const chip = document.getElementById('chip-total-scans');
  if (chip) {
    chip.style.display = 'inline-flex';
    chip.textContent = `Month Total: ${totalScans.toLocaleString()} Scans`;
  }

  // Standby Banner visibility
  const standbyBanner = document.getElementById('trend-standby-banner');
  if (standbyBanner) {
    standbyBanner.style.display = totalScans === 0 ? 'block' : 'none';
  }

  const ctx = canvas.getContext('2d');
  const themeColors = getChartThemeColors();

  // Create smooth gradients for Line/Spline mode
  let gradSuccess = '#10b981';
  let gradFailure = '#ef4444';
  if (isLine) {
    const gS = ctx.createLinearGradient(0, 0, 0, 260);
    gS.addColorStop(0, themeColors.isLight ? 'rgba(16, 185, 129, 0.22)' : 'rgba(16, 185, 129, 0.28)');
    gS.addColorStop(1, 'rgba(16, 185, 129, 0.0)');
    gradSuccess = gS;

    const gF = ctx.createLinearGradient(0, 0, 0, 260);
    gF.addColorStop(0, themeColors.isLight ? 'rgba(239, 68, 68, 0.18)' : 'rgba(239, 68, 68, 0.24)');
    gF.addColorStop(1, 'rgba(239, 68, 68, 0.0)');
    gradFailure = gF;
  }

  trendChart = new Chart(ctx, {
    type: isLine ? 'line' : 'bar',
    data: {
      labels,
      datasets: [
        {
          label: 'Verified Passes',
          data: sData,
          backgroundColor: isLine ? gradSuccess : '#10b981',
          borderColor: '#10b981',
          borderWidth: isLine ? 2.2 : 0,
          borderRadius: isLine ? 0 : 4,
          fill: isLine,
          tension: 0.38,
          pointRadius: isLine ? (is7d ? 4 : (totalScans > 0 ? 2 : 0)) : 0,
          pointHoverRadius: 6,
          pointBackgroundColor: '#10b981',
          barPercentage: 0.65,
          categoryPercentage: 0.8
        },
        {
          label: 'Flagged / Failed',
          data: fData,
          backgroundColor: isLine ? gradFailure : '#ef4444',
          borderColor: '#ef4444',
          borderWidth: isLine ? 2.0 : 0,
          borderRadius: isLine ? 0 : 4,
          fill: isLine,
          tension: 0.38,
          pointRadius: isLine ? (is7d ? 4 : (totalScans > 0 ? 2 : 0)) : 0,
          pointHoverRadius: 6,
          pointBackgroundColor: '#ef4444',
          barPercentage: 0.65,
          categoryPercentage: 0.8
        }
      ]
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      interaction: {
        mode: 'index',
        intersect: false,
      },
      plugins: {
        legend: {
          display: true,
          position: 'top',
          align: 'end',
          labels: {
            usePointStyle: true,
            boxWidth: 8,
            color: themeColors.labelColor,
            font: { family: 'Inter', size: 11, weight: '600' }
          }
        },
        tooltip: {
          backgroundColor: themeColors.tooltipBg,
          titleColor: themeColors.tooltipTitle,
          bodyColor: themeColors.tooltipBody,
          borderColor: themeColors.tooltipBorder,
          borderWidth: 1,
          padding: 12,
          cornerRadius: 8,
          titleFont: { family: 'Inter', size: 13, weight: 'bold' },
          bodyFont: { family: 'Inter', size: 12 },
          usePointStyle: true,
          callbacks: {
            title: function(context) {
              const day = context[0].label;
              const month = state.monthStr ? state.monthStr.split(' ')[0] : '';
              return month ? `${month} · ${day}` : day;
            }
          }
        }
      },
      scales: {
        x: {
          stacked: !isLine,
          ticks: { color: themeColors.textColor, font: { family: 'Inter', size: 10 } },
          grid: { color: themeColors.gridColorX },
        },
        y: {
          stacked: !isLine,
          ticks: { color: '#64748b', font: { family: 'Inter', size: 10 }, precision: 0 },
          grid: { color: themeColors.gridColor, borderDash: [4, 4] },
          beginAtZero: true,
          suggestedMax: isLine ? 2 : undefined
        }
      }
    }
  });
}

function renderTodayChart(success, failure) {
  const ctx = document.getElementById('todayChart');
  if (!ctx) return;
  if (todayChart) todayChart.destroy();

  window._todayState = { success, failure };
  const themeColors = getChartThemeColors();

  const total = success + failure;
  const pct = total > 0 ? Math.round((success / total) * 100) : 0;

  const succEl = document.getElementById('today-success-count');
  const failEl = document.getElementById('today-failure-count');
  const dValEl = document.getElementById('today-doughnut-val');
  const dLblEl = document.getElementById('today-doughnut-lbl');

  if (succEl) succEl.textContent = success.toLocaleString();
  if (failEl) failEl.textContent = failure.toLocaleString();
  if (dValEl) dValEl.textContent = total > 0 ? `${pct}%` : '0';
  if (dLblEl) dLblEl.textContent = total > 0 ? 'PASS' : 'TODAY';

  const hasData = success > 0 || failure > 0;

  todayChart = new Chart(ctx, {
    type: 'doughnut',
    data: {
      labels: hasData ? ['Successful', 'Failed'] : ['No Data'],
      datasets: [{
        data: hasData ? [success, failure] : [1],
        backgroundColor: hasData ? ['#10b981', '#ef4444'] : [themeColors.emptyTrack],
        borderWidth: 0,
      }],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      cutout: '76%',
      plugins: {
        legend: { display: false },
        tooltip: {
          enabled: hasData,
          backgroundColor: themeColors.tooltipBg,
          titleColor: themeColors.tooltipTitle,
          bodyColor: themeColors.tooltipBody,
          borderColor: themeColors.tooltipBorder,
          borderWidth: 1,
          padding: 10,
          cornerRadius: 8,
          callbacks: {
            label: (c) => ` ${c.label}: ${c.parsed}`
          }
        },
      },
    },
  });
}

function renderFacultyChart(active, inactive) {
  const ctx = document.getElementById('chart-teachers');
  if (!ctx) return;
  if (teachersChart) teachersChart.destroy();
  
  window._facultyState = { total: active, inactive };
  const themeColors = getChartThemeColors();
  const hasData = active > 0 || inactive > 0;
  
  teachersChart = new Chart(ctx, {
    type: 'doughnut',
    data: {
      labels: hasData ? ['Active', 'Inactive'] : ['No Data'],
      datasets: [{
        data: hasData ? [active, inactive] : [1],
        backgroundColor: hasData ? [themeColors.primary, themeColors.emptyTrack] : [themeColors.emptyTrack],
        borderWidth: 0,
      }],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      cutout: '72%',
      plugins: {
        legend: { display: false },
        tooltip: {
          enabled: hasData,
          backgroundColor: themeColors.tooltipBg,
          titleColor: themeColors.tooltipTitle,
          bodyColor: themeColors.tooltipBody,
          borderColor: themeColors.tooltipBorder,
          borderWidth: 1,
          padding: 8,
          cornerRadius: 6,
          bodyFont: { family: 'Inter', size: 10 },
          callbacks: {
            label: (c) => ` ${c.label}: ${c.parsed}`
          }
        },
      },
    },
  });
}

function renderRateGauge(rate) {
  const ctx = document.getElementById('chart-rate-gauge');
  if (!ctx) return;
  if (rateGaugeChart) rateGaugeChart.destroy();
  
  window._rateState = { rate };
  const themeColors = getChartThemeColors();
  const remaining = Math.max(0, 100 - rate);
  const gaugeColor = rate >= 80 ? '#10b981' : rate >= 50 ? themeColors.primary : '#f59e0b';
  
  rateGaugeChart = new Chart(ctx, {
    type: 'doughnut',
    data: {
      labels: ['Success', 'Failed'],
      datasets: [{
        data: [rate, remaining],
        backgroundColor: [gaugeColor, themeColors.emptyTrack],
        borderWidth: 0,
        borderRadius: 2,
      }],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      cutout: '75%',
      plugins: {
        legend: { display: false },
        tooltip: { enabled: false },
      },
    },
  });
}

function renderFailureChart(stages) {
  const listEl = document.getElementById('diagnostic-list');
  if (!listEl) return;

  const labelMap = {
    'auto_absent': {
      name: 'Auto Shift Cutoff',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#f43f5e" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>`,
      color: '#f43f5e'
    },
    'face_recognition': {
      name: 'Biometric Face Match',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#a855f7" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 3H5a2 2 0 0 0-2 2v3m18 0V5a2 2 0 0 0-2-2h-3m0 18h3a2 2 0 0 0 2-2v-3M3 16v3a2 2 0 0 0 2 2h3"/><circle cx="12" cy="12" r="3.5"/></svg>`,
      color: '#a855f7'
    },
    'liveness': {
      name: 'Liveness & Anti-Spoof',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#10b981" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><polyline points="9 12 11 14 15 10"/></svg>`,
      color: '#10b981'
    },
    'geofence': {
      name: 'Campus Perimeter',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#38bdf8" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0 1 18 0z"/><circle cx="12" cy="10" r="3"/></svg>`,
      color: '#38bdf8'
    },
    'face_detection': {
      name: 'Detection & Blur Filter',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#f59e0b" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>`,
      color: '#f59e0b'
    },
    'attempt_limit': {
      name: 'Max Attempts Exceeded',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#fb7185" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="4.93" y1="4.93" x2="19.07" y2="19.07"/></svg>`,
      color: '#fb7185'
    },
    'buffer_zone': {
      name: 'Perimeter Buffer Zone',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#818cf8" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polygon points="3 11 22 2 13 21 11 13 3 11"/></svg>`,
      color: '#818cf8'
    },
    'frame_decode': {
      name: 'Video Frame Ingestion',
      icon: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#64748b" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="4" width="15" height="16" rx="2"/><polygon points="17 8 22 5 22 19 17 16"/></svg>`,
      color: '#64748b'
    }
  };

  const keys = Object.keys(stages || {});
  let totalFailures = 0;
  keys.forEach(k => { totalFailures += (stages[k] || 0); });

  const badge = document.getElementById('diagnostic-total-badge');
  if (badge) {
    badge.textContent = `${totalFailures} AUDIT FLAGS`;
    badge.style.color = totalFailures > 0 ? '#f59e0b' : '#10b981';
    badge.style.borderColor = totalFailures > 0 ? 'rgba(245, 158, 11, 0.3)' : 'rgba(16, 185, 129, 0.3)';
    badge.style.background = totalFailures > 0 ? 'rgba(245, 158, 11, 0.1)' : 'rgba(16, 185, 129, 0.1)';
  }

  if (totalFailures === 0) {
    listEl.innerHTML = `
      <div style="text-align: center; padding: 22px 12px; color: var(--text-muted);">
        <div style="display:flex; justify-content:center; margin-bottom: 8px;">
          <svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="#10b981" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><polyline points="9 12 11 14 15 10"/></svg>
        </div>
        <div style="font-size: 13px; font-weight: 700; color: #34d399; margin-bottom: 3px;">Zero Security Anomalies</div>
        <div style="font-size: 11px; color: var(--text-dim); line-height: 1.4;">All verification attempts adhering to campus geofencing, facial recognition, and anti-spoof thresholds.</div>
      </div>
    `;
    return;
  }

  // Sort keys by count descending
  const sortedKeys = keys.filter(k => (stages[k] || 0) > 0).sort((a, b) => (stages[b] || 0) - (stages[a] || 0));
  const displayKeys = sortedKeys.length > 0 ? sortedKeys.slice(0, 5) : ['auto_absent', 'face_recognition', 'liveness', 'geofence', 'face_detection'];

  const fallbackIcon = `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#94a3b8" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>`;

  listEl.innerHTML = displayKeys.map(k => {
    const info = labelMap[k] || { name: k.replace(/_/g, ' '), icon: fallbackIcon, color: '#94a3b8' };
    const count = stages[k] || 0;
    const pct = totalFailures > 0 ? Math.round((count / totalFailures) * 100) : 0;
    return `
      <div class="diag-item">
        <div class="diag-meta">
          <span class="diag-name" style="display:inline-flex; align-items:center; gap:6px;">
            <span style="display:inline-flex; align-items:center;">${info.icon}</span>
            <span>${info.name}</span>
          </span>
          <span class="diag-badge" style="color: ${info.color}; border-color: ${info.color}40;">${count} (${pct}%)</span>
        </div>
        <div class="diag-track">
          <div class="diag-fill" style="width: ${Math.max(pct, count > 0 ? 5 : 0)}%; background: ${info.color}; box-shadow: 0 0 8px ${info.color}50;"></div>
        </div>
      </div>
    `;
  }).join('');
}

async function loadRecentLogs() {
  const data = await api('/admin/attendance?per_page=8');
  if (!data) return;

  const tbody = document.getElementById('recent-tbody');
  if (!tbody) return;

  const validLogs = data.logs.filter(log => {
    if (log.action_type === 'demo_test') return false;
    return !log.reason || (!log.reason.includes('Demo Mode') && !log.reason.includes('Auto-marked absent'));
  });

  if (!validLogs.length) {
    tbody.innerHTML = '<tr><td colspan="4" class="td-loading">No recent activity detected</td></tr>';
    return;
  }

  tbody.innerHTML = validLogs.map(log => {
    // 1. Premium Avatar Layout with dynamic fallback initials
    const initials = (log.teacher_name || 'T').charAt(0).toUpperCase();
    const hasAvatar = !!log.profile_pic;
    const avatarUrl = hasAvatar ? (log.profile_pic.startsWith('data:') ? log.profile_pic : 'data:image/jpeg;base64,' + log.profile_pic) : '';
    
    const avatarHTML = hasAvatar
      ? `<div style="position:relative; width:32px; height:32px; flex-shrink:0;">
           <img src="${avatarUrl}" alt="${escHtml(log.teacher_name)}" style="width:32px; height:32px; border-radius:50%; object-fit:cover; border:1.5px solid rgba(124, 58, 237, 0.3); box-shadow: 0 2px 8px rgba(0,0,0,0.2);" onerror="this.style.display='none'; this.nextElementSibling.style.display='flex';" />
           <div style="display:none; width:32px; height:32px; border-radius:50%; background:linear-gradient(135deg, #c084fc 0%, #6366f1 100%); color:#fff; font-weight:600; font-size:12px; align-items:center; justify-content:center; border:1.5px solid rgba(124, 58, 237, 0.35); box-shadow:0 2px 8px rgba(0,0,0,0.2);">${initials}</div>
         </div>`
      : `<div style="width:32px; height:32px; border-radius:50%; background:linear-gradient(135deg, #c084fc 0%, #6366f1 100%); color:#fff; font-weight:600; font-size:12px; display:flex; align-items:center; justify-content:center; border:1.5px solid rgba(124, 58, 237, 0.35); box-shadow:0 2px 8px rgba(0,0,0,0.2); flex-shrink:0;">${initials}</div>`;

    const nameDisplay = `
      <div style="display:flex; align-items:center; gap:12px;">
        ${avatarHTML}
        <div style="display:flex; flex-direction:column; gap:2px;">
          <span style="font-weight:600; color:var(--text); font-size:13.5px;">${escHtml(log.teacher_name || '—')}</span>
          <span class="reg-badge">${escHtml(log.reg_no || '—')}</span>
        </div>
      </div>
    `;

    // 2. Styled Split Time Layout
    const dtParts = formatDt(log.timestamp).split(', ');
    const dateStr = dtParts[0] || '—';
    const timeStr = dtParts[1] || '';
    
    const timeDisplay = `
      <div style="display:flex; flex-direction:column; gap:2px;">
        <span style="font-size:13px; color:var(--text); font-weight:500;">${dateStr}</span>
        <span style="font-size:11px; color:var(--text-muted); display:flex; align-items:center; gap:4px;">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="width:12px; height:12px; color:var(--text-muted);"><circle cx="12" cy="12" r="10"></circle><polyline points="12 6 12 12 16 14"></polyline></svg>
          ${timeStr}
        </span>
      </div>
    `;

    // 3. Unified Pill Badges
    const statusRaw = (log.status_display || log.status || '').toUpperCase();
    let statusClass = 'neutral';
    if (statusRaw.includes('SUCCESS') || statusRaw.includes('FULL') || statusRaw.includes('SUCCESSFUL')) {
      statusClass = 'success';
    } else if (statusRaw.includes('FAIL') || statusRaw.includes('ABSENT') || statusRaw.includes('ERROR')) {
      statusClass = 'failure';
    } else if (statusRaw.includes('HALF') || statusRaw.includes('LEAVE') || statusRaw.includes('FLAGGED') || statusRaw.includes('WARN')) {
      statusClass = 'warning';
    }
    const statusBadge = `<span class="badge-pill badge-pill--${statusClass}">${statusRaw}</span>`;

    // 4. Smart Callouts for Reasons
    let reasonClass = 'success';
    let reasonIcon = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="width:13px; height:13px; flex-shrink: 0;"><polyline points="20 6 9 17 4 12"></polyline></svg>`;
    
    const isSuccess = log.status === 'success';
    if (!isSuccess) {
      const reasonLower = (log.reason || '').toLowerCase();
      if (reasonLower.includes('geofence') || reasonLower.includes('premises') || reasonLower.includes('location') || reasonLower.includes('zone')) {
        reasonClass = 'warning';
        reasonIcon = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="width:13px; height:13px; flex-shrink: 0;"><path d="M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0 1 18 0z"></path><circle cx="12" cy="10" r="3"></circle></svg>`;
      } else {
        reasonClass = 'failure';
        reasonIcon = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="width:13px; height:13px; flex-shrink: 0;"><circle cx="12" cy="12" r="10"></circle><line x1="12" y1="8" x2="12" y2="12"></line><line x1="12" y1="16" x2="12.01" y2="16"></line></svg>`;
      }
    }

    return `
      <tr>
        <td>${nameDisplay}</td>
        <td>${timeDisplay}</td>
        <td>${statusBadge}</td>
        <td>
          <div class="reason-callout reason-callout--${reasonClass}" title="${escHtml(log.reason || '—')}">
            ${reasonIcon}
            <span class="reason-text">${escHtml(log.reason || 'Verification successful')}</span>
          </div>
        </td>
      </tr>
    `;
  }).join('');
}

// ── Custom Dialog Helpers (replaces browser confirm/alert) ──────────────────

/**
 * Show a styled in-app confirm dialog (Light & Dark theme native).
 * Returns a Promise<boolean> — true if confirmed, false if cancelled.
 */
function uiConfirm(message, options = {}) {
  const isDanger = typeof options === 'boolean' ? options : (options && options.danger);
  const title = (options && options.title) || (isDanger ? 'Confirm Action' : 'Please Confirm');

  return new Promise(resolve => {
    const existing = document.getElementById('ui-confirm-overlay');
    if (existing) existing.remove();

    const overlay = document.createElement('div');
    overlay.id = 'ui-confirm-overlay';
    overlay.className = 'modal-overlay ui-dialog-overlay';

    const btnColor = isDanger ? '#ef4444' : 'var(--primary, #7c3aed)';

    overlay.innerHTML = `
      <div class="modal-card ui-dialog-card">
        <div class="ui-dialog-icon ${isDanger ? 'ui-dialog-icon--error' : 'ui-dialog-icon--warning'}">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
            <path d="M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"/>
            <line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/>
          </svg>
        </div>
        ${title ? `<h3 class="ui-dialog-title">${typeof escHtml === 'function' ? escHtml(title) : title}</h3>` : ''}
        <p class="ui-dialog-msg">${typeof escHtml === 'function' ? escHtml(message) : message}</p>
        <div style="display:flex;gap:12px;margin-top:4px;">
          <button id="ui-confirm-cancel" class="ui-dialog-btn-cancel">Cancel</button>
          <button id="ui-confirm-ok" class="ui-dialog-btn-ok" style="flex:1;background:${btnColor};">Confirm</button>
        </div>
      </div>
    `;

    document.body.appendChild(overlay);

    const cleanupAndResolve = (val) => {
      overlay.remove();
      resolve(val);
    };

    document.getElementById('ui-confirm-ok').onclick = () => cleanupAndResolve(true);
    document.getElementById('ui-confirm-cancel').onclick = () => cleanupAndResolve(false);
    overlay.addEventListener('click', e => { if (e.target === overlay) cleanupAndResolve(false); });
  });
}

/**
 * Show a styled in-app alert (info/success/error notice, Light & Dark theme native).
 * Supports both signatures:
 *   uiAlert('Message', { type: 'error' })
 *   uiAlert('Title', 'Message')
 */
function uiAlert(arg1, arg2) {
  let title = '';
  let message = '';
  let type = 'info';

  if (typeof arg2 === 'string') {
    title = arg1 || '';
    message = arg2 || '';
  } else if (typeof arg2 === 'object' && arg2 !== null) {
    message = arg1 || '';
    type = arg2.type || 'info';
    title = arg2.title || '';
  } else {
    message = arg1 || '';
    type = 'info';
  }

  return new Promise(resolve => {
    const existing = document.getElementById('ui-alert-overlay');
    if (existing) existing.remove();

    const overlay = document.createElement('div');
    overlay.id = 'ui-alert-overlay';
    overlay.className = 'modal-overlay ui-dialog-overlay';

    let iconSvg = '';
    let iconClass = 'ui-dialog-icon--info';
    let btnColor = 'var(--primary, #7c3aed)';

    if (type === 'error') {
      iconClass = 'ui-dialog-icon--error';
      btnColor = '#ef4444';
      iconSvg = `
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <circle cx="12" cy="12" r="10"/>
          <line x1="12" y1="8" x2="12" y2="12"/>
          <line x1="12" y1="16" x2="12.01" y2="16"/>
        </svg>
      `;
    } else if (type === 'success') {
      iconClass = 'ui-dialog-icon--success';
      btnColor = '#10b981';
      iconSvg = `
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/>
          <polyline points="22 4 12 14.01 9 11.01"/>
        </svg>
      `;
    } else {
      iconClass = 'ui-dialog-icon--info';
      btnColor = 'var(--primary, #7c3aed)';
      iconSvg = `
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <circle cx="12" cy="12" r="10"/>
          <line x1="12" y1="16" x2="12" y2="12"/>
          <line x1="12" y1="8" x2="12.01" y2="8"/>
        </svg>
      `;
    }

    const safeTitle = typeof escHtml === 'function' ? escHtml(title) : title;
    const safeMsg = typeof escHtml === 'function' ? escHtml(message) : message;

    overlay.innerHTML = `
      <div class="modal-card ui-dialog-card">
        <div class="ui-dialog-icon ${iconClass}">
          ${iconSvg}
        </div>
        ${safeTitle ? `<h3 class="ui-dialog-title">${safeTitle}</h3>` : ''}
        <p class="ui-dialog-msg">${safeMsg}</p>
        <button id="ui-alert-ok" class="ui-dialog-btn-ok" style="background:${btnColor};">OK</button>
      </div>
    `;

    document.body.appendChild(overlay);

    const cleanupAndResolve = () => {
      overlay.remove();
      resolve();
    };

    document.getElementById('ui-alert-ok').onclick = cleanupAndResolve;
    overlay.addEventListener('click', e => { if (e.target === overlay) cleanupAndResolve(); });
  });
}

// Make globally accessible
window.uiAlert = uiAlert;
window.uiConfirm = uiConfirm;


// --- Uiverse Custom Dropdown Logic ---
function initUiverseSelects() {
  document.querySelectorAll('.uiverse-select').forEach(selectEl => {
    // Prevent double initialization
    if (selectEl.dataset.initialized) return;
    selectEl.dataset.initialized = "true";

    const selectedTextSpan = selectEl.querySelector('.uiverse-selected-text');
    const radios = selectEl.querySelectorAll('input[type="radio"]');
    const checkboxes = selectEl.querySelectorAll('input[type="checkbox"]');
    const isMulti = checkboxes.length > 0;

    const selectedDiv = selectEl.querySelector('.uiverse-selected');
    if (selectedDiv) {
      selectedDiv.addEventListener('click', (e) => {
        e.stopPropagation();
        document.querySelectorAll('.uiverse-select').forEach(el => {
          if (el !== selectEl) el.classList.remove('open');
        });
        selectEl.classList.toggle('open');
      });
    }

    // Helper to update text for multi-select
    const updateMultiText = () => {
      const checkedBoxes = Array.from(checkboxes).filter(cb => cb.checked);
      if (checkedBoxes.length === 0) {
        selectedTextSpan.textContent = "Select School / Department";
      } else if (checkedBoxes.length === 1) {
        const label = selectEl.querySelector(`label[for="${checkedBoxes[0].id}"]`);
        selectedTextSpan.textContent = label ? (label.getAttribute('data-txt') || label.textContent) : "1 selected";
      } else {
        selectedTextSpan.textContent = `${checkedBoxes.length} departments selected`;
      }
    };

    if (isMulti) {
      updateMultiText();
      checkboxes.forEach(cb => {
        cb.addEventListener('change', (e) => {
          updateMultiText();
          selectEl.dispatchEvent(new Event('change', { bubbles: true }));
        });
      });
    } else {
      // On load, set the text to the checked radio (if any)
      const checkedRadio = selectEl.querySelector('input[type="radio"]:checked');
      if (checkedRadio && checkedRadio.id) {
        const label = selectEl.querySelector(`label[for="${checkedRadio.id}"]`);
        if (label) selectedTextSpan.textContent = label.getAttribute('data-txt') || label.textContent;
      }

      radios.forEach(radio => {
        radio.addEventListener('change', (e) => {
          if (e.target.checked && e.target.id) {
            const label = selectEl.querySelector(`label[for="${e.target.id}"]`);
            if (label) {
              selectedTextSpan.textContent = label.getAttribute('data-txt') || label.textContent;
            }
            selectEl.classList.remove('open');
            selectEl.dispatchEvent(new Event('change', { bubbles: true }));
          }
        });
      });
    }
  });

  // Close selects when clicking outside
  document.addEventListener('click', (e) => {
    document.querySelectorAll('.uiverse-select.open').forEach(el => {
      if (!el.contains(e.target)) {
        el.classList.remove('open');
      }
    });
  });
}

// Helper to get value
function getUiverseSelectValue(selectId) {
  const container = document.getElementById(selectId);
  if (!container) return null;
  const checked = container.querySelector('input[type="radio"]:checked');
  return checked ? checked.value : null;
}

// Helper to set value
function setUiverseSelectValue(selectId, value) {
  const container = document.getElementById(selectId);
  if (!container) return;
  const radios = container.querySelectorAll('input[type="radio"]');
  let matched = false;
  radios.forEach(r => {
    if (r.value === value || r.id === value) {
      r.checked = true;
      r.dispatchEvent(new Event('change'));
      matched = true;
    }
  });
  // If not matched, select the first option
  if (!matched && radios.length > 0) {
    radios[0].checked = true;
    radios[0].dispatchEvent(new Event('change'));
  }
}

// Auto-init on DOMContentLoaded
document.addEventListener('DOMContentLoaded', initUiverseSelects);


// ── Theme Management & Telemetry Synchronization ───────────────────────────
window.applyAdminTheme = function(theme, save = true) {
  const validTheme = (theme === 'light' || theme === 'dark') ? theme : 'dark';
  document.documentElement.setAttribute('data-theme', validTheme);
  
  if (save) {
    try {
      localStorage.setItem('geoface_admin_theme', validTheme);
    } catch (_) {}
  }

  // Update theme toggle button title/tooltip if element exists
  const toggleBtn = document.getElementById('nav-theme-toggle');
  if (toggleBtn) {
    toggleBtn.setAttribute('title', validTheme === 'light' ? 'Switch to Dark Mode' : 'Switch to Light Mode');
    toggleBtn.setAttribute('aria-label', validTheme === 'light' ? 'Switch to Dark Mode' : 'Switch to Light Mode');
  }

  // Live refresh telemetry charts with new palette
  if (typeof rebuildTrendChart === 'function' && window._trendState) {
    rebuildTrendChart();
  }
  if (typeof renderTodayChart === 'function' && window._todayState) {
    renderTodayChart(window._todayState.success, window._todayState.failure);
  }
  if (typeof renderFacultyChart === 'function' && window._facultyState) {
    renderFacultyChart(window._facultyState.total, window._facultyState.inactive);
  }
  if (typeof renderRateGauge === 'function' && window._rateState) {
    renderRateGauge(window._rateState.rate);
  }

  // Notify custom listeners (e.g. Map tiles layer switcher)
  if (typeof window.onAdminThemeChanged === 'function') {
    window.onAdminThemeChanged(validTheme);
  }
};

window.toggleAdminTheme = function() {
  const current = document.documentElement.getAttribute('data-theme') || 'dark';
  const next = current === 'light' ? 'dark' : 'light';
  window.applyAdminTheme(next, true);
};

// Initialize Theme on load
(function initAdminTheme() {
  const saved = localStorage.getItem('geoface_admin_theme');
  const prefersLight = window.matchMedia && window.matchMedia('(prefers-color-scheme: light)').matches;
  const initialTheme = saved || (prefersLight ? 'light' : 'dark');
  document.documentElement.setAttribute('data-theme', initialTheme);

  // Sync across open browser tabs
  window.addEventListener('storage', function(e) {
    if (e.key === 'geoface_admin_theme' && e.newValue) {
      window.applyAdminTheme(e.newValue, false);
    }
  });
})();
