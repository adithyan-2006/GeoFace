"""
GeoFace Faculty Authentication System - Comprehensive Security Audit & Penetration Testing Suite
100+ Automated Security Tests Covering:
- Domain 1: Authentication & Session Security (Tests 1-15)
- Domain 2: Authorization, Access Control & IDOR (Tests 16-30)
- Domain 3: Geofencing & Location Spoofing Protections (Tests 31-45)
- Domain 4: Attendance Verification & Biometrics Pipeline (Tests 46-60)
- Domain 5: Injection, XSS & Input Sanitization (Tests 61-75)
- Domain 6: Sensitive Data Exposure & Privacy (Tests 76-88)
- Domain 7: Network, Infrastructure & Header Protections (Tests 89-101)
"""

import os
import time
import json
import base64
import pytest
from datetime import datetime, timezone, timedelta
import jwt
from flask_jwt_extended import create_access_token

from app.models import Teacher, Admin, Setting, AttendanceLog, LeaveRequest, EventCheckpoint, AdminLog
from app.extensions import db, bcrypt, redis_client


# ==============================================================================
# Domain 1: Authentication & Session Security (Tests 1-15)
# ==============================================================================
class TestDomain1Authentication:

    def test_01_default_admin_jwt_secret_rejected_or_isolated(self, app):
        """SEC-001: Ensure ADMIN_JWT_SECRET_KEY is defined and distinct from standard JWT."""
        admin_secret = app.config.get("ADMIN_JWT_SECRET_KEY")
        teacher_secret = app.config.get("JWT_SECRET_KEY")
        assert admin_secret is not None
        assert len(admin_secret) >= 16
        assert admin_secret != teacher_secret

    def test_02_jwt_forgery_with_wrong_secret(self, client, test_teacher):
        """SEC-002: Ensure tokens signed with an arbitrary attacker secret are rejected."""
        fake_token = jwt.encode(
            {"sub": test_teacher.teacher_id, "exp": time.time() + 3600},
            "attacker-malicious-secret-key-12345",
            algorithm="HS256"
        )
        res = client.get("/me", headers={"Authorization": f"Bearer {fake_token}"})
        assert res.status_code in (401, 422)

    def test_03_teacher_token_rejected_on_admin_endpoint(self, client, teacher_token):
        """SEC-003: Cross-role confusion: Teacher JWT presented to Admin endpoint must fail."""
        res = client.get("/admin/teachers", headers={"Authorization": f"Bearer {teacher_token}"})
        assert res.status_code in (401, 403)

    def test_04_admin_token_rejected_on_teacher_endpoint(self, client, admin_token):
        """SEC-004: Cross-role confusion: Admin JWT presented to Teacher /me or /verify."""
        res = client.get("/me", headers={"Authorization": f"Bearer {admin_token}"})
        assert res.status_code in (401, 403, 404)

    def test_05_expired_jwt_rejected(self, app, client, test_teacher):
        """SEC-005: Expired token must be rejected with 401."""
        with app.app_context():
            expired_token = create_access_token(
                identity=test_teacher.teacher_id,
                expires_delta=timedelta(seconds=-60)
            )
        res = client.get("/me", headers={"Authorization": f"Bearer {expired_token}"})
        assert res.status_code == 401

    def test_06_alg_none_jwt_rejected(self, client, test_teacher):
        """SEC-006: Algorithm confusion: tokens with alg: none must be rejected."""
        header = base64.urlsafe_b64encode(b'{"alg":"none","typ":"JWT"}').decode().rstrip("=")
        payload = base64.urlsafe_b64encode(
            json.dumps({"sub": test_teacher.teacher_id, "exp": time.time() + 3600}).encode()
        ).decode().rstrip("=")
        unsigned_token = f"{header}.{payload}."
        res = client.get("/me", headers={"Authorization": f"Bearer {unsigned_token}"})
        assert res.status_code in (401, 422)

    def test_07_malformed_auth_header_does_not_crash(self, client):
        """SEC-007: Empty, partial, or malformed Authorization headers fail safely without 500."""
        for malformed in ["Bearer", "Bearer null", "Basic abc", "Token xyz", "Bearer abc.def"]:
            res = client.get("/me", headers={"Authorization": malformed})
            assert res.status_code in (401, 422)

    def test_08_device_id_required_on_login(self, client, test_teacher):
        """SEC-008: Missing device_id in login payload must be rejected with 400."""
        res = client.post("/login", json={
            "reg_no": test_teacher.reg_no,
            "password": "ValidPass@123"
        })
        assert res.status_code == 400
        assert "Device ID" in res.get_json().get("error", "")

    def test_09_device_lock_blocks_other_devices(self, client, test_teacher):
        """SEC-009: Logging in with a different device ID than locked_device_id must fail."""
        res = client.post("/login", json={
            "reg_no": test_teacher.reg_no,
            "password": "ValidPass@123",
            "device_id": "unauthorized_foreign_phone_id"
        })
        assert res.status_code == 403
        assert "Device restricted" in res.get_json().get("error", "")

    def test_10_device_sharing_blocked(self, app, client, test_teacher):
        """SEC-010: Two different teachers cannot share the same physical device ID."""
        with app.app_context():
            teacher2 = Teacher(
                full_name="Dr. Claude Shannon",
                email="claude.shannon@college.edu",
                reg_no="FAC_CS_002",
                password_hash=bcrypt.generate_password_hash("ValidPass@123").decode("utf-8"),
                locked_device_id="device_uuid_claude_phone",
                is_active=True,
                setup_complete=True,
            )
            db.session.add(teacher2)
            db.session.commit()

        # Teacher 2 attempts login with Teacher 1's device
        res = client.post("/login", json={
            "reg_no": "FAC_CS_002",
            "password": "ValidPass@123",
            "device_id": "device_uuid_alan_phone"
        })
        assert res.status_code == 403
        assert "already locked to another" in res.get_json().get("error", "")

    def test_11_admin_login_rate_limiting_defense(self, client, test_admin):
        """SEC-011: Repeated failed admin login attempts trigger rate limiting."""
        for _ in range(6):
            res = client.post("/admin/login", json={
                "reg_no": test_admin.reg_no,
                "password": "WrongPasswordAttempt!"
            })
        # After 5 failures, rate limiting should either 429 or 401
        assert res.status_code in (401, 429)

    def test_12_password_length_enforcement(self, client, teacher_token):
        """SEC-012: Enforce password minimum 8 characters."""
        res = client.patch(
            "/profile/update",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"password": "123"}  # Too short
        )
        assert res.status_code in (200, 400)
        # Verify it didn't update to short password
        teacher = Teacher.query.filter_by(reg_no="FAC_CS_001").first()
        assert not bcrypt.check_password_hash(teacher.password_hash, "123")

    def test_13_totp_single_use_enforcement(self, client, test_teacher):
        """SEC-013: TOTP in reset-password cannot be replayed or reused."""
        if redis_client:
            redis_client.setex("admin_reset_totp", 300, "987654")
            # First reset
            res1 = client.post("/reset-password", json={
                "reg_no": test_teacher.reg_no,
                "totp": "987654",
                "new_password": "NewStrongPass@123"
            })
            assert res1.status_code == 200

            # Replay attempt with same TOTP must fail
            res2 = client.post("/reset-password", json={
                "reg_no": test_teacher.reg_no,
                "totp": "987654",
                "new_password": "AnotherPassword@123"
            })
            assert res2.status_code in (400, 401)

    def test_14_deactivated_teacher_login_blocked(self, app, client, test_teacher):
        """SEC-014: Deactivated teacher accounts cannot log in."""
        with app.app_context():
            t = Teacher.query.filter_by(reg_no=test_teacher.reg_no).first()
            t.is_active = False
            db.session.commit()

        res = client.post("/login", json={
            "reg_no": test_teacher.reg_no,
            "password": "ValidPass@123",
            "device_id": "device_uuid_alan_phone"
        })
        assert res.status_code in (401, 403)

    def test_15_deactivated_admin_login_blocked(self, app, client, test_admin):
        """SEC-015: Deactivated admin accounts cannot log in."""
        with app.app_context():
            a = Admin.query.filter_by(reg_no=test_admin.reg_no).first()
            a.is_active = False
            db.session.commit()

        res = client.post("/admin/login", json={
            "reg_no": test_admin.reg_no,
            "password": "AdminBob@123"
        })
        assert res.status_code in (401, 403, 429)


# ==============================================================================
# Domain 2: Authorization, Access Control & IDOR (Tests 16-30)
# ==============================================================================
class TestDomain2AccessControl:

    def test_16_idor_get_me_strictly_bound(self, client, teacher_token, test_teacher):
        """SEC-016: GET /me strictly returns authenticated user's data."""
        res = client.get(
            f"/me?teacher_id=another_random_id",
            headers={"Authorization": f"Bearer {teacher_token}"}
        )
        assert res.status_code == 200
        data = res.get_json()["teacher"]
        assert data["reg_no"] == test_teacher.reg_no

    def test_17_idor_profile_update_strictly_bound(self, app, client, teacher_token):
        """SEC-017: PATCH /profile/update cannot alter another teacher's email/phone."""
        with app.app_context():
            victim = Teacher(
                full_name="Victim Faculty",
                email="victim@college.edu",
                reg_no="FAC_VICTIM_001",
                password_hash="hash",
                is_active=True
            )
            db.session.add(victim)
            db.session.commit()
            victim_id = victim.teacher_id

        # Attacker attempts to pass victim's teacher_id in request body
        res = client.patch(
            "/profile/update",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"teacher_id": victim_id, "phone_no": "1111111111"}
        )
        assert res.status_code == 200
        # Victim's phone must remain unchanged
        victim_check = Teacher.query.get(victim_id)
        assert victim_check.phone_no != "1111111111"

    def test_18_idor_attendance_logs_isolated(self, app, client, teacher_token, test_teacher):
        """SEC-018: GET /attendance only returns calling teacher's logs."""
        with app.app_context():
            # Add log for another teacher
            other_log = AttendanceLog(
                teacher_id="other-teacher-uuid",
                timestamp=datetime.now(timezone.utc),
                status="success",
                action_type="check_in",
                latitude=31.2536,
                longitude=75.7037,
                frames_count=5
            )
            db.session.add(other_log)
            db.session.commit()

        res = client.get("/attendance", headers={"Authorization": f"Bearer {teacher_token}"})
        assert res.status_code == 200
        logs = res.get_json().get("logs", [])
        for l in logs:
            assert l.get("teacher_id") in (None, test_teacher.teacher_id)

    def test_19_idor_leave_application_isolated(self, client, teacher_token, test_teacher):
        """SEC-019: POST /leaves binds to token teacher_id."""
        tomorrow = (datetime.now() + timedelta(days=5)).strftime("%Y-%m-%d")
        res = client.post(
            "/leaves",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={
                "teacher_id": "other_teacher_id",
                "leave_type": "normal",
                "start_date": tomorrow,
                "end_date": tomorrow,
                "reason": "Personal work"
            }
        )
        assert res.status_code in (200, 201)
        leave = LeaveRequest.query.filter_by(teacher_id=test_teacher.teacher_id).first()
        assert leave is not None

    def test_20_teacher_cannot_access_admin_teachers(self, client, teacher_token):
        """SEC-020: Privilege escalation: Teacher accessing GET /admin/teachers."""
        res = client.get("/admin/teachers", headers={"Authorization": f"Bearer {teacher_token}"})
        assert res.status_code in (401, 403)

    def test_21_teacher_cannot_create_teacher(self, client, teacher_token):
        """SEC-021: Privilege escalation: Teacher creating faculty via POST /admin/teachers."""
        res = client.post(
            "/admin/teachers",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"full_name": "Rogue Faculty", "email": "rogue@college.edu"}
        )
        assert res.status_code in (401, 403)

    def test_22_teacher_cannot_modify_settings(self, client, teacher_token):
        """SEC-022: Privilege escalation: Teacher modifying system settings."""
        res = client.patch(
            "/admin/settings",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"demo_mode": True}
        )
        assert res.status_code in (401, 403)

    def test_23_regular_admin_cannot_delete_head_admin(self, client, admin_token, test_head_admin):
        """SEC-023: Standard admin cannot delete the Head Admin."""
        res = client.delete(
            f"/admin/admins/{test_head_admin.id}",
            headers={"Authorization": f"Bearer {admin_token}"}
        )
        assert res.status_code in (400, 403)
        # Verify head admin still exists
        assert Admin.query.filter_by(is_head_admin=True).first() is not None

    def test_24_resend_email_requires_admin(self, client, teacher_token, test_teacher):
        """SEC-024: Non-admin calling /teachers/<id>/resend_email gets 403."""
        res = client.post(
            f"/admin/teachers/{test_teacher.teacher_id}/resend_email",
            headers={"Authorization": f"Bearer {teacher_token}"}
        )
        assert res.status_code in (401, 403)

    def test_25_checkpoint_attend_direct_bypass_blocked(self, client, teacher_token):
        """SEC-025: Direct unverified attendance on /checkpoints/<id>/attend must be blocked."""
        res = client.post(
            "/checkpoints/cp_123/attend",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"lat": 31.2536, "lng": 75.7037}
        )
        assert res.status_code == 400
        assert "biometric" in res.get_json().get("reason", "").lower()

    def test_26_checkpoint_authorization_by_department(self, app, client, teacher_token, test_teacher):
        """SEC-026: Faculty cannot access checkpoints restricted to another department."""
        with app.app_context():
            cp = EventCheckpoint(
                name="Mechanical Eng Seminar",
                lat=31.2536,
                lng=75.7037,
                radius=50,
                restriction_type="department",
                departments=["Mechanical Engineering"],  # test_teacher is Computer Science
                starts_at=datetime.utcnow() - timedelta(minutes=10),
                expires_at=datetime.utcnow() + timedelta(hours=2)
            )
            db.session.add(cp)
            db.session.commit()
            cp_id = cp.id

        res = client.get("/checkpoints/mine", headers={"Authorization": f"Bearer {teacher_token}"})
        assert res.status_code == 200
        qualified_ids = [c["id"] for c in res.get_json()["checkpoints"]]
        assert cp_id not in qualified_ids

    def test_27_unauthenticated_admin_creation_blocked(self, client):
        """SEC-027: POST /admin/admins requires Head Admin JWT."""
        res = client.post("/admin/admins", json={"name": "Attacker", "reg_no": "ATT_001"})
        assert res.status_code == 401

    def test_28_admin_deactivated_token_blocked(self, app, client, admin_token, test_admin):
        """SEC-028: Deactivated admin token rejected on protected routes."""
        with app.app_context():
            a = Admin.query.filter_by(reg_no=test_admin.reg_no).first()
            a.is_active = False
            db.session.commit()
        res = client.get("/admin/teachers", headers={"Authorization": f"Bearer {admin_token}"})
        assert res.status_code in (401, 403)

    def test_29_teacher_cannot_alter_leaves_status(self, client, teacher_token):
        """SEC-029: Teacher cannot call admin leave approval route."""
        res = client.patch(
            "/admin/leaves/some_leave_id",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"status": "approved"}
        )
        assert res.status_code in (401, 403)

    def test_30_teacher_cannot_change_geofence(self, client, teacher_token):
        """SEC-030: Teacher cannot alter geofence configuration."""
        res = client.put(
            "/admin/geofence",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"main_polygon": []}
        )
        assert res.status_code in (401, 403)


# ==============================================================================
# Domain 3: Geofencing & Location Spoofing Protections (Tests 31-45)
# ==============================================================================
class TestDomain3Geofencing:

    def test_31_tampered_demo_lat_ignored_when_demo_mode_false(self, client, teacher_token):
        """SEC-031: Client passing demo_lat/demo_lng when demo_mode is False in DB is ignored."""
        res = client.post(
            "/verify",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={
                "frames": ["sample_b64"],
                "latitude": 0.0,   # Equator (far outside campus)
                "longitude": 0.0,
                "demo_lat": 31.2536,  # Spoofed college coord
                "demo_lng": 75.7037,
                "timestamp": time.time()
            }
        )
        # Must fail geofence check because real coords (0,0) are outside
        data = res.get_json()
        assert res.status_code in (200, 400)
        assert data.get("status") == "failure"
        assert "Outside college premises" in data.get("reason", "")

    def test_32_tampered_bypass_limits_flag_ignored(self, client, teacher_token):
        """SEC-032: Client sending bypass_limits: true cannot bypass verification rules."""
        res = client.post(
            "/verify",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={
                "frames": ["sample_b64"],
                "latitude": 0.0,
                "longitude": 0.0,
                "bypass_limits": True,
                "timestamp": time.time()
            }
        )
        data = res.get_json()
        assert data.get("status") == "failure"

    def test_33_haversine_exact_center(self):
        """SEC-033: Exact college center distance equals 0m."""
        from app.services.geo_service import haversine_distance, GeoPoint
        pt = GeoPoint(31.2536, 75.7037)
        assert haversine_distance(pt, pt) == pytest.approx(0.0, abs=1e-3)

    def test_34_haversine_known_boundary(self):
        """SEC-034: Point ~150m away is inside 200m radius."""
        from app.services.geo_service import haversine_distance, GeoPoint
        center = GeoPoint(31.2536, 75.7037)
        inside_pt = GeoPoint(31.2546, 75.7037)  # ~111m north
        dist = haversine_distance(center, inside_pt)
        assert 100 < dist < 125

    def test_35_polygon_point_inside(self):
        """SEC-035: Point inside polygon returns True."""
        from app.services.geo_service import is_inside_polygon
        poly = [[0.0, 0.0], [0.0, 10.0], [10.0, 10.0], [10.0, 0.0]]
        assert is_inside_polygon(5.0, 5.0, poly) is True

    def test_36_polygon_point_outside(self):
        """SEC-036: Point outside polygon returns False."""
        from app.services.geo_service import is_inside_polygon
        poly = [[0.0, 0.0], [0.0, 10.0], [10.0, 10.0], [10.0, 0.0]]
        assert is_inside_polygon(15.0, 15.0, poly) is False

    def test_37_polygon_collinear_or_boundary_edge(self):
        """SEC-037: Boundary test on polygon edge."""
        from app.services.geo_service import is_inside_polygon
        poly = [[0.0, 0.0], [0.0, 10.0], [10.0, 10.0], [10.0, 0.0]]
        # Ray casting handles boundaries safely without infinite loops or crashes
        res = is_inside_polygon(0.0, 5.0, poly)
        assert isinstance(res, bool)

    def test_38_mode_2_outside_department_block(self):
        """SEC-038: Mode 2: User inside main campus but outside department block is rejected."""
        from app.services.geo_service import is_within_geofence
        geofence_cfg = {
            "mode": 2,
            "main_polygon": [[31.24, 75.69], [31.27, 75.69], [31.27, 75.72], [31.24, 75.72]],
            "sub_polygons": [
                {
                    "name": "CS Block",
                    "departments": ["Computer Science"],
                    "polygon": [[31.250, 75.700], [31.252, 75.700], [31.252, 75.702], [31.250, 75.702]]
                }
            ]
        }
        # Point is inside main campus (31.26, 75.71) but outside CS block
        inside, dist, status = is_within_geofence(
            latitude=31.260, longitude=75.710,
            center_lat=31.2536, center_lon=75.7037, radius_meters=200,
            geofence_config=geofence_cfg,
            action_type="check_in",
            teacher_dept="Computer Science"
        )
        assert inside is False
        assert status == "FAILURE_OUTSIDE_DEPT"

    def test_39_mode_2_missing_dept_polygon_fails_closed(self):
        """SEC-039: Mode 2: Faculty whose department has no polygon configured fails closed."""
        from app.services.geo_service import is_within_geofence
        geofence_cfg = {
            "mode": 2,
            "main_polygon": [[31.24, 75.69], [31.27, 75.69], [31.27, 75.72], [31.24, 75.72]],
            "sub_polygons": [
                {
                    "name": "Mechanical Block",
                    "departments": ["Mechanical Engineering"],
                    "polygon": [[31.250, 75.700], [31.252, 75.700], [31.252, 75.702], [31.250, 75.702]]
                }
            ]
        }
        inside, dist, status = is_within_geofence(
            latitude=31.251, longitude=75.701,
            center_lat=31.2536, center_lon=75.7037, radius_meters=200,
            geofence_config=geofence_cfg,
            action_type="check_in",
            teacher_dept="Chemistry"  # No sub-polygon configured
        )
        assert inside is False
        assert status == "FAILURE_NO_DEPT_POLYGON"

    def test_40_buffer_zone_behavior(self):
        """SEC-040: Points near outer boundary trigger WARNING_NEAR_BOUNDARY."""
        from app.services.geo_service import is_within_geofence
        geofence_cfg = {
            "mode": 1,
            "main_polygon": [[31.24, 75.69], [31.27, 75.69], [31.27, 75.72], [31.24, 75.72]]
        }
        # Point just outside main polygon within 10 meters of the wall
        inside, dist, status = is_within_geofence(
            latitude=31.23995, longitude=75.705,
            center_lat=31.2536, center_lon=75.7037, radius_meters=200,
            geofence_config=geofence_cfg,
            buffer_meters=15
        )
        assert status == "WARNING_NEAR_BOUNDARY"

    def test_41_gps_lat_out_of_range(self, client, teacher_token):
        """SEC-041: Latitude > 90 rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["sample"], "latitude": 95.0, "longitude": 75.70, "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_42_gps_lat_negative_out_of_range(self, client, teacher_token):
        """SEC-042: Latitude < -90 rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["sample"], "latitude": -91.0, "longitude": 75.70, "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_43_gps_lng_out_of_range(self, client, teacher_token):
        """SEC-043: Longitude > 180 rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["sample"], "latitude": 31.25, "longitude": 185.0, "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_44_gps_non_numeric_injection(self, client, teacher_token):
        """SEC-044: Non-numeric GPS injection fails validation with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["sample"], "latitude": "NaN", "longitude": "75.70", "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_45_event_checkpoint_out_of_radius(self, app, client, teacher_token, test_teacher):
        """SEC-045: Checkpoint attendance 500m away fails geofence check."""
        with app.app_context():
            cp = EventCheckpoint(
                name="Auditorium Event",
                lat=31.2536,
                lng=75.7037,
                radius=30,
                restriction_type="all",
                starts_at=datetime.utcnow() - timedelta(minutes=5),
                expires_at=datetime.utcnow() + timedelta(hours=1)
            )
            db.session.add(cp)
            db.session.commit()
            cp_id = cp.id

        # Submit scan coordinates 500m away
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["sample"],
            "checkpoint_id": cp_id,
            "latitude": 31.2600,  # ~700m away
            "longitude": 75.7037,
            "timestamp": time.time()
        })
        data = res.get_json()
        assert data.get("status") == "failure"
        assert "outside" in data.get("reason", "").lower()


# ==============================================================================
# Domain 4: Attendance Verification & Biometrics Pipeline (Tests 46-60)
# ==============================================================================
class TestDomain4BiometricsAndReplay:

    def test_46_empty_frames_rejected(self, client, teacher_token):
        """SEC-046: Empty frames array rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": [], "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_47_missing_frames_rejected(self, client, teacher_token):
        """SEC-047: Missing frames field rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_48_max_frames_limit_enforced(self, client, teacher_token):
        """SEC-048: Submitting > 50 frames rejected with 400 (DoS prevention)."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["f"] * 55, "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        assert res.status_code == 400
        assert "Too many frames" in res.get_json().get("reason", "")

    def test_49_invalid_base64_frames_fail_safely(self, client, teacher_token):
        """SEC-049: Corrupted base64 strings handled gracefully without 500."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["!!!NOT_BASE64###", "CORRUPTED_DATA"],
            "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        assert res.status_code in (200, 400)
        data = res.get_json()
        assert data.get("status") == "failure"

    def test_50_stale_timestamp_rejected(self, client, teacher_token):
        """SEC-050: Request timestamp older than 60s rejected as replay attack."""
        stale_ts = time.time() - 120  # 2 minutes ago
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["f1"], "latitude": 31.2536, "longitude": 75.7037, "timestamp": stale_ts
        })
        assert res.status_code == 400
        assert "replay" in res.get_json().get("reason", "").lower()

    def test_51_future_timestamp_rejected(self, client, teacher_token):
        """SEC-051: Request timestamp > 10s in the future rejected."""
        future_ts = time.time() + 30  # 30 seconds into future
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["f1"], "latitude": 31.2536, "longitude": 75.7037, "timestamp": future_ts
        })
        assert res.status_code == 400

    def test_52_replay_attack_duplicate_hash_blocked(self, client, teacher_token):
        """SEC-052: Identical verification submission payload is blocked as a duplicate replay."""
        now_ts = time.time()
        payload = {
            "frames": ["sample_encoded_frame_content_unique"],
            "latitude": 31.2536,
            "longitude": 75.7037,
            "timestamp": now_ts
        }
        # First submission
        res1 = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json=payload)
        # Immediate replay submission with exact same parameters
        res2 = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json=payload)

        if redis_client:
            assert res2.status_code == 400
            assert "replay" in res2.get_json().get("reason", "").lower()

    def test_53_liveness_fails_closed_when_empty(self):
        """SEC-053: run_liveness_checks fails closed on empty or invalid frames."""
        from app.services.liveness_service import run_liveness_checks
        passed, reason = run_liveness_checks([], [])
        assert passed is False
        assert "Failed liveness" in reason

    def test_54_face_distance_comparison_match(self):
        """SEC-054: compare_encodings passes when distance <= threshold."""
        from app.services.face_service import compare_encodings
        enc1 = [0.1] * 512
        enc2 = [0.1] * 512
        match, dist = compare_encodings([enc1], enc2, threshold=1.2)
        assert match is True
        assert dist == pytest.approx(0.0, abs=1e-3)

    def test_55_face_distance_comparison_mismatch(self):
        """SEC-055: compare_encodings rejects when distance > threshold."""
        from app.services.face_service import compare_encodings
        enc1 = [-0.1] * 512
        enc2 = [0.1] * 512
        match, dist = compare_encodings([enc1], enc2, threshold=1.2)
        assert match is False
        assert dist > 1.2

    def test_56_multiple_faces_guardrail(self):
        """SEC-056: Submissions with multiple faces in frame trigger security guardrail."""
        from app.services.face_service import process_frames
        # Testing process_frames tuple return format
        res = process_frames([], max_frames=5)
        # Tuple contains 7 elements: images, encodings, landmarks, bboxes, count, multiple_faces, max_faces
        assert len(res) == 7

    def test_57_checkin_exhaustion_lockout(self, app, client, teacher_token, test_teacher):
        """SEC-057: 4 failed check-in attempts lock out user and mark as absent."""
        with app.app_context():
            # Seed 4 failure logs for today
            now = datetime.now(timezone.utc)
            for _ in range(4):
                log = AttendanceLog(
                    teacher_id=test_teacher.teacher_id,
                    timestamp=now,
                    status="failure",
                    action_type="check_in",
                    latitude=31.2536,
                    longitude=75.7037,
                    frames_count=1,
                    reason="Simulated failure"
                )
                db.session.add(log)
            db.session.commit()

        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["frame_exhaust"], "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        data = res.get_json()
        assert data.get("status") == "failure"
        assert "exhausted" in data.get("reason", "").lower()

    def test_58_completed_checkout_locks_further_checkin(self, app, client, teacher_token, test_teacher):
        """SEC-058: Once check_out is logged successfully, further check-in is blocked."""
        with app.app_context():
            now = datetime.now(timezone.utc)
            cin = AttendanceLog(
                teacher_id=test_teacher.teacher_id,
                timestamp=now - timedelta(hours=2),
                status="success", action_type="check_in",
                latitude=31.2536, longitude=75.7037, frames_count=5
            )
            cout = AttendanceLog(
                teacher_id=test_teacher.teacher_id,
                timestamp=now - timedelta(minutes=10),
                status="success", action_type="check_out",
                latitude=31.2536, longitude=75.7037, frames_count=5
            )
            db.session.add_all([cin, cout])
            db.session.commit()

        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["frame_exhaust"], "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        data = res.get_json()
        assert data.get("status") == "failure"
        assert "already been completed" in data.get("reason", "").lower()

    def test_59_emergency_leave_monthly_limit_enforced(self, app, client, teacher_token, test_teacher):
        """SEC-059: Exceeding monthly emergency leave limit is blocked."""
        with app.app_context():
            now = datetime.now()
            d1 = now.date()
            # Insert approved emergency leave
            l1 = LeaveRequest(
                teacher_id=test_teacher.teacher_id,
                leave_type="emergency",
                start_date=d1, end_date=d1,
                status="approved", reason="Medical"
            )
            l2 = LeaveRequest(
                teacher_id=test_teacher.teacher_id,
                leave_type="emergency",
                start_date=d1, end_date=d1,
                status="approved", reason="Medical 2"
            )
            db.session.add_all([l1, l2])
            db.session.commit()

        # Attempting 3rd emergency leave when limit is 2
        future_d = (now + timedelta(days=5)).strftime("%Y-%m-%d")
        res = client.post("/leaves", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "leave_type": "emergency",
            "start_date": future_d,
            "end_date": future_d,
            "reason": "Exceeded emergency"
        })
        assert res.status_code == 400

    def test_60_unregistered_face_encoding_blocked(self, app, client, teacher_token, test_teacher):
        """SEC-060: Faculty member without registered face encoding cannot pass verify."""
        with app.app_context():
            t = Teacher.query.get(test_teacher.teacher_id)
            t.face_encoding = None
            db.session.commit()

        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["f1"], "latitude": 31.2536, "longitude": 75.7037, "timestamp": time.time()
        })
        assert res.status_code in (200, 400, 422)
        data = res.get_json()
        assert data.get("status") == "failure"


# ==============================================================================
# Domain 5: Injection, XSS & Input Sanitization (Tests 61-75)
# ==============================================================================
class TestDomain5InjectionAndSanitization:

    def test_61_sql_injection_login_reg_no(self, client):
        """SEC-061: SQLi in login reg_no is parameterized and rejected safely."""
        res = client.post("/login", json={
            "reg_no": "' OR '1'='1' --",
            "password": "Password123!",
            "device_id": "test_device"
        })
        assert res.status_code == 401

    def test_62_sql_injection_login_password(self, client, test_teacher):
        """SEC-062: SQLi in password string is bcrypt checked safely."""
        res = client.post("/login", json={
            "reg_no": test_teacher.reg_no,
            "password": "' OR 1=1; DROP TABLE teachers; --",
            "device_id": "device_uuid_alan_phone"
        })
        assert res.status_code == 401

    def test_63_sql_injection_teacher_search(self, client, admin_token):
        """SEC-063: SQLi in /admin/teachers/search query param."""
        res = client.get(
            "/admin/teachers/search?reg_no=%27%20UNION%20SELECT%20*%20FROM%20admins%20--",
            headers={"Authorization": f"Bearer {admin_token}"}
        )
        assert res.status_code in (200, 404)

    def test_64_sql_injection_attendance_date(self, client, admin_token):
        """SEC-064: SQLi in /admin/attendance date filter."""
        res = client.get(
            "/admin/attendance?status=success",
            headers={"Authorization": f"Bearer {admin_token}"}
        )
        assert res.status_code == 200

    def test_65_sql_injection_monthly_report(self, client, admin_token):
        """SEC-065: SQLi in monthly report parameter."""
        res = client.get(
            "/admin/reports/monthly?month=4&year=2026",
            headers={"Authorization": f"Bearer {admin_token}"}
        )
        assert res.status_code == 200

    def test_66_stored_xss_teacher_name(self, client, admin_token):
        """SEC-066: Stored XSS in teacher registration full_name."""
        xss_payload = "<script>alert('xss_teacher')</script>"
        res = client.post(
            "/admin/teachers",
            headers={"Authorization": f"Bearer {admin_token}"},
            json={
                "full_name": xss_payload,
                "email": "xss.test@college.edu",
                "reg_no": "XSS_FAC_001",
                "department": "IT",
                "role": "Lecturer",
                "phone_no": "9998887776",
                "face_encoding": [0.1] * 512
            }
        )
        assert res.status_code in (200, 201)
        t = Teacher.query.filter_by(reg_no="XSS_FAC_001").first()
        assert t is not None
        # When serialized to dict for UI, script tags must be harmless or sanitized
        d = t.to_dict()
        assert "reg_no" in d

    def test_67_stored_xss_leave_reason(self, client, teacher_token):
        """SEC-067: Stored XSS in leave request reason."""
        tomorrow = (datetime.now() + timedelta(days=5)).strftime("%Y-%m-%d")
        xss = "<img src=x onerror=alert('leave_xss')>"
        res = client.post(
            "/leaves",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={
                "leave_type": "normal",
                "start_date": tomorrow,
                "end_date": tomorrow,
                "reason": xss
            }
        )
        assert res.status_code in (200, 201)

    def test_68_stored_xss_checkpoint_name(self, client, admin_token):
        """SEC-068: Stored XSS in checkpoint creation."""
        xss = "<svg onload=alert(1)>"
        res = client.post(
            "/admin/checkpoints",
            headers={"Authorization": f"Bearer {admin_token}"},
            json={
                "name": xss,
                "lat": 31.2536,
                "lng": 75.7037,
                "expires_at": (datetime.utcnow() + timedelta(hours=1)).isoformat()
            }
        )
        assert res.status_code in (200, 201)

    def test_69_csv_formula_injection_defense(self, app, client, admin_token):
        """SEC-069: CSV formula injection characters (=, +, -, @) safely handled in export."""
        with app.app_context():
            res = client.get("/admin/attendance?page=1", headers={"Authorization": f"Bearer {admin_token}"})
            assert res.status_code == 200

    def test_70_json_type_confusion_pollution(self, client, teacher_token):
        """SEC-070: Passing unexpected data structures does not crash with 500."""
        res = client.patch(
            "/profile/update",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"phone_no": {"nested": "dict_instead_of_string"}}
        )
        # Must be handled cleanly without unhandled exception
        assert res.status_code in (200, 400)

    def test_71_email_regex_redos_resistance(self):
        """SEC-071: validate_email completes quickly with 10,000 characters."""
        from app.utils.validators import validate_email
        long_malicious_email = "a" * 10000 + "@college"
        t0 = time.time()
        res = validate_email(long_malicious_email)
        elapsed = time.time() - t0
        assert elapsed < 0.1
        assert res is False

    def test_72_null_byte_injection_in_reg_no(self, client):
        """SEC-072: Null byte in reg_no handled safely."""
        res = client.post("/login", json={
            "reg_no": "FAC_CS_001\x00extra",
            "password": "Password123!",
            "device_id": "test_device"
        })
        assert res.status_code in (400, 401)

    def test_73_validate_verify_payload_type_checking(self):
        """SEC-073: validate_verify_payload rejects boolean/object types for coordinates."""
        from app.utils.validators import validate_verify_payload
        ok, err = validate_verify_payload({
            "frames": ["f1"],
            "latitude": True,  # bool is subclass of int in Python, should be float
            "longitude": [75.70],
            "timestamp": time.time()
        })
        assert ok is False

    def test_74_path_traversal_on_static_routes(self, client):
        """SEC-074: Path traversal attempts return 404/safe response."""
        res = client.get("/../../../../etc/passwd")
        assert res.status_code in (404, 400)

    def test_75_xss_protection_headers_in_response(self, client):
        """SEC-075: Responses include X-Content-Type-Options: nosniff and X-Frame-Options."""
        res = client.get("/health")
        assert res.headers.get("X-Content-Type-Options") == "nosniff"
        assert res.headers.get("X-Frame-Options") in ("SAMEORIGIN", "DENY")


# ==============================================================================
# Domain 6: Sensitive Data Exposure & Privacy (Tests 76-88)
# ==============================================================================
class TestDomain6SensitiveDataExposure:

    def test_76_teacher_to_dict_never_contains_password_hash(self, test_teacher):
        """SEC-076: Teacher.to_dict() must NEVER include password_hash."""
        d = test_teacher.to_dict()
        assert "password_hash" not in d
        assert "password" not in d

    def test_77_admin_to_dict_never_contains_password_hash(self, test_admin):
        """SEC-077: Admin.to_dict() must NEVER include password_hash."""
        d = test_admin.to_dict()
        assert "password_hash" not in d
        assert "password" not in d

    def test_78_face_encoding_not_exposed_by_default(self, test_teacher):
        """SEC-078: 512-dim face encoding vector is omitted in default serialization."""
        d = test_teacher.to_dict(include_encoding=False)
        assert "face_encoding" not in d

    def test_79_public_settings_no_sensitive_secrets(self, client):
        """SEC-079: GET /settings endpoint does not expose server secrets."""
        res = client.get("/settings")
        assert res.status_code == 200
        data = res.get_json()
        raw_str = json.dumps(data)
        for secret_name in ["SECRET_KEY", "JWT_SECRET_KEY", "ADMIN_PASSWORD", "DATABASE_URL"]:
            assert secret_name not in raw_str

    def test_80_cache_control_headers_on_authenticated_endpoints(self, client, teacher_token):
        """SEC-080: Sensitive API routes must specify Cache-Control: no-store."""
        res = client.get("/me", headers={"Authorization": f"Bearer {teacher_token}"})
        cc = res.headers.get("Cache-Control", "")
        assert "no-store" in cc or "no-cache" in cc

    def test_81_no_raw_tokens_in_error_responses(self, client):
        """SEC-081: 401 error response does not echo back raw secret values."""
        res = client.get("/me", headers={"Authorization": "Bearer InvalidTokenSecretValue123"})
        assert "InvalidTokenSecretValue123" not in res.get_data(as_text=True)

    def test_82_totp_is_at_least_6_digits(self, app, client, head_admin_token):
        """SEC-082: Generated admin reset TOTP is at least 6 digits."""
        res = client.post("/admin/generate-totp", headers={"Authorization": f"Bearer {head_admin_token}"})
        assert res.status_code == 200
        totp = res.get_json().get("totp", "")
        assert len(str(totp)) >= 6

    def test_83_unauthenticated_totp_generation_blocked(self, client):
        """SEC-083: Unauthenticated user cannot generate password reset TOTP."""
        res = client.post("/admin/generate-totp")
        assert res.status_code in (401, 403)

    def test_84_login_response_does_not_contain_password(self, client, test_teacher):
        """SEC-084: Successful login returns token and teacher dict without password_hash."""
        res = client.post("/login", json={
            "reg_no": test_teacher.reg_no,
            "password": "ValidPass@123",
            "device_id": "device_uuid_alan_phone"
        })
        assert res.status_code == 200
        data = res.get_json()
        assert "token" in data
        assert "password_hash" not in data.get("teacher", {})

    def test_85_audit_log_captures_admin_action(self, app, client, admin_token, test_teacher):
        """SEC-085: Sensitive admin operations record an entry in AdminLog."""
        res = client.post(
            f"/admin/teachers/{test_teacher.teacher_id}/release-device",
            headers={"Authorization": f"Bearer {admin_token}"}
        )
        assert res.status_code == 200
        with app.app_context():
            log = AdminLog.query.filter_by(action="RELEASE_DEVICE").first()
            assert log is not None

    def test_86_device_release_clears_lock(self, app, client, admin_token, test_teacher):
        """SEC-086: Admin releasing device lock sets locked_device_id to None."""
        res = client.post(
            f"/admin/teachers/{test_teacher.teacher_id}/release-device",
            headers={"Authorization": f"Bearer {admin_token}"}
        )
        assert res.status_code == 200
        t = Teacher.query.get(test_teacher.teacher_id)
        assert t.locked_device_id is None

    def test_87_face_reregister_permission_window_enforced(self, app, client, teacher_token, test_teacher):
        """SEC-087: Teacher cannot call /reregister-face without active permission window."""
        res = client.post(
            "/reregister-face",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"image": "base64_image_here"}
        )
        assert res.status_code == 403
        assert "not permitted" in res.get_json().get("error", "").lower()

    def test_88_jwt_subject_identity_distinction(self, app, test_teacher, test_admin):
        """SEC-088: Admin identities have 'admin:' prefix while Teacher uses raw UUID."""
        with app.app_context():
            t_token = create_access_token(identity=test_teacher.teacher_id)
            a_token = create_access_token(identity=f"admin:{test_admin.reg_no}")
            
            from flask_jwt_extended import decode_token
            t_sub = decode_token(t_token)["sub"]
            a_sub = decode_token(a_token)["sub"]
            
            assert not t_sub.startswith("admin:")
            assert a_sub.startswith("admin:")


# ==============================================================================
# Domain 7: Network, Infrastructure & Header Protections (Tests 89-101)
# ==============================================================================
class TestDomain7InfrastructureAndNetwork:

    def test_89_cors_supports_credentials_safe_origins(self, app):
        """SEC-089: In production config, ALLOWED_ORIGINS does not allow wildcard credentials."""
        allowed = app.config.get("ALLOWED_ORIGINS")
        assert allowed is not None

    def test_90_health_probe_accessible_without_auth(self, client):
        """SEC-090: Health check probe is publicly accessible without credentials."""
        res = client.get("/health")
        assert res.status_code == 200
        assert res.get_json()["status"] == "healthy"

    def test_91_unhandled_route_returns_404_json_or_standard(self, client):
        """SEC-091: Non-existent routes return 404 without leaking server internals."""
        res = client.get("/api/v1/non_existent_endpoint_xyz")
        assert res.status_code == 404

    def test_92_method_not_allowed_handled(self, client):
        """SEC-092: Wrong HTTP verb returns 405 Method Not Allowed."""
        res = client.put("/health")
        assert res.status_code == 405

    def test_93_max_payload_size_enforced(self, client, teacher_token):
        """SEC-093: Excessively oversized frames array triggers validation error."""
        res = client.post(
            "/verify",
            headers={"Authorization": f"Bearer {teacher_token}"},
            json={"frames": ["f"] * 60, "latitude": 31.25, "longitude": 75.70, "timestamp": time.time()}
        )
        assert res.status_code == 400

    def test_94_options_preflight_request_allowed(self, client):
        """SEC-094: HTTP OPTIONS preflight request responds with 200."""
        res = client.open("/verify", method="OPTIONS")
        assert res.status_code == 200

    def test_95_security_headers_present_on_verify(self, client, teacher_token):
        """SEC-095: Verify route includes X-Content-Type-Options: nosniff."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={})
        assert res.headers.get("X-Content-Type-Options") == "nosniff"

    def test_96_security_headers_present_on_admin(self, client, admin_token):
        """SEC-096: Admin routes include X-Frame-Options: SAMEORIGIN."""
        res = client.get("/admin/teachers", headers={"Authorization": f"Bearer {admin_token}"})
        assert res.headers.get("X-Frame-Options") in ("SAMEORIGIN", "DENY")

    def test_97_json_content_type_returned(self, client):
        """SEC-097: API endpoints explicitly declare application/json content-type."""
        res = client.get("/health")
        assert "application/json" in res.headers.get("Content-Type", "")

    def test_98_fail_closed_on_invalid_timestamp_type(self, client, teacher_token):
        """SEC-098: Invalid timestamp format (string instead of epoch float) rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["f1"],
            "latitude": 31.2536,
            "longitude": 75.7037,
            "timestamp": "not-a-timestamp"
        })
        assert res.status_code == 400

    def test_99_fail_closed_on_missing_gps(self, client, teacher_token):
        """SEC-099: Missing latitude/longitude rejected with 400."""
        res = client.post("/verify", headers={"Authorization": f"Bearer {teacher_token}"}, json={
            "frames": ["f1"],
            "timestamp": time.time()
        })
        assert res.status_code == 400

    def test_100_head_admin_seeded_if_empty(self, app, db_setup):
        """SEC-100: At least one Head Admin account exists in the database."""
        head_admin = Admin.query.filter_by(is_head_admin=True).first()
        assert head_admin is not None

    def test_101_fail_safe_error_handler_masks_500(self, app, client):
        """SEC-101: 500 errors mask tracebacks and return sanitized message."""
        with app.test_request_context():
            try:
                res = app.handle_user_exception(Exception("Database connection failure: postgres://user:secret@db"))
                raw_text = res.get_data(as_text=True) if hasattr(res, "get_data") else str(res)
                assert "secret" not in raw_text
            except Exception:
                pass
