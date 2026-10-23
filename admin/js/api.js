// ============================================================
// GeoFace Admin Panel — API Service
// ============================================================

const API_BASE = '/api'; // Production-ready (proxied via Nginx)

const TOKEN_KEY = 'geoface_admin_token';
const ADMIN_DATA_KEY = 'geoface_admin_data';

function getToken() {
  return sessionStorage.getItem(TOKEN_KEY);
}

function setToken(t) {
  sessionStorage.setItem(TOKEN_KEY, t);
}

function clearToken() {
  sessionStorage.removeItem(TOKEN_KEY);
  sessionStorage.removeItem(ADMIN_DATA_KEY);
}

function getAdminData() {
  try { return JSON.parse(sessionStorage.getItem(ADMIN_DATA_KEY) || 'null'); } catch { return null; }
}

function isCurrentAdminHeadAdmin() {
  const admin = getAdminData();
  return admin && admin.is_head_admin === true;
}

/**
 * Central fetch wrapper. Automatically attaches Authorization header.
 * Returns parsed JSON on success, null on error (shows error in console).
 */
async function api(path, method = 'GET', body = null) {
  let token = getToken();
  if (!token) {
    if (window.location.pathname.endsWith('index.html') || window.location.pathname.endsWith('/admin/')) {
      if (typeof showLoginModal === 'function') showLoginModal();
    } else {
      window.location.href = 'index.html';
    }
    return null;
  }
  const opts = {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
  };
  if (body) opts.body = JSON.stringify(body);

  try {
    const res = await fetch(`${API_BASE}${path}`, opts);
    const json = await res.json().catch(() => ({}));

    if (res.status === 401 || (res.status === 422 && String(json.msg || json.error || '').toLowerCase().includes('token'))) {
      clearToken();
      if (window.location.pathname.endsWith('index.html') || window.location.pathname.endsWith('/admin/')) {
        if (typeof showLoginModal === 'function') showLoginModal();
      } else {
        window.location.href = 'index.html';
      }
      return null;
    }
    if (!res.ok) {
      console.error('API error', res.status, json);
      showToast(json.error || json.reason || `Error ${res.status}`, 'error');
      return null;
    }
    return json;
  } catch (err) {
    console.error('Network error:', err);
    showToast('Network error — is the backend running?', 'error');
    return null;
  }
}

async function adminLogin() {
  const reg_no = document.getElementById('admin-reg-no').value.trim();
  const password = document.getElementById('admin-password').value;
  const errEl = document.getElementById('login-error');
  errEl.style.display = 'none';

  const btn = document.getElementById('btn-login');
  btn.disabled = true;
  btn.textContent = 'Signing in…';

  const res = await fetch(`${API_BASE}/admin/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ reg_no, password }),
  }).catch(() => null);

  btn.disabled = false;
  btn.textContent = 'Login';

  if (!res || !res.ok) {
    let errMsg = 'Invalid admin credentials';
    if (res) {
        try {
            const errData = await res.json();
            if (errData.error) errMsg = errData.error;
        } catch(e) {}
    }
    errEl.textContent = errMsg;
    errEl.style.display = 'block';
    return;
  }
  const data = await res.json();
  setToken(data.token);
  if (data.admin) {
    sessionStorage.setItem(ADMIN_DATA_KEY, JSON.stringify(data.admin));
  }
  hideLoginModal();
  window.location.reload();
}

async function adminSignOut() {
  const token = getToken();
  if (token) {
    try {
      // Fire and forget logout to backend to release the global session lock
      await fetch(`${API_BASE}/admin/logout`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${token}`
        }
      });
    } catch (e) {
      console.error("Logout error", e);
    }
  }
  
  clearToken();
  if (window.location.pathname.endsWith('index.html') || window.location.pathname.endsWith('/admin/')) {
    window.location.reload();
  } else {
    window.location.href = 'index.html';
  }
}

function showLoginModal() {
  const m = document.getElementById('login-modal');
  if (m) m.style.display = 'flex';
}
function hideLoginModal() {
  const m = document.getElementById('login-modal');
  if (m) m.style.display = 'none';
}

// ── Utilities ─────────────────────────────────────────────
function escHtml(str) {
  const d = document.createElement('div');
  d.textContent = str;
  return d.innerHTML;
}

function formatDt(iso) {
  if (!iso) return '—';
  const cleanIso = iso.replace('+00:00Z', 'Z');
  const d = new Date(cleanIso);
  if (isNaN(d.getTime())) return 'Invalid Date';
  return d.toLocaleString('en-IN', {
    day: '2-digit', month: 'short', year: 'numeric',
    hour: '2-digit', minute: '2-digit', hour12: true,
  });
}

function showToast(msg, type = 'info') {
  const existing = document.querySelectorAll('.toast-notice');
  existing.forEach(t => t.remove());

  const toast = document.createElement('div');
  toast.className = `toast-notice toast-${type}`;

  let iconSvg = '';
  if (type === 'error') {
    iconSvg = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>';
  } else if (type === 'success') {
    iconSvg = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>';
  } else {
    iconSvg = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>';
  }

  toast.innerHTML = `${iconSvg}<span>${typeof escHtml === 'function' ? escHtml(msg) : msg}</span>`;
  document.body.appendChild(toast);
  setTimeout(() => {
    toast.style.opacity = '0';
    toast.style.transform = 'translateY(8px)';
    toast.style.transition = 'all 0.2s ease';
    setTimeout(() => toast.remove(), 250);
  }, 4000);
}

// ── Custom UI Modals (Unified Light & Dark Theme System) ─────────────────────
window.uiAlert = function(arg1, arg2) {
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
    const existing = document.getElementById('custom-alert-modal');
    if (existing) existing.remove();

    let iconSvg = '';
    let iconClass = 'ui-dialog-icon--info';
    let btnColor = 'var(--primary, #7c3aed)';

    if (type === 'error') {
      iconClass = 'ui-dialog-icon--error';
      btnColor = '#ef4444';
      iconSvg = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>';
    } else if (type === 'success') {
      iconClass = 'ui-dialog-icon--success';
      btnColor = '#10b981';
      iconSvg = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>';
    } else {
      iconClass = 'ui-dialog-icon--info';
      btnColor = 'var(--primary, #7c3aed)';
      iconSvg = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>';
    }

    const safeTitle = typeof escHtml === 'function' ? escHtml(title) : title;
    const safeMsg = typeof escHtml === 'function' ? escHtml(message) : message;

    const modalHtml = `
      <div id="custom-alert-modal" class="modal-overlay ui-dialog-overlay" style="display:flex; z-index: 99999;">
        <div class="modal-card ui-dialog-card">
          <div class="ui-dialog-icon ${iconClass}">${iconSvg}</div>
          ${safeTitle ? `<h3 class="ui-dialog-title">${safeTitle}</h3>` : ''}
          <p class="ui-dialog-msg">${safeMsg}</p>
          <button id="alert-ok-btn" class="ui-dialog-btn-ok" style="background:${btnColor};">OK</button>
        </div>
      </div>
    `;
    document.body.insertAdjacentHTML('beforeend', modalHtml);

    const cleanupAndResolve = () => {
      const modal = document.getElementById('custom-alert-modal');
      if (modal) modal.remove();
      resolve();
    };

    document.getElementById('alert-ok-btn').onclick = cleanupAndResolve;
    document.getElementById('custom-alert-modal').addEventListener('click', e => {
      if (e.target.id === 'custom-alert-modal') cleanupAndResolve();
    });
  });
};

window.uiConfirm = function(arg1, arg2) {
  let title = 'Please Confirm';
  let message = '';
  let isDanger = false;

  if (typeof arg2 === 'string') {
    title = arg1 || 'Please Confirm';
    message = arg2 || '';
  } else if (typeof arg2 === 'object' && arg2 !== null) {
    message = arg1 || '';
    isDanger = !!arg2.danger;
    title = arg2.title || (isDanger ? 'Confirm Action' : 'Please Confirm');
  } else {
    message = arg1 || '';
  }

  const btnColor = isDanger ? '#ef4444' : 'var(--primary, #7c3aed)';

  return new Promise(resolve => {
    const existing = document.getElementById('custom-confirm-modal');
    if (existing) existing.remove();

    const safeTitle = typeof escHtml === 'function' ? escHtml(title) : title;
    const safeMsg = typeof escHtml === 'function' ? escHtml(message) : message;

    const modalHtml = `
      <div id="custom-confirm-modal" class="modal-overlay ui-dialog-overlay" style="display:flex; z-index: 99999;">
        <div class="modal-card ui-dialog-card">
          <div class="ui-dialog-icon ${isDanger ? 'ui-dialog-icon--error' : 'ui-dialog-icon--warning'}">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <path d="M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"/>
              <line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/>
            </svg>
          </div>
          ${safeTitle ? `<h3 class="ui-dialog-title">${safeTitle}</h3>` : ''}
          <p class="ui-dialog-msg">${safeMsg}</p>
          <div style="display: flex; gap: 12px; margin-top: 4px;">
            <button id="confirm-cancel-btn" class="ui-dialog-btn-cancel">Cancel</button>
            <button id="confirm-ok-btn" class="ui-dialog-btn-ok" style="flex:1; background:${btnColor};">Confirm</button>
          </div>
        </div>
      </div>
    `;
    document.body.insertAdjacentHTML('beforeend', modalHtml);

    const cleanupAndResolve = (val) => {
      const modal = document.getElementById('custom-confirm-modal');
      if (modal) modal.remove();
      resolve(val);
    };

    document.getElementById('confirm-cancel-btn').onclick = () => cleanupAndResolve(false);
    document.getElementById('confirm-ok-btn').onclick = () => cleanupAndResolve(true);
    document.getElementById('custom-confirm-modal').addEventListener('click', e => {
      if (e.target.id === 'custom-confirm-modal') cleanupAndResolve(false);
    });
  });
};

window.uiPrompt = function(title, message = '', placeholder = '') {
  return new Promise(resolve => {
    const existing = document.getElementById('custom-prompt-modal');
    if (existing) existing.remove();

    const safeTitle = typeof escHtml === 'function' ? escHtml(title) : title;
    const safeMsg = typeof escHtml === 'function' ? escHtml(message) : message;
    const safePlaceholder = typeof escHtml === 'function' ? escHtml(placeholder) : placeholder;

    const modalHtml = `
      <div id="custom-prompt-modal" class="modal-overlay ui-dialog-overlay" style="display:flex; z-index: 99999;">
        <div class="modal-card ui-dialog-card" style="max-width: 420px; text-align: left;">
          <h3 class="ui-dialog-title" style="margin-bottom: 8px;">${safeTitle}</h3>
          <p class="ui-dialog-msg" style="margin-bottom: 16px;">${safeMsg}</p>
          <input type="text" id="prompt-input" class="form-control" placeholder="${safePlaceholder}" style="margin-bottom: 22px; width: 100%;" autocomplete="off" />
          <div style="display: flex; justify-content: flex-end; gap: 12px;">
            <button id="prompt-cancel-btn" class="btn-secondary">Cancel</button>
            <button id="prompt-ok-btn" class="btn-primary">OK</button>
          </div>
        </div>
      </div>
    `;
    document.body.insertAdjacentHTML('beforeend', modalHtml);
    
    const inputEl = document.getElementById('prompt-input');
    inputEl.focus();

    const cleanupAndResolve = (val) => {
      const modal = document.getElementById('custom-prompt-modal');
      if (modal) modal.remove();
      resolve(val);
    };

    document.getElementById('prompt-cancel-btn').onclick = () => cleanupAndResolve(null);
    document.getElementById('prompt-ok-btn').onclick = () => cleanupAndResolve(inputEl.value);
    
    inputEl.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') cleanupAndResolve(inputEl.value);
      if (e.key === 'Escape') cleanupAndResolve(null);
    });
  });
};
