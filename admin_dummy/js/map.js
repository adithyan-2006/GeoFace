// ============================================================
// GeoFace Admin Panel — Map Logic
// ============================================================

const COLLEGE_CENTER = [31.2536, 75.7037];

let map = null;
let currentConfig = {
  mode: 1,
  main_polygon: [],
  sub_polygons: [],
  checkpoints: []
};

// Layers
let mainPolygonLayer = null;
let bufferPolygonLayer = null;
let subPolygonLayers = [];
let checkpointLayers = [];
let attendanceLatestLayer;
let attendanceAllLayer;
let satelliteMapLayer = null;
let normalMapLayer = null;
let darkMapLayer = null;
let currentBaseLayer = 'satellite';
let currentScansFilter = 'latest';

// Editor state
let editMode = false;
let activeTool = 'main'; // 'main', 'sub', 'cp'
let draftPoints = [];
let draftLayer = null;
let draftMarkers = [];

// Event Checkpoints
let activeEventCheckpoints = [];
let isPlacingEventCp = false;
let eventCpCoords = null;
let eventCpMarker = null;
let eventCpMapLayers = [];

function escapeHtml(str) {
  if (!str) return '';
  return String(str).replace(/[&<>"']/g, m => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[m]);
}

async function initMap() {
  const darkBase = L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}', {
    attribution: 'Tiles &copy; Esri',
    maxZoom: 19
  });
  const darkRef = L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/{z}/{y}/{x}', {
    attribution: 'Tiles &copy; Esri',
    maxZoom: 19
  });
  darkMapLayer = L.layerGroup([darkBase, darkRef]);

  // Google Maps Roadmap (Zero watermark, high-speed, retina campus details)
  normalMapLayer = L.tileLayer('https://{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}', {
    attribution: '&copy; Google Maps',
    maxZoom: 20,
    subdomains: ['mt0', 'mt1', 'mt2', 'mt3']
  });

  // Google Maps Hybrid (High-resolution satellite + road/building labels)
  satelliteMapLayer = L.tileLayer('https://{s}.google.com/vt/lyrs=y&x={x}&y={y}&z={z}', {
    attribution: '&copy; Google Maps Satellite',
    maxZoom: 20,
    subdomains: ['mt0', 'mt1', 'mt2', 'mt3']
  });

  map = L.map('map', {
    center: COLLEGE_CENTER,
    zoom: 15,
    maxZoom: 20,
    layers: [satelliteMapLayer],
    zoomControl: false
  });

  // Force Leaflet to compute container dimensions immediately
  map.invalidateSize(true);
  setTimeout(() => { if (map) map.invalidateSize(true); }, 50);
  setTimeout(() => { if (map) map.invalidateSize(true); }, 250);
  setTimeout(() => { if (map) map.invalidateSize(true); }, 600);

  attendanceLatestLayer = L.layerGroup().addTo(map);
  attendanceAllLayer = L.layerGroup(); // Not added to map by default

  // Mouse coordinate and zoom tracking on Map HUD
  map.on('mousemove', function(e) {
    const coordsEl = document.getElementById('map-coords-display');
    if (coordsEl && e.latlng) {
      coordsEl.innerText = `${e.latlng.lat.toFixed(5)}° N, ${e.latlng.lng.toFixed(5)}° E`;
    }
  });

  map.on('zoomend', function() {
    const zoomEl = document.getElementById('map-zoom-display');
    if (zoomEl) {
      zoomEl.innerText = `${map.getZoom()}x`;
    }
  });

  map.on('click', onMapClick);

  await fetchGeofence();
  loadMapData();
  updateMapTelemetry();
}

window.switchBaseMap = function(type) {
  if (!map) return;
  if (type === 'satellite') {
    if (map.hasLayer(darkMapLayer)) map.removeLayer(darkMapLayer);
    if (map.hasLayer(normalMapLayer)) map.removeLayer(normalMapLayer);
    if (!map.hasLayer(satelliteMapLayer)) map.addLayer(satelliteMapLayer);
  } else if (type === 'dark') {
    if (map.hasLayer(satelliteMapLayer)) map.removeLayer(satelliteMapLayer);
    if (map.hasLayer(normalMapLayer)) map.removeLayer(normalMapLayer);
    if (!map.hasLayer(darkMapLayer)) map.addLayer(darkMapLayer);
  } else if (type === 'streets') {
    if (map.hasLayer(satelliteMapLayer)) map.removeLayer(satelliteMapLayer);
    if (map.hasLayer(darkMapLayer)) map.removeLayer(darkMapLayer);
    if (!map.hasLayer(normalMapLayer)) map.addLayer(normalMapLayer);
  }
  currentBaseLayer = type;
  document.getElementById('btn-layer-sat')?.classList.toggle('active', type === 'satellite');
  document.getElementById('btn-layer-dark')?.classList.toggle('active', type === 'dark');
  document.getElementById('btn-layer-osm')?.classList.toggle('active', type === 'streets');
};

window.onAdminThemeChanged = function(theme) {
  if (!map) return;
  if (theme === 'light') {
    if (currentBaseLayer === 'dark') {
      window.switchBaseMap('streets');
    }
  } else {
    if (currentBaseLayer === 'streets') {
      window.switchBaseMap('dark');
    }
  }
};

window.toggleLiveScansFilter = function() {
  if (!map) return;
  const label = document.getElementById('scan-filter-label');
  const dot = document.getElementById('scan-pulse-dot');
  
  if (currentScansFilter === 'latest') {
    currentScansFilter = 'all';
    if (map.hasLayer(attendanceLatestLayer)) map.removeLayer(attendanceLatestLayer);
    if (!map.hasLayer(attendanceAllLayer)) map.addLayer(attendanceAllLayer);
    if (label) label.innerText = 'Live Scans: All History';
    if (dot) {
      dot.style.background = '#8b5cf6';
      dot.style.boxShadow = '0 0 10px #8b5cf6';
      dot.style.display = 'inline-block';
    }
  } else if (currentScansFilter === 'all') {
    currentScansFilter = 'off';
    if (map.hasLayer(attendanceLatestLayer)) map.removeLayer(attendanceLatestLayer);
    if (map.hasLayer(attendanceAllLayer)) map.removeLayer(attendanceAllLayer);
    if (label) label.innerText = 'Live Scans: Hidden';
    if (dot) {
      dot.style.display = 'none';
    }
  } else {
    currentScansFilter = 'latest';
    if (map.hasLayer(attendanceAllLayer)) map.removeLayer(attendanceAllLayer);
    if (!map.hasLayer(attendanceLatestLayer)) map.addLayer(attendanceLatestLayer);
    if (label) label.innerText = 'Live Scans: Latest';
    if (dot) {
      dot.style.background = '#10b981';
      dot.style.boxShadow = '0 0 10px #10b981';
      dot.style.display = 'inline-block';
    }
  }
};

window.recenterCampus = function() {
  if (!map) return;
  if (mainPolygonLayer && mainPolygonLayer.getBounds) {
    const bounds = mainPolygonLayer.getBounds();
    if (bounds && bounds.isValid()) {
      map.fitBounds(bounds, { padding: [60, 60], maxZoom: 16 });
      return;
    }
  }
  map.flyTo(COLLEGE_CENTER, 15, { animate: true, duration: 1.0 });
};

window.zoomInMap = function() {
  if (map) map.zoomIn();
};

window.zoomOutMap = function() {
  if (map) map.zoomOut();
};

window.toggleCheckpointsDrawer = function(force) {
  const panel = document.getElementById('event-cp-panel');
  if (!panel) return;
  if (typeof force === 'boolean') {
    panel.style.display = force ? 'flex' : 'none';
  } else {
    panel.style.display = (panel.style.display === 'none' || !panel.style.display) ? 'flex' : 'none';
  }
};

function updateMapTelemetry() {
  const mainCoords = currentConfig.main_polygon || [];
  const statPerimeterStatus = document.getElementById('stat-perimeter-status');
  const statPerimeterVertices = document.getElementById('stat-perimeter-vertices');
  if (statPerimeterStatus && statPerimeterVertices) {
    if (mainCoords.length > 0) {
      statPerimeterStatus.innerText = 'Active (15m Buffer)';
      statPerimeterVertices.innerText = `${mainCoords.length} coordinates tracked`;
    } else {
      statPerimeterStatus.innerText = 'Unconfigured';
      statPerimeterVertices.innerText = '0 coordinates';
    }
  }

  const mode = currentConfig.mode || 1;
  const statPolicyMode = document.getElementById('stat-policy-mode');
  const statPolicyDesc = document.getElementById('stat-policy-desc');
  if (statPolicyMode && statPolicyDesc) {
    if (mode === 2) {
      statPolicyMode.innerText = 'Mode 2: Dept Isolated';
      statPolicyDesc.innerText = 'Block-restricted geofence';
    } else {
      statPolicyMode.innerText = 'Mode 1: Campus-Wide';
      statPolicyDesc.innerText = 'Strict perimeter verification';
    }
  }

  const subs = (currentConfig.sub_polygons || []).length;
  const statDeptCount = document.getElementById('stat-dept-count');
  const statDeptSub = document.getElementById('stat-dept-sub');
  if (statDeptCount && statDeptSub) {
    statDeptCount.innerText = `${subs} Configured`;
    statDeptSub.innerText = subs > 0 ? `${subs} partitioned department blocks` : 'No department blocks set';
  }

  const cpCount = (activeEventCheckpoints || []).length;
  const statCpCount = document.getElementById('stat-checkpoints-count');
  const statCpSub = document.getElementById('stat-checkpoints-sub');
  if (statCpCount && statCpSub) {
    statCpCount.innerText = `${cpCount} Active`;
    statCpSub.innerText = cpCount > 0 ? `${cpCount} real-time corridors live` : 'No active corridors';
  }

  const btnDrawerCount = document.getElementById('btn-drawer-count');
  if (btnDrawerCount) btnDrawerCount.innerText = cpCount;

  const eventCpBadgeNum = document.getElementById('event-cp-badge-num');
  if (eventCpBadgeNum) eventCpBadgeNum.innerText = cpCount;
}

async function fetchGeofence() {
  try {
    const res = await api('/admin/geofence');
    if (res && res.geofence_config) {
      currentConfig = res.geofence_config;
      drawAllGeofences();
    } else if (res && res.polygon) {
      currentConfig.main_polygon = res.polygon;
      drawAllGeofences();
    }
    updateMapTelemetry();
  } catch (e) {
    console.error("Failed to load geofence", e);
  }
}

function clearAllLayers() {
  if (mainPolygonLayer) map.removeLayer(mainPolygonLayer);
  if (bufferPolygonLayer) map.removeLayer(bufferPolygonLayer);
  subPolygonLayers.forEach(l => map.removeLayer(l));
  subPolygonLayers = [];
}

function drawAllGeofences() {
  clearAllLayers();

  const mode = currentConfig.mode || 1;

  // 1. Draw Main Polygon
  const mainCoords = currentConfig.main_polygon || [];
  if (mainCoords.length > 0) {
    mainPolygonLayer = L.polygon(mainCoords, {
      color: '#7c3aed',
      fillColor: '#7c3aed',
      fillOpacity: editMode || mode === 1 || mode === 2 ? 0.08 : 0.02,
      weight: 2
    }).addTo(map);

    // Draw buffer only if mode 1, or in edit mode
    if ((mode === 1 || editMode) && typeof turf !== 'undefined') {
      try {
        const turfCoords = mainCoords.map(p => [p[1], p[0]]);
        turfCoords.push(turfCoords[0]); 
        const turfPolygon = turf.polygon([turfCoords]);
        const buffered = turf.buffer(turfPolygon, 15, { units: 'meters' });
        const bufferCoords = buffered.geometry.coordinates[0].map(p => [p[1], p[0]]);
        bufferPolygonLayer = L.polygon(bufferCoords, {
          color: '#8b5cf6',
          fillColor: '#8b5cf6',
          fillOpacity: 0.1,
          weight: 1,
          dashArray: '5, 5'
        }).addTo(map);
      } catch (e) {
        console.error('Turf buffer error:', e);
      }
    }
  }

  // 2. Draw Sub Polygons
  if ((mode === 2 || editMode) && currentConfig.sub_polygons) {
    currentConfig.sub_polygons.forEach((sp, idx) => {
      if (!sp.polygon || sp.polygon.length < 3) return;
      // Draw main layer
      const layer = L.polygon(sp.polygon, {
        color: sp.color || '#ef4444',
        fillColor: '#000000',
        fillOpacity: 0.35,
        weight: 1.5,
        dashArray: '4, 4',
        lineJoin: 'round'
      }).addTo(map);
      
      const depts = Array.isArray(sp.departments) ? sp.departments.join(', ') : sp.departments;
      let popupContent = `<div style="font-size: 14px; margin-bottom: 8px;"><strong>${depts} Block</strong></div>`;
      if (editMode) {
        popupContent += `<div style="display:flex; gap: 8px; margin-top:8px;">
          <button class="btn-primary" style="flex:1; padding:6px;" onclick="editSubPolygon(${idx})">Edit</button>
          <button class="btn-secondary" style="flex:1; color:#ff4d4d; border-color:#ff4d4d; padding:6px;" onclick="deleteSubPolygon(${idx})">Delete</button>
        </div>`;
      }
      layer.bindPopup(popupContent);
      subPolygonLayers.push(layer);
    });
  }

  // Auto-center bounds on first load
  if (!window._mapCenteredOnCampus && mainPolygonLayer && !editMode) {
    try {
      const bounds = mainPolygonLayer.getBounds();
      if (bounds && bounds.isValid()) {
        map.fitBounds(bounds, { padding: [60, 60], maxZoom: 16 });
        window._mapCenteredOnCampus = true;
      }
    } catch (e) {
      console.warn("Could not auto-fit bounds", e);
    }
  }

  updateMapTelemetry();
}

window.deleteSubPolygon = async function(idx) {
  if (await uiConfirm("Delete Block?", "Are you sure you want to delete this department block?")) {
    currentConfig.sub_polygons.splice(idx, 1);
    drawAllGeofences();
  }
};




// ── EDITOR CONTROLS ──

function toggleManualPanel(show) {
  if (show) {
    document.getElementById('manual-coord-panel').style.display = 'block';
    document.getElementById('btn-show-manual').style.display = 'none';
  } else {
    document.getElementById('manual-coord-panel').style.display = 'none';
    document.getElementById('btn-show-manual').style.display = 'flex';
  }
}

function toggleEditMode() {
  editMode = true;
  activeTool = 'main';
  
  // Set draft points to current main polygon so user can edit it
  draftPoints = currentConfig.main_polygon ? [...currentConfig.main_polygon] : [];

  const btnEdit = document.getElementById('btn-edit-geofence');
  if (btnEdit) btnEdit.style.display = 'none';

  const editorHud = document.getElementById('editor-hud-bar');
  if (editorHud) editorHud.style.display = 'flex';

  const editorTools = document.getElementById('editor-tools');
  if (editorTools) editorTools.style.display = 'flex';

  const btnSave = document.getElementById('btn-save-geofence');
  if (btnSave) btnSave.style.display = 'inline-flex';

  const btnCancel = document.getElementById('btn-cancel-edit');
  if (btnCancel) btnCancel.style.display = 'inline-flex';

  const btnClear = document.getElementById('btn-clear-geofence');
  if (btnClear) btnClear.style.display = 'inline-flex';
  
  // Default hide manual panel
  toggleManualPanel(false);

  // We temporarily remove the main polygon since it is now in the draftLayer
  if (mainPolygonLayer) map.removeLayer(mainPolygonLayer);
  if (bufferPolygonLayer) map.removeLayer(bufferPolygonLayer);

  updateToolUI();
  drawAllGeofences(); // will redraw sub & cp with delete buttons
  redrawDraft();
}

function cancelEditMode() {
  editMode = false;
  clearDraft();

  const btnEdit = document.getElementById('btn-edit-geofence');
  if (btnEdit) btnEdit.style.display = 'inline-flex';

  const editorHud = document.getElementById('editor-hud-bar');
  if (editorHud) editorHud.style.display = 'none';

  const editorTools = document.getElementById('editor-tools');
  if (editorTools) editorTools.style.display = 'none';

  const btnSave = document.getElementById('btn-save-geofence');
  if (btnSave) btnSave.style.display = 'none';

  const btnCancel = document.getElementById('btn-cancel-edit');
  if (btnCancel) btnCancel.style.display = 'none';

  const btnClear = document.getElementById('btn-clear-geofence');
  if (btnClear) btnClear.style.display = 'none';

  const manualPanel = document.getElementById('manual-coord-panel');
  if (manualPanel) manualPanel.style.display = 'none';

  // Restore main polygon visually
  drawAllGeofences();
}

window.setEditorTool = function(tool) {
  // If we were on Main, save the draft back to config before switching
  if (activeTool === 'main') {
    currentConfig.main_polygon = [...draftPoints];
  }
  
  activeTool = tool;
  
  // Clear draft
  draftPoints = [];
  const btnSave = document.getElementById('btn-save-geofence');
  if (activeTool === 'main') {
    draftPoints = [...(currentConfig.main_polygon || [])];
    if (btnSave) btnSave.innerText = "Save Polygon";
  } else if (activeTool === 'sub') {
    if (btnSave) btnSave.innerText = "Finish Sub-Polygon";
  }
  
  updateToolUI();
  drawAllGeofences();
  if (activeTool === 'main') {
    if (mainPolygonLayer) map.removeLayer(mainPolygonLayer);
    if (bufferPolygonLayer) map.removeLayer(bufferPolygonLayer);
  }
  redrawDraft();
};

function updateToolUI() {
  ['main', 'sub'].forEach(t => {
    const btn = document.getElementById(`tool-${t}`);
    if (btn) {
      if (activeTool === t) {
        btn.classList.add('active');
      } else {
        btn.classList.remove('active');
      }
    }
  });
}

function clearDraft() {
  if (draftLayer) map.removeLayer(draftLayer);
  draftMarkers.forEach(m => map.removeLayer(m));
  draftMarkers = [];
  const ptsCountEl = document.getElementById('editor-points-counter');
  if (ptsCountEl) ptsCountEl.innerText = '0 Vertices';
}

function clearGeofence() {
  draftPoints = [];
  redrawDraft();
}

function onMapClick(e) {
  if (isPlacingEventCp) {
    eventCpCoords = [e.latlng.lat, e.latlng.lng];
    if (eventCpMarker) map.removeLayer(eventCpMarker);
    eventCpMarker = L.circleMarker(eventCpCoords, { radius: 6, color: '#10b981', fillColor: '#fff', fillOpacity: 1 }).addTo(map);
    document.getElementById('checkpoint-modal').style.display = 'flex';
    return;
  }

  if (!editMode) return;
  
  draftPoints.push([e.latlng.lat, e.latlng.lng]);
  redrawDraft();
}

function addManualPoint() {
  if (!editMode) return;
  
  const latInput = document.getElementById('manual-lat');
  const lngInput = document.getElementById('manual-lng');
  const lat = parseFloat(latInput.value);
  const lng = parseFloat(lngInput.value);

  if (isNaN(lat) || isNaN(lng)) {
    uiAlert("Error", "Please enter valid numeric latitude and longitude values.");
    return;
  }

  draftPoints.push([lat, lng]);
  
  redrawDraft();
  map.setView([lat, lng], map.getZoom());
  latInput.value = '';
  lngInput.value = '';
}

function redrawDraft() {
  clearDraft();

  const ptsCountEl = document.getElementById('editor-points-counter');
  if (ptsCountEl) {
    ptsCountEl.innerText = `${draftPoints.length} ${draftPoints.length === 1 ? 'Vertex' : 'Vertices'}`;
  }

  if (draftPoints.length > 0) {
    // Polygon drawing (Main or Sub)
    let drawColor = activeTool === 'main' ? '#c084fc' : '#ec4899';
    
    if (draftPoints.length >= 3) {
      draftLayer = L.polygon(draftPoints, { color: drawColor, weight: 2.5, fillOpacity: 0.25, dashArray: '6, 6' }).addTo(map);
    } else {
      draftLayer = L.polyline(draftPoints, { color: drawColor, weight: 2.5, dashArray: '6, 6' }).addTo(map);
    }

    draftPoints.forEach((p, idx) => {
      const marker = L.circleMarker(p, { radius: 6, color: drawColor, fillColor: '#ffffff', fillOpacity: 1, weight: 2 }).addTo(map);
      marker.on('click', (e) => {
        L.DomEvent.stopPropagation(e);
        draftPoints.splice(idx, 1);
        redrawDraft();
      });
      draftMarkers.push(marker);
    });
  }
}

// ── SAVING ──

async function saveGeofence() {
  if (activeTool === 'sub') {
    if (draftPoints.length > 0) {
      if (draftPoints.length < 3) {
        uiAlert("Error", "Draw at least 3 points for a department block.");
        return;
      }
        // Clear previous selection for new sub-polygon
        window.editingSubPolygonIndex = null;
        document.querySelectorAll('input[name="sub-dept-checkbox"]').forEach(cb => cb.checked = false);
        const firstCb = document.querySelector('input[name="sub-dept-checkbox"]');
        if (firstCb) firstCb.dispatchEvent(new Event('change', { bubbles: true }));
        
        document.getElementById('sub-polygon-modal').style.display = 'flex';
        return;
    }
  }
  
  // Main Geofence Save All
  if (activeTool === 'main') {
    currentConfig.main_polygon = [...draftPoints];
  }
  
  try {
    const payload = { geofence_config: currentConfig };
    const res = await api('/admin/geofence', 'PUT', payload);
    if (res && res.geofence_config) {
      currentConfig = res.geofence_config;
      await uiAlert("Success", "Geofence settings saved successfully!");
      cancelEditMode();
    } else {
      await uiAlert("Error", "Failed to save geofence.");
    }
  } catch (e) {
    console.error(e);
    await uiAlert("Error", "Error saving geofence.");
  }
}

// ── SUB-POLYGON MODAL ──
window.editingSubPolygonIndex = null;

window.editSubPolygon = function(idx) {
  const poly = currentConfig.sub_polygons[idx];
  window.editingSubPolygonIndex = idx;
  
  // Setup Color
  const color = poly.color || '#ff4d4d';
  document.getElementById('sub-color').value = color;
  const swatches = document.querySelectorAll('.color-swatch');
  swatches.forEach(s => s.classList.remove('selected'));
  let found = false;
  swatches.forEach(s => {
    if (s.dataset.color.toLowerCase() === color.toLowerCase()) {
      s.classList.add('selected');
      found = true;
    }
  });
  if(!found && swatches.length > 0) swatches[0].classList.add('selected');
  
  // Uncheck all depts
  document.querySelectorAll('input[name="sub-dept-checkbox"]').forEach(cb => cb.checked = false);
  
  // Check assigned depts
  if (poly.departments) {
    poly.departments.forEach(dept => {
      const cb = document.querySelector(`input[name="sub-dept-checkbox"][value="${dept}"]`);
      if (cb) cb.checked = true;
    });
  }
  
  // Update uiverse-select text (trigger custom change)
  const firstCb = document.querySelector('input[name="sub-dept-checkbox"]');
  if (firstCb) firstCb.dispatchEvent(new Event('change', { bubbles: true }));

  document.getElementById('sub-polygon-modal').style.display = 'flex';
};

window.commitSubPolygon = async function() {
  const deptCheckboxes = document.querySelectorAll('input[name="sub-dept-checkbox"]:checked');
  const depts = Array.from(deptCheckboxes).map(cb => cb.value.trim()).filter(val => val);
  const color = document.getElementById('sub-color').value;
  
  if (depts.length === 0) {
    await uiAlert("Error", "Please select at least one department.");
    return;
  }
  
  if (!currentConfig.sub_polygons) currentConfig.sub_polygons = [];
  
  if (window.editingSubPolygonIndex !== null && window.editingSubPolygonIndex !== undefined) {
    currentConfig.sub_polygons[window.editingSubPolygonIndex].departments = depts;
    currentConfig.sub_polygons[window.editingSubPolygonIndex].color = color;
    window.editingSubPolygonIndex = null;
  } else {
    currentConfig.sub_polygons.push({
      id: 'sub_' + Date.now(),
      departments: depts,
      polygon: [...draftPoints],
      color: color
    });
  }
  
  document.getElementById('sub-polygon-modal').style.display = 'none';
  draftPoints = [];
  redrawDraft();
  drawAllGeofences();
  
  saveFullConfigToBackend();
};

window.cancelSubPolygon = function() {
  document.getElementById('sub-polygon-modal').style.display = 'none';
  window.editingSubPolygonIndex = null;
};

// ── CHECKPOINT MODAL ──
window.commitCheckpoint = async function() {
  const radius = parseFloat(document.getElementById('cp-radius').value);
  if (isNaN(radius) || radius < 5) {
    await uiAlert("Error", "Invalid radius. Minimum is 5 meters.");
    return;
  }
  
  if (!currentConfig.checkpoints) currentConfig.checkpoints = [];
  
  currentConfig.checkpoints.push({
    id: 'cp_' + Date.now(),
    lat: draftPoints[0][0],
    lng: draftPoints[0][1],
    radius: radius
  });
  
  document.getElementById('checkpoint-modal').style.display = 'none';
  draftPoints = [];
  redrawDraft();
  drawAllGeofences();
  
  saveFullConfigToBackend();
};

window.cancelCheckpoint = function() {
  document.getElementById('checkpoint-modal').style.display = 'none';
};

async function saveFullConfigToBackend() {
  try {
    const payload = { geofence_config: currentConfig };
    console.log("PAYLOAD:", JSON.stringify(payload));
    const res = await api('/admin/geofence', 'PUT', payload);
    if (res && res.geofence_config) {
      currentConfig = res.geofence_config;

      // uiAlert("Success", "Added successfully!");
      // Switch back to main tool automatically
      setEditorTool('main');
    }
  } catch (e) {
    console.error(e);
  }
}

// -- ATTENDANCE PLOTTING --

async function loadMapData() {
  const data = await api('/admin/attendance?per_page=1000');
  if (!data) return;

  const urlParams = new URLSearchParams(window.location.search);
  const focusId = urlParams.get('focus');
  let focusedLog = null;
  let focusedMarker = null;

  if (attendanceLatestLayer) attendanceLatestLayer.clearLayers();
  if (attendanceAllLayer) attendanceAllLayer.clearLayers();

  const latestLogs = {};

  data.logs.forEach(log => {
    if (!log.latitude || !log.longitude) return;
    if (log.reason && log.reason.includes('Demo Mode')) return;

    if (focusId && log.id == focusId) {
      focusedLog = log;
      return; 
    }

    // Compute consistent jitter once per log so pins don't jump when toggling layers
    if (!log.jitterLat) {
      log.jitterLat = parseFloat(log.latitude) + (Math.random() - 0.5) * 0.0001;
      log.jitterLng = parseFloat(log.longitude) + (Math.random() - 0.5) * 0.0001;
    }

    // Always track the absolute latest for the "Latest" layer
    if (!latestLogs[log.teacher_id]) {
      latestLogs[log.teacher_id] = log;
    } else {
      if (new Date(log.timestamp) > new Date(latestLogs[log.teacher_id].timestamp)) {
        latestLogs[log.teacher_id] = log;
      }
    }

    // Helper to generate a marker
    function createAttendanceIcon(isCheckOut, isSuccess) {
      if (isSuccess) {
        const bg = isCheckOut ? 'linear-gradient(135deg, #a855f7, #7c3aed)' : 'linear-gradient(135deg, #10b981, #059669)';
        const shadow = isCheckOut ? '0 3px 10px rgba(0,0,0,0.6), 0 0 14px rgba(168,85,247,0.85)' : '0 3px 10px rgba(0,0,0,0.6), 0 0 14px rgba(16,185,129,0.85)';
        const markerClass = isCheckOut ? 'premium-marker-checkout' : 'premium-marker-checkin';
        return L.divIcon({
          className: 'custom-div-icon',
          html: `<div class="premium-marker ${markerClass}" style="width:26px; height:26px; border-radius:50%; background:${bg}; border:2px solid #ffffff; box-shadow:${shadow}; display:flex; align-items:center; justify-content:center; box-sizing:border-box;"><span class="marker-icon-inner" style="color:#ffffff; display:flex; align-items:center; justify-content:center;"><svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg></span></div>`,
          iconSize: [26, 26],
          iconAnchor: [13, 13]
        });
      } else {
        return L.divIcon({
          className: 'custom-div-icon',
          html: `<div class="premium-marker premium-marker-failure" style="width:26px; height:26px; border-radius:50%; background:linear-gradient(135deg, #f43f5e, #dc2626); border:2px solid #ffffff; box-shadow:0 3px 10px rgba(0,0,0,0.6), 0 0 14px rgba(244,63,94,0.9); display:flex; align-items:center; justify-content:center; box-sizing:border-box;"><span class="marker-icon-inner" style="color:#ffffff; display:flex; align-items:center; justify-content:center;"><svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></span></div>`,
          iconSize: [26, 26],
          iconAnchor: [13, 13]
        });
      }
    }

    const createMarker = (isLatest) => {
      const isCheckOut = log.action_type === 'check_out';
      const actionText = isCheckOut ? 'Check Out' : 'Check In';
      const bgColor = isCheckOut ? '#8b5cf6' : '#10b981';
      const layerToUse = isLatest ? attendanceLatestLayer : attendanceAllLayer;
      const isSuccess = (log.status === 'success' || log.status === 'CHECK-IN SUCCESS' || log.status === 'CHECK-OUT SUCCESS');

      if (isSuccess) {
        const icon = createAttendanceIcon(isCheckOut, true);
        L.marker([log.jitterLat, log.jitterLng], { icon: icon }).addTo(layerToUse)
          .bindPopup(`<strong>${log.teacher_name}</strong><br><span class="badge" style="background-color:${bgColor}; color:white; padding:2px 6px;border-radius:4px">${actionText}</span><br>Time: ${formatDt(log.timestamp)}`);
      } else {
        const icon = createAttendanceIcon(isCheckOut, false);
        L.marker([log.jitterLat, log.jitterLng], { icon: icon }).addTo(layerToUse)
          .bindPopup(`<strong>${log.teacher_name}</strong><br><span class="badge badge--failure" style="background-color:#ef4444; color:white; padding:2px 6px;border-radius:4px">Failed</span><br>Reason: ${log.reason}<br>Time: ${formatDt(log.timestamp)}`);
      }
    };

    // Add ALL valid logs to the 'All' layer
    createMarker(false);
  });

  // Add only the latest logs to the 'Latest' layer
  Object.values(latestLogs).forEach(log => {
    const isCheckOut = log.action_type === 'check_out';
    const actionText = isCheckOut ? 'Check Out' : 'Check In';
    const bgColor = isCheckOut ? '#8b5cf6' : '#10b981';
    const isSuccess = (log.status === 'success' || log.status === 'CHECK-IN SUCCESS' || log.status === 'CHECK-OUT SUCCESS');

    if (isSuccess) {
      const bg = isCheckOut ? 'linear-gradient(135deg, #a855f7, #7c3aed)' : 'linear-gradient(135deg, #10b981, #059669)';
      const shadow = isCheckOut ? '0 3px 10px rgba(0,0,0,0.6), 0 0 14px rgba(168,85,247,0.85)' : '0 3px 10px rgba(0,0,0,0.6), 0 0 14px rgba(16,185,129,0.85)';
      const markerClass = isCheckOut ? 'premium-marker-checkout' : 'premium-marker-checkin';
      const successIcon = L.divIcon({
        className: 'custom-div-icon',
        html: `<div class="premium-marker ${markerClass}" style="width:26px; height:26px; border-radius:50%; background:${bg}; border:2px solid #ffffff; box-shadow:${shadow}; display:flex; align-items:center; justify-content:center; box-sizing:border-box;"><span class="marker-icon-inner" style="color:#ffffff; display:flex; align-items:center; justify-content:center;"><svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg></span></div>`,
        iconSize: [26, 26],
        iconAnchor: [13, 13]
      });
      L.marker([log.jitterLat, log.jitterLng], { icon: successIcon }).addTo(attendanceLatestLayer)
        .bindPopup(`<strong>${log.teacher_name}</strong><br><span class="badge" style="background-color:${bgColor}; color:white; padding:2px 6px;border-radius:4px">${actionText}</span><br>Time: ${formatDt(log.timestamp)}`);
    } else {
      const failureIcon = L.divIcon({
        className: 'custom-div-icon',
        html: `<div class="premium-marker premium-marker-failure" style="width:26px; height:26px; border-radius:50%; background:linear-gradient(135deg, #f43f5e, #dc2626); border:2px solid #ffffff; box-shadow:0 3px 10px rgba(0,0,0,0.6), 0 0 14px rgba(244,63,94,0.9); display:flex; align-items:center; justify-content:center; box-sizing:border-box;"><span class="marker-icon-inner" style="color:#ffffff; display:flex; align-items:center; justify-content:center;"><svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></span></div>`,
        iconSize: [26, 26],
        iconAnchor: [13, 13]
      });
      L.marker([log.jitterLat, log.jitterLng], { icon: failureIcon }).addTo(attendanceLatestLayer)
        .bindPopup(`<strong>${log.teacher_name}</strong><br><span class="badge badge--failure" style="background-color:#ef4444; color:white; padding:2px 6px;border-radius:4px">Failed</span><br>Reason: ${log.reason}<br>Time: ${formatDt(log.timestamp)}`);
    }
  });

  if (focusedLog) {
    const focusColor = '#9c27b0';
    const focusIcon = L.divIcon({
      className: 'custom-div-icon',
      html: `<div class="premium-marker" style="background-color: ${focusColor}; box-shadow: 0 0 10px ${focusColor}; border: 3px solid #121212;"><div class="marker-icon-inner" style="color:white; display:flex; align-items:center; justify-content:center;"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"></circle><circle cx="12" cy="12" r="3"></circle></svg></div></div>`,
      iconSize: [28, 28],
      iconAnchor: [14, 14]
    });
    focusedMarker = L.marker([focusedLog.latitude, focusedLog.longitude], { icon: focusIcon, zIndexOffset: 1000 }).addTo(map)
      .bindPopup(`<strong>${focusedLog.teacher_name}</strong><br><span class="badge badge--${focusedLog.status}" style="padding:2px 6px;border-radius:4px">${focusedLog.status.toUpperCase()}</span><br>Reason: ${focusedLog.reason}<br>Time: ${formatDt(focusedLog.timestamp)}`);

    map.setView([focusedLog.latitude, focusedLog.longitude], 18);
    focusedMarker.openPopup();
  }
}

initApp('map', initMap);
window.selectColor = function(el) {
  document.querySelectorAll('.color-swatch').forEach(s => s.classList.remove('selected'));
  el.classList.add('selected');
  document.getElementById('sub-color').value = el.dataset.color;
};

// ── EVENT CHECKPOINTS (New Standalone System) ──

window.startPlacingEventCp = function() {
  if (editMode) cancelEditMode();
  isPlacingEventCp = true;
  uiAlert('Click anywhere on the map to place the event checkpoint.', { type: 'info' });
};

window.cancelEventCheckpoint = function() {
  isPlacingEventCp = false;
  eventCpCoords = null;
  if (eventCpMarker) {
    map.removeLayer(eventCpMarker);
    eventCpMarker = null;
  }
  document.getElementById('checkpoint-modal').style.display = 'none';
};

window.submitEventCheckpoint = async function() {
  const name = document.getElementById('cp-name').value.trim();
  const radius = parseFloat(document.getElementById('cp-radius').value);
  const duration = parseFloat(document.getElementById('cp-duration').value);
  
  if (!name || isNaN(radius) || isNaN(duration)) {
    uiAlert('Please fill all required fields correctly.', { type: 'error' });
    return;
  }
  
  const typeRadio = document.querySelector('input[name="cp-restriction-type"]:checked');
  const restrictionType = typeRadio ? typeRadio.value : 'none';
  
  let departments = [];
  if (restrictionType === 'department') {
    const deptCheckboxes = document.querySelectorAll('input[name="cp-dept-value"]:checked');
    deptCheckboxes.forEach(cb => departments.push(cb.value));
    if (departments.length === 0) {
      uiAlert('Please select at least one department.', { type: 'error' });
      return;
    }
  }
  
  let facultyRegNos = [];
  if (restrictionType === 'faculty') {
    const rawVal = document.getElementById('cp-teacher-value').value;
    facultyRegNos = rawVal ? rawVal.split(',').map(s => s.trim()) : [];
  }
  
  // Calculate expiry
  const startsAt = new Date();
  const expiresAt = new Date(startsAt.getTime() + duration * 60 * 60 * 1000);
  
  const payload = {
    name: name,
    lat: eventCpCoords[0],
    lng: eventCpCoords[1],
    radius: radius,
    restriction_type: restrictionType === 'none' ? 'all' : restrictionType,
    departments: departments,
    faculty_reg_nos: facultyRegNos,
    is_compulsory: document.getElementById('cp-compulsory').checked,
    starts_at: startsAt.toISOString(),
    expires_at: expiresAt.toISOString()
  };
  
  try {
    const res = await api('/admin/checkpoints', 'POST', payload);
    if (!res) return; // API function already showed an error toast
    
    if (res.status === 'success') {
      uiAlert('Event Checkpoint Created!', { type: 'success' });
      cancelEventCheckpoint();
      loadEventCheckpoints();
    } else {
      uiAlert(res.reason || 'Failed to create', { type: 'error' });
    }
  } catch (e) {
    uiAlert('Server error while creating checkpoint', { type: 'error' });
  }
};

window.loadEventCheckpoints = async function() {
  try {
    const res = await api('/admin/checkpoints');
    if (res && res.checkpoints) {
      activeEventCheckpoints = res.checkpoints;
      renderEventCheckpoints();
    }
  } catch (e) {
    console.error('Failed to load event checkpoints');
  }
};

window.deleteEventCheckpoint = async function(id) {
  if (!(await uiConfirm('Delete Checkpoint', 'Are you sure you want to delete this event checkpoint?'))) return;
  try {
    const res = await api('/admin/checkpoints/' + id, 'DELETE');
    if (res.status === 'success') {
      loadEventCheckpoints();
    } else {
      uiAlert('Failed to delete', { type: 'error' });
    }
  } catch (e) {
    uiAlert('Failed to delete', { type: 'error' });
  }
};

function renderEventCheckpoints() {
  const listEl = document.getElementById('event-cp-list');
  if (!listEl) return;
  listEl.innerHTML = '';
  
  // Clear map layers
  eventCpMapLayers.forEach(l => map.removeLayer(l));
  eventCpMapLayers = [];
  
  updateMapTelemetry();

  if (activeEventCheckpoints.length === 0) {
    listEl.innerHTML = '<div style="color:var(--text-dim); font-size:12px; text-align:center; padding: 24px 0;">No active checkpoints</div>';
    return;
  }
  
  activeEventCheckpoints.forEach((cp, idx) => {
    // 1. Add to sidebar list
    const card = document.createElement('div');
    card.className = 'event-cp-item-card';

    const topRow = document.createElement('div');
    topRow.className = 'event-cp-item-top';
    topRow.innerHTML = `
      <div class="event-cp-item-name">
        <span class="event-cp-idx-pill">${idx + 1}</span>
        <span>${escapeHtml(cp.name)}</span>
      </div>
      <button class="event-cp-delete-btn" onclick="deleteEventCheckpoint('${cp.id}')" title="Delete checkpoint">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 6h18m-2 0v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg>
      </button>
    `;

    const chipsRow = document.createElement('div');
    chipsRow.className = 'event-cp-chips-row';

    // Radius chip
    chipsRow.innerHTML += `<span class="event-chip event-chip-radius"><svg width="10" height="10" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="3"/></svg> ${cp.radius}m</span>`;

    // Expiry chip
    const expiry = new Date(cp.expires_at).toLocaleString('en-US', {month: 'short', day: 'numeric', hour: 'numeric', minute:'2-digit', hour12: true});
    chipsRow.innerHTML += `<span class="event-chip event-chip-expiry"><svg width="10" height="10" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg> ${expiry}</span>`;

    // Compulsory / Optional chip
    if (cp.is_compulsory) {
      chipsRow.innerHTML += `<span class="event-chip event-chip-compulsory">Compulsory</span>`;
    } else {
      chipsRow.innerHTML += `<span class="event-chip event-chip-optional">Optional</span>`;
    }

    // Target restriction
    let restrText = 'All Faculty';
    if (cp.restriction_type === 'department') restrText = 'Dept: ' + (cp.departments?.join(', ') || 'None');
    if (cp.restriction_type === 'faculty') restrText = 'Faculty: ' + (cp.faculty_reg_nos?.join(', ') || 'None');
    chipsRow.innerHTML += `<span class="event-chip event-chip-optional" title="${escapeHtml(restrText)}"><svg width="10" height="10" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/></svg> ${escapeHtml(restrText)}</span>`;

    card.appendChild(topRow);
    card.appendChild(chipsRow);
    listEl.appendChild(card);
    
    // 2. Add to Map
    const circle = L.circle([cp.lat, cp.lng], { color: '#7c3aed', fillColor: '#7c3aed', fillOpacity: 0.25, radius: cp.radius, dashArray: '6, 6', weight: 2 }).addTo(map);
    
    const pinIcon = L.divIcon({
      className: 'custom-pin-icon',
      html: `<svg viewBox="0 0 384 512" style="width:28px; height:36px; filter:drop-shadow(0 6px 10px rgba(0,0,0,0.6));">
        <path fill="#7c3aed" d="M384 192c0 87.4-117 243-168.3 307.2c-12.3 15.3-35.1 15.3-47.4 0C117 435 0 279.4 0 192C0 86 86 0 192 0S384 86 384 192z"></path>
        <circle cx="192" cy="192" r="75" fill="#ffffff"></circle>
        <text x="192" y="235" font-size="130" font-family="sans-serif" font-weight="bold" fill="#7c3aed" text-anchor="middle">${idx + 1}</text>
      </svg>`,
      iconSize: [28, 36],
      iconAnchor: [14, 36]
    });
    
    const marker = L.marker([cp.lat, cp.lng], { icon: pinIcon }).addTo(map);
    marker.bindPopup(`<strong style="font-size:14px; color:#c084fc;">${escapeHtml(cp.name)}</strong><br><span style="font-size:12px; color:#94a3b8;">Radius: ${cp.radius}m | Active Corridors</span>`);
    eventCpMapLayers.push(circle, marker);
  });
}

// Automatically load them on startup
document.addEventListener("DOMContentLoaded", () => {
  setTimeout(loadEventCheckpoints, 1000); // Give auth a second to initialize
});


// ── FACULTY AUTOCOMPLETE FOR EVENT CHECKPOINTS ──
let selectedFacultyPills = [];

window.handleTeacherInput = async function(val) {
  const dropdown = document.getElementById('cp-teacher-dropdown');
  if (val.length < 2) {
    dropdown.style.display = 'none';
    return;
  }
  
  try {
    const res = await api('/admin/teachers?search=' + encodeURIComponent(val) + '&per_page=10');
    if (!res || !res.teachers || res.teachers.length === 0) {
      dropdown.innerHTML = '<div style="padding:8px 12px; color:var(--text-muted); font-size:13px;">No faculty found</div>';
      dropdown.style.display = 'block';
      return;
    }
    
    dropdown.innerHTML = '';
    res.teachers.forEach(t => {
      // Don't show if already selected
      if (selectedFacultyPills.find(p => p.reg_no === t.reg_no)) return;
      
      const item = document.createElement('div');
      item.className = 'multi-select-item';
      item.style.cssText = 'padding:8px 12px; cursor:pointer; font-size:13px; color:var(--text); border-bottom:1px solid rgba(255,255,255,0.05);';
      item.innerHTML = `<strong>${t.reg_no}</strong> - ${t.full_name}`;
      item.onclick = () => addTeacherPill(t.reg_no, t.full_name);
      
      item.onmouseenter = () => item.style.background = 'rgba(255,255,255,0.1)';
      item.onmouseleave = () => item.style.background = 'transparent';
      
      dropdown.appendChild(item);
    });
    
    dropdown.style.display = dropdown.children.length > 0 ? 'block' : 'none';
  } catch (e) {
    console.error('Search failed', e);
  }
};

window.addTeacherPill = function(regNo, name) {
  if (!selectedFacultyPills.find(p => p.reg_no === regNo)) {
    selectedFacultyPills.push({reg_no: regNo, name: name});
  }
  document.getElementById('cp-teacher-input').value = '';
  document.getElementById('cp-teacher-dropdown').style.display = 'none';
  renderTeacherPills();
};

window.removeTeacherPill = function(regNo) {
  selectedFacultyPills = selectedFacultyPills.filter(p => p.reg_no !== regNo);
  renderTeacherPills();
};

function renderTeacherPills() {
  const container = document.getElementById('cp-teacher-pills');
  container.innerHTML = '';
  
  selectedFacultyPills.forEach(p => {
    const pill = document.createElement('div');
    pill.style.cssText = 'background:rgba(124, 58, 237, 0.2); color:#c084fc; border:1px solid rgba(124, 58, 237, 0.4); border-radius:16px; padding:2px 8px; font-size:12px; display:flex; align-items:center; gap:6px;';
    pill.innerHTML = `
      <span>${p.reg_no}</span>
      <button style="background:none;border:none;color:#c084fc;cursor:pointer;padding:0;font-size:14px;line-height:1;" onclick="removeTeacherPill('${p.reg_no}')">&times;</button>
    `;
    container.appendChild(pill);
  });
  
  document.getElementById('cp-teacher-value').value = selectedFacultyPills.map(p => p.reg_no).join(',');
}

// Reset pills when opening modal
const originalStartPlacing = window.startPlacingEventCp;
window.startPlacingEventCp = function() {
  selectedFacultyPills = [];
  renderTeacherPills();
  document.getElementById('cp-teacher-input').value = '';
  document.getElementById('cp-teacher-dropdown').style.display = 'none';
  if(originalStartPlacing) originalStartPlacing();
};
