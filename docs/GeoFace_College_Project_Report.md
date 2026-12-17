# GeoFace: AI-Powered Biometric & Geofenced Faculty Attendance Management System

**Comprehensive College Project Report**

| Field | Details |
|---|---|
| **Student Name** | Muhammad Shanif V |
| **Program** | B.Tech. (Computer Science and Engineering) |
| **Institution** | Lovely Professional University (LPU), Punjab |
| **Project Title** | GeoFace (GeoFense) — AI-Powered Biometric & Geofenced Faculty Attendance Management System |
| **System Scope** | Full-Stack Web Portal, Cross-Platform Flutter Mobile App, AI/ML Biometric Pipeline & Dockerized Microservices |
| **Report Date** | December 2026 |

---

## Table of Contents

1. [Abstract & Executive Summary](#1-abstract--executive-summary)
2. [Problem Statement & Objectives](#2-problem-statement--objectives)
3. [System Architecture & Infrastructure](#3-system-architecture--infrastructure)
4. [Technology Stack](#4-technology-stack)
5. [Database Schema Design](#5-database-schema-design)
6. [AI, Biometrics & Anti-Spoofing Pipeline](#6-ai-biometrics--anti-spoofing-pipeline)
7. [High-Precision Geospatial & Checkpoint Engine](#7-high-precision-geospatial--checkpoint-engine)
8. [Security Architecture & Threat Mitigations](#8-security-architecture--threat-mitigations)
9. [Admin Web Portal — Pages & Functional Walkthrough](#9-admin-web-portal--pages--functional-walkthrough)
10. [Faculty Mobile Application — Screens & Walkthrough](#10-faculty-mobile-application--screens--walkthrough)
11. [Challenges & Engineering Solutions](#11-challenges--engineering-solutions)
12. [Future Scope & Conclusion](#12-future-scope--conclusion)

---

## 1. Abstract & Executive Summary

**GeoFace** (also engineered under the repository workspace **GeoFense**) is a production-grade, multi-tier biometric and location-verified faculty attendance management platform built for academic campuses. Traditional manual registers, RFID cards, and standalone selfie-based attendance applications suffer from proxy attendance, location spoofing, paper-photo replay attacks, and delayed administrative reporting.

GeoFace solves these gaps by unifying **three core verification pillars** into a single fail-closed pipeline:
1. **High-Precision Polygon Geofencing** — validates live GPS coordinates using Ray-Casting point-in-polygon geometry against a 51-vertex Lovely Professional University (LPU) campus perimeter, a 15-meter boundary drift buffer, and optional department-specific building sub-polygons (Mode 2).
2. **Passive Anti-Spoofing (Liveness AI)** — runs **MiniFASNetV2** via ONNX Runtime on a 2.7× context crop of every face frame, failing closed if the model is unavailable or if the median real-face probability falls below `0.75`.
3. **512-Dimensional Facial Recognition** — uses **InsightFace (`buffalo_l`)** embeddings compared via normalized Euclidean distance (`<= 0.80`), backed by multi-face guardrails and real-time pre-scan alignment, lighting, sharpness, and 5-point head-pose checks.

The ecosystem comprises a **Flutter mobile/web faculty app**, a **vanilla JS + Chart.js + Leaflet.js Admin Command Center**, and a **Flask REST API** (67 routes) backed by **PostgreSQL 16** (9 relational tables), **Redis 7**, **APScheduler**, and **Nginx** inside a 4-container Docker Compose deployment.

---

## 2. Problem Statement & Objectives

### 2.1 Limitations of Traditional Attendance Systems
- **Proxy Attendance:** RFID badges and shared credentials allow one person to check in for another.
- **No Physical Boundary Enforcement:** Standard web/mobile check-ins without polygonal geofencing can be triggered off-campus.
- **Photo & Video Spoofing:** Naive face-matching apps without deep anti-spoofing can be fooled by printed photos or smartphone screens.
- **Multi-Device Account Sharing:** Without hardware device binding, one faculty account can be logged in simultaneously on multiple phones.
- **Delayed Visibility & Manual Payroll Reconciliation:** Paper logs and isolated terminals offer zero live telemetry, late-cutoff flags, or automated leave/holiday integration.

### 2.2 Project Objectives
- Deliver touchless, multi-frame facial biometric check-in and check-out with passive anti-spoofing.
- Enforce campus-level and department-block-level physical presence using polygonal GPS geofencing.
- Bind each faculty account to a single physical device (`locked_device_id`) and enforce single-admin session concurrency.
- Provide administrators with live KPIs, interactive satellite geofence & checkpoint mapping, alert resolution, leave approvals, audit logs, and CSV exports.
- Automate daily absent marking at `17:00` via APScheduler while respecting weekends, holidays, and approved leaves.

---

## 3. System Architecture & Infrastructure

![System Architecture](report_images/diagram_architecture.png)
*Figure 1: GeoFace Multi-Container System Architecture (Docker Compose, Nginx Gateway, Flask API, PostgreSQL 16 & Redis 7).*

### Container & Network Topology
| Container | Image / Stack | Network Zone | Responsibility |
|---|---|---|---|
| `geoface_proxy` | `nginx:alpine` | `geoface-external` | Ports 80/443 entry, serves `/admin/` & `/teacher/`, proxies `/api/`, rate limiting (`2r/s` auth, `10r/s` API), 20 MB max payload |
| `geoface_api` | Python 3.11 + Flask + Gunicorn (`gthread`) | `geoface-external` + `geoface-internal` | Executes 67 REST routes, InsightFace, MiniFASNetV2 ONNX, Ray-Casting geofencer, APScheduler |
| `geoface_db` | `postgres:16-alpine` | `geoface-internal` (isolated) | Persistent storage across 9 relational tables; port 5432 unexposed to host |
| `geoface_redis` | `redis:7-alpine` | `geoface-internal` (isolated) | Active admin lock, 2-hour intrusion alerts, 300s TOTP reset codes, demo mode state |

---

## 4. Technology Stack

| Layer | Technologies Used |
|---|---|
| **Mobile & Teacher Portal** | Flutter 3.x, Dart, Provider, Camera Plugin, Geolocator, Flutter Secure Storage, Shared Preferences, Google Fonts, Flutter Animate |
| **Admin Web Portal** | HTML5, CSS3 (Custom Dark/Light Theme), Vanilla JavaScript, Chart.js 4.4, Leaflet.js (Google Satellite, Dark Matrix & Streets tiles) |
| **Backend API & Scheduling** | Python 3.11, Flask, Flask-JWT-Extended, Flask-Bcrypt, Flask-CORS, SQLAlchemy, Gunicorn, APScheduler, Resend Email SDK |
| **AI & Computer Vision** | InsightFace (`buffalo_l` / `w600k_r50.onnx`, `det_10g.onnx`), MiniFASNetV2 (`MiniFASNetV2.onnx` via ONNX Runtime), OpenCV, NumPy |
| **Database & Caching** | PostgreSQL 16 (SQLite supported for isolated/dev tests), Redis 7 |
| **DevOps & Deployment** | Docker, Docker Compose, Nginx Reverse Proxy, Cloudflare Tunnel (`cloudflared`) |

---

## 5. Database Schema Design

The backend defines **9 relational tables** via SQLAlchemy ORM (`backend/app/models/`):

| Table | Primary Key | Key Columns & Purpose |
|---|---|---|
| `teachers` | `teacher_id` (UUID) | Faculty profile, `reg_no`, `department`, `password_hash`, 512-float `face_encoding` JSON, `locked_device_id`, `setup_complete`, `face_reregister_until` |
| `admins` | `id` (UUID) | Administrator credentials, `reg_no`, `is_head_admin`, `is_active` |
| `attendance_logs` | `id` (UUID) | `teacher_id`, `timestamp` (UTC), `latitude`, `longitude`, `status` (`success`/`failure`), `failure_stage`, `action_type` (`check_in`/`check_out`), `attendance_mark` (`present`/`half_day`/`absent`/`flagged`), `frames_count`, `is_alert_resolved` |
| `leave_requests` | `id` (UUID) | `teacher_id`, `leave_type` (`normal`/`emergency`), `start_date`, `end_date`, `is_half_day`, `status` (`pending`/`approved`/`rejected`), `reviewed_by` |
| `holidays` | `id` (Integer) | Institutional holiday `date`, `name`, `is_full_day` (checked by nightly scheduler & mobile dashboard) |
| `settings` | `key` (String) | Dynamic JSON/JSONB policy store: `attendance_rules`, `verification_limits`, `geofence_config`, `demo_mode`, salary deduction percentages, semester dates |
| `admin_logs` | `id` (Integer) | Immutable audit trail recording `admin_reg_no`, `action`, `details`, `timestamp` |
| `event_checkpoints` | `id` (UUID) | Temporary GPS seminar/event zones (`name`, `lat`, `lng`, `radius`, `restriction_type`, `departments`, `faculty_reg_nos`, `is_compulsory`, `starts_at`, `expires_at`) |
| `event_attendance` | `id` (UUID) | Verified faculty attendance records linked to `event_checkpoints` and `teachers` |

---

## 6. AI, Biometrics & Anti-Spoofing Pipeline

![8-Stage Verification Pipeline](report_images/diagram_pipeline.png)
*Figure 2: GeoFace 8-Stage Fail-Closed Biometric & Geospatial Verification Pipeline (`POST /verify`).*

### 6.1 Real-Time Pre-Scan Quality Gate (`POST /verify/pre-check`)
Before capturing the verification burst, `FaceScanScreen` streams preview frames every 600 ms to `evaluate_pre_scan_frame()` in `face_service.py`:
- **Illumination & Contrast:** Rejects dark frames (mean brightness `< 55.0`), overexposed frames (`> 235.0`), low contrast (`std < 18.0`), and uneven bilateral face lighting (`|left_mean - right_mean| > 65.0`).
- **Sharpness:** Evaluates Laplacian variance (`< 35.0` flagged as blurry; `>= 40.0` required during enrollment).
- **Centering & Framing:** Checks bounding box center (`0.30 <= cx <= 0.70`, `0.20 <= cy <= 0.70`) and face area ratio (`0.06` to `0.80`).
- **5-Point Pose Geometry (`check_face_pose`):** Enforces frontal portrait limits across roll (`<= 16°`), yaw nose ratio (`0.32–0.68`), and pitch (`0.40–2.0`).

### 6.2 Multi-Face Guardrail & 512-D Recognition
During `POST /verify`, up to `MAX_FRAMES = 12` frames are decoded (`process_frames`):
- Any frame containing more than one confident face (`det_score >= 0.40`) is rejected immediately to prevent background impersonation.
- Single faces require `det_score >= 0.50` and bounding box dimensions `>= 36×36` pixels.
- `compare_encodings()` L2-normalizes both the stored 512-D `buffalo_l` vector and each live frame embedding and computes Euclidean distance; a match succeeds when `best_distance <= 0.80`.

### 6.3 Passive Liveness Detection (`MiniFASNetV2.onnx`)
In `liveness_service.py`, `run_liveness_checks()` crops each detected face expanded by `scale = 2.7` (capturing phone bezels, paper edges, and moiré cues), resizes to `80×80`, and executes ONNX inference on `MiniFASNetV2.onnx`. Using the **median** real-class softmax probability across all valid frames (threshold `>= 0.75`) prevents a single lucky frame from overriding spoofed frames, and the pipeline **fails closed** if the ONNX model is not loaded.

---

## 7. High-Precision Geospatial & Checkpoint Engine

### 7.1 Ray-Casting Polygon & 15-Meter Boundary Buffer
Implemented in `backend/app/services/geo_service.py`:
- **Mode 1 (Global Campus):** Validates coordinates against the 51-vertex LPU Punjab polygon (`backend/geofence.json`) via Ray-Casting (`is_inside_polygon`). If outside the polygon edge, `point_to_segment_distance()` computes the perpendicular distance to every polygon edge; coordinates within `15 meters` are permitted with status `WARNING_NEAR_BOUNDARY` to handle urban GPS drift.
- **Mode 2 (Department Block Isolation):** Check-in strictly requires physical presence inside one of the department's mapped sub-polygons (e.g., Block 34 for CSE/IT, Block 14 for ECE/ME), while check-out is permitted anywhere within the main campus polygon.
- **Haversine Fallback:** If no polygon is configured, great-circle distance (`_EARTH_RADIUS_M = 6,371,000 m`) is evaluated against `(COLLEGE_LATITUDE, COLLEGE_LONGITUDE)` within `GEOFENCE_RADIUS_METERS`.

### 7.2 Dynamic Event Checkpoints
Administrators can deploy time-bounded **Event Checkpoints** directly on the interactive map with custom coordinates, radius (e.g., 50–80 m), compulsory status, and audience targeting (`all`, `department`, or specific `faculty_reg_nos`). Qualified faculty see active events in the mobile **Campus Radar** tab and must still pass full biometric + liveness verification (`POST /verify` with `checkpoint_id`) to record attendance.

---

## 8. Security Architecture & Threat Mitigations

| Threat Vector | Mitigation Implemented in GeoFace |
|---|---|
| **Photo / Screen Spoofing** | MiniFASNetV2 ONNX passive anti-spoofing with 2.7× context crop and median-score threshold (`>= 0.75`), fail-closed design |
| **Credential / Device Sharing** | Hardware `locked_device_id` bound on first login; secondary devices receive HTTP `403` until admin releases lock |
| **Replay Attacks** | Client timestamp verified against server UTC within `TIMESTAMP_MAX_AGE_SECONDS = 60` seconds |
| **Concurrent Admin Hijacking** | Redis-backed `active_admin_session` lock permits only one active admin; unauthorized login attempts trigger 2-hour `admin_intruder_alert:*` alerts |
| **Brute-Force & DDoS** | Nginx `limit_req_zone` (`2r/s` on `/api/login`, `10r/s` on `/api/`) + daily check-in (`4`) & check-out (`10`) attempt caps |
| **Password & Biometric Privacy** | Passwords hashed with Bcrypt; raw enrollment photos never required for matching—only irreversible 512-float embedding vectors are compared |
| **Automated Off-Hours Integrity** | APScheduler executes `run_auto_absent_job` daily at `17:00`, skipping holidays, weekends, approved leaves, and newly added faculty |

---

## 9. Admin Web Portal — Pages & Functional Walkthrough

All screenshots below were captured live from the latest GeoFace Admin Portal (`admin/`).

### 9.1 Telemetry Command Center (`index.html`)
The main dashboard provides real-time institutional visibility: active faculty count, today's verified check-ins vs. flagged/failed attempts, overall biometric success rate (`93.1%`), monthly spline/bar authentication trends via Chart.js, today's pass-rate gauge, and a **Security & Audit Diagnostics** breakdown categorizing rejections by stage (`geofence_check`, `liveness_check`, `face_match`).

![Admin Dashboard](report_images/02_admin_dashboard.png)
*Figure 3: Admin Telemetry Command Center showing live KPIs, monthly trend chart, today's pass gauge, and failure vector breakdown.*

### 9.2 Geofence Control Map & Event Checkpoints (`map.html`)
Built on Leaflet.js with Satellite, Dark Matrix, and Google Streets base layers, the Geofence Control Map renders the 51-vertex LPU campus boundary, Mode 2 department sub-polygons (Block 34 CSE & Block 14 ECE), live pulsing scan markers, and an interactive **Active Checkpoints** drawer for creating or removing seminar/event corridors.

![Admin Geofence Map](report_images/03b_admin_map_checkpoints.png)
*Figure 4: Geofence Control Map displaying LPU's 51-vertex polygon, Mode 2 department blocks, live scan markers, and the Active Checkpoints drawer.*

### 9.3 Faculty Register & TOTP Security (`teachers.html`)
Administrators can register individual faculty, run bulk CSV imports, filter by department/face-encoding/active status, generate time-limited **Admin TOTP** codes (300s countdown visible in header) for secure password resets, grant 4-hour face re-registration windows, and release hardware device locks.

![Faculty Register](report_images/04_admin_teachers.png)
*Figure 5: Faculty Register showing biometric enrollment status, active state, live TOTP reset generator, and bulk CSV import controls.*

### 9.4 Attendance Scans & Telemetry Logs (`logs.html`)
Provides searchable, paginated audit logs with action badges (`CHECK IN`, `CHECK OUT`), resolution tags (`FULL DAY`, `SUCCESS`, `FLAGGED`, `ABSENT`), GPS coordinate badges, frame counts, failure reasons (e.g., MiniFASNetV2 spoof confidence or sub-polygon violation), one-click flagged log resolution, and CSV export.

![Attendance Scans](report_images/05_admin_scans.png)
*Figure 6: Attendance Scans table displaying verified check-ins/outs, flagged late scans, rejection causes, GPS coordinates, and frame counts.*

### 9.5 Real-Time Alert Center (`alerts.html`)
Aggregates actionable anomalies requiring administrative intervention—including flagged late check-ins, abandoned check-ins (>12 hours without check-out), unusual daily failure bursts (`>=5`), spoofing alerts, and Redis-backed admin intrusion alerts.

![Alert Center](report_images/06_admin_alerts.png)
*Figure 7: Real-Time Alert Center surfacing flagged biometric scans and anomaly resolution controls.*

### 9.6 Leave Applications Management (`leaves.html`)
Centralizes faculty leave requests across Normal and Emergency (including Half-Day) categories with status filtering, date ranges, reasons, and single-click approval/rejection workflows.

![Leave Management](report_images/07_admin_leaves.png)
*Figure 8: Admin Leave Applications History displaying pending, approved, and rejected requests.*

### 9.7 System Configuration & Policy Engine (`settings.html`)
Allows Head Admins to tune operational parameters live without server restarts: Attendance Timing (`Class Start`, `Late Cutoff`, `Absent Cutoff`, `Class End`), Verification Limits (`Max In/Out Scans`, `TOTP Lifespan`), Semester Period, Geofence Policy (`Global Campus` vs. `Department Blocks`), Salary Deduction percentages, Support Contact details, Holiday Calendar, and Demo Mode toggle.

![System Configuration](report_images/08_admin_settings.png)
*Figure 9: System Configuration panel controlling shift rules, verification limits, Mode 2 geofence policy, and deduction thresholds.*

### 9.8 Immutable System Audit Log (`audit.html`)
Records administrative provenance across authentication events, geofence modifications, checkpoint publications, leave approvals, and policy changes, complete with category/admin/date filters and CSV export.

![System Audit Log](report_images/09_admin_audit.png)
*Figure 10: System Audit Log tracking all administrative operations and configuration updates.*

---

## 10. Faculty Mobile Application — Screens & Walkthrough

Built with Flutter 3.x and Provider state management (`mobile/lib/`), the faculty client delivers a unified 5-tab workflow on Android, iOS, and Web PWA.

### 10.1 Faculty Login & Pass Command Center
- **Login Screen (`login_screen.dart`):** Features LPU-inspired neumorphic dark UI, registration number + password authentication, hardware device binding on first login, self-registration onboarding flip-card, and support contact modal.
- **Faculty Pass Command Center (`home_screen.dart`):** Displays the digital **Faculty Pass** card (`PASS ID`, department, role), active shift window (`09:00 AM – 05:00 PM`), primary biometric scan CTA, live monthly attendance rate & leave count cards, and Today's Activity Log.

| Faculty Login Screen | Faculty Pass Command Center |
| :---: | :---: |
| ![Mobile Login](report_images/10_mobile_login.png) | ![Mobile Home](report_images/11_mobile_home.png) |

*Figure 11 (Left) & Figure 12 (Right): Faculty Login Screen and Faculty Pass Command Center in the Flutter mobile application.*

### 10.2 Attendance Insights & Event Checkpoints Radar
- **Attendance Insights (`attendance_stats_screen.dart`):** Interactive donut visualization of Attended vs. Absent vs. Leave days, projected salary impact indicator, Monthly History vs. Semester Summary toggle, and day-wise roll-up records.
- **Event Checkpoints Radar (`event_checkpoints_screen.dart`):** Lists live campus events, seminars, and compulsory sessions tailored to the faculty member's department with expiry countdowns and one-tap biometric checkpoint check-in.

| Attendance Insights & Ledger | Event Checkpoints Radar |
| :---: | :---: |
| ![Mobile Stats](report_images/12_mobile_stats.png) | ![Mobile Checkpoints](report_images/13_mobile_checkpoints.png) |

*Figure 13 (Left) & Figure 14 (Right): Attendance Insights Ledger and Event Checkpoints Radar in the Flutter mobile application.*

### 10.3 Mobile Leave Desk & Faculty Profile
- **Leave Desk (`apply_leave_screen.dart`):** Enables Normal (16-hour advance notice) and Emergency leave submissions, half-day toggle, date-range picker, and live application status tracking with cancellation support.
- **Faculty Profile (`profile_screen.dart`):** Displays verified faculty identity attributes, biometric portrait avatar, quick leave shortcut, and in-app password update workflow.

| Mobile Leave Desk | Faculty Profile & Security |
| :---: | :---: |
| ![Mobile Leaves](report_images/14_mobile_leaves.png) | ![Mobile Profile](report_images/15_mobile_profile.png) |

*Figure 15 (Left) & Figure 16 (Right): Mobile Leave Management Desk and Faculty Profile screen.*

---

## 11. Challenges & Engineering Solutions

| Engineering Challenge | Implemented Solution |
|---|---|
| **Timezone Mismatches (UTC vs. IST)** | All daily boundaries (`_get_today_start_utc`) and shift cutoffs are computed in `Asia/Kolkata` local time before converting to naive/aware UTC for PostgreSQL queries. |
| **Passive Spoofing Without User Friction** | Replaced blink-wait delays with ONNX `MiniFASNetV2` passive liveness over 2.7× scaled crops and median scoring (`>= 0.75`), rejecting printed photos and screens in milliseconds. |
| **GPS Drift Near Campus Walls** | Combined 51-vertex Ray-Casting with `point_to_segment_distance()` to create a mathematically exact `15m` boundary buffer (`WARNING_NEAR_BOUNDARY`). |
| **Multi-Face & Poor-Lighting Failures** | Added real-time `POST /verify/pre-check` feedback (600 ms interval) evaluating brightness, contrast, Laplacian blur, bilateral symmetry, centering, and 5-point head pose before capture. |
| **Demo Testing Polluting Analytics** | Isolated Demo Mode logs in Redis (`demo_action:*`, `demo_failures:*`) and filtered all SQL aggregate queries against `demo_test` action types. |
| **Admin Session Race Conditions** | Stored `active_admin_session` and `active_admin_reg_no` in Redis with JWT `session_id` claim verification and 2-hour intruder alert keys. |

---

## 12. Future Scope & Conclusion

### 12.1 Future Enhancements
- **Acoustic / Ultrasonic Presence Mesh:** Extend checkpoint verification with short-range sound/BLE beacons for indoor multi-floor classroom precision (planned in `docs/SOUND_BASED_ATTENDANCE_PLAN.md`).
- **Kubernetes Auto-Scaling:** Deploy separate GPU/ONNX inference worker pools behind the Flask API for university-wide concurrent morning peaks.
- **Student Attendance Module:** Extend the same anti-spoofing and checkpoint engine to large student cohorts.
- **Automated Monthly PDF Payroll Reports:** Generate signed institutional PDF/Excel attendance statements directly from `/admin/reports/monthly`.

### 12.2 Conclusion
**GeoFace** demonstrates a cohesive, production-ready fusion of **Computer Vision (InsightFace & MiniFASNetV2)**, **Computational Geometry (Ray-Casting & Geodesic Buffers)**, **Mobile Engineering (Flutter)**, and **Containerized Backend Architecture (Flask, PostgreSQL, Redis, Nginx)**. Every component—from hardware device attestation and fail-closed passive liveness to interactive satellite geofencing and automated nightly reconciliation—works together to deliver reliable, tamper-resistant institutional attendance management.
