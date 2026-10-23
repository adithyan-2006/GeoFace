"""
GeoFace Faculty Authentication System - Test Suite
Tests for core backend services (no external AI dependencies needed).
"""

import math
import pytest

# ── Geo Service Tests ─────────────────────────────────────────────────────────


def test_haversine_zero_distance():
    from app.services.geo_service import haversine_distance, GeoPoint
    point = GeoPoint(latitude=10.8505, longitude=76.2711)
    assert haversine_distance(point, point) == pytest.approx(0.0, abs=1e-3)


def test_haversine_known_distance():
    """Known distance between two points ~100m apart."""
    from app.services.geo_service import haversine_distance, GeoPoint
    # Two points approximately 111m apart (roughly 0.001 degree latitude)
    a = GeoPoint(latitude=10.8505, longitude=76.2711)
    b = GeoPoint(latitude=10.8515, longitude=76.2711)
    dist = haversine_distance(a, b)
    # 0.001° latitude ≈ 111m
    assert 100 < dist < 125


def test_geofence_within_radius():
    from app.services.geo_service import is_within_geofence
    # Point at college center should be inside
    inside, dist, status = is_within_geofence(
        latitude=10.8505,
        longitude=76.2711,
        center_lat=10.8505,
        center_lon=76.2711,
        radius_meters=200,
    )
    assert inside is True
    assert dist == pytest.approx(0.0, abs=1.0)


def test_geofence_just_inside():
    from app.services.geo_service import is_within_geofence
    # ~100m north of college center
    inside, dist, status = is_within_geofence(
        latitude=10.8514,
        longitude=76.2711,
        center_lat=10.8505,
        center_lon=76.2711,
        radius_meters=200,
    )
    assert inside is True
    assert dist < 200


def test_geofence_outside_radius():
    from app.services.geo_service import is_within_geofence
    # ~500m north — outside 200m radius
    inside, dist, status = is_within_geofence(
        latitude=10.8550,
        longitude=76.2711,
        center_lat=10.8505,
        center_lon=76.2711,
        radius_meters=200,
    )
    assert inside is False
    assert dist > 200


def test_geofence_different_city():
    from app.services.geo_service import is_within_geofence
    # Mumbai — far away
    inside, dist, status = is_within_geofence(
        latitude=19.0760,
        longitude=72.8777,
        center_lat=10.8505,
        center_lon=76.2711,
        radius_meters=200,
    )
    assert inside is False
    assert dist > 900_000  # Mumbai is ~984km away


# ── JWT Service Tests ─────────────────────────────────────────────────────────

def test_timestamp_freshness_fresh(app):
    """A current timestamp should be considered fresh."""
    import time
    from app.services.jwt_service import verify_timestamp_freshness

    now = time.time()
    with app.app_context():
        app.config["TIMESTAMP_MAX_AGE_SECONDS"] = 30
        assert verify_timestamp_freshness(now) is True


def test_timestamp_freshness_stale(app):
    """A timestamp 60s old should be rejected."""
    import time
    from app.services.jwt_service import verify_timestamp_freshness

    stale = time.time() - 60
    with app.app_context():
        app.config["TIMESTAMP_MAX_AGE_SECONDS"] = 30
        assert verify_timestamp_freshness(stale) is False


def test_timestamp_freshness_future(app):
    """A timestamp 60s in the future should be rejected."""
    import time
    from app.services.jwt_service import verify_timestamp_freshness

    future = time.time() + 60
    with app.app_context():
        app.config["TIMESTAMP_MAX_AGE_SECONDS"] = 30
        assert verify_timestamp_freshness(future) is False


# ── Liveness Service Tests ────────────────────────────────────────────────────


def _make_left_landmarks(x_nose=100, y_nose=200):
    return {
        'left_eye': [(60, 100)],
        'right_eye': [(80, 100)],
        'nose_bridge': [(65, y_nose)] # Closer to left eye
    }

def _make_middle_landmarks(x_nose=100, y_nose=200):
    return {
        'left_eye': [(60, 100)],
        'right_eye': [(80, 100)],
        'nose_bridge': [(70, y_nose)] # Centered
    }

def _make_right_landmarks(x_nose=100, y_nose=200):
    return {
        'left_eye': [(60, 100)],
        'right_eye': [(80, 100)],
        'nose_bridge': [(75, y_nose)] # Closer to right eye
    }

def test_liveness_fails_on_empty_frames():
    from app.services.liveness_service import run_liveness_checks
    passed, reason = run_liveness_checks([], [])
    assert passed is False

def test_liveness_crop_bounds():
    import numpy as np
    from app.services.liveness_service import get_crop
    img = np.zeros((200, 200, 3), dtype=np.uint8)
    crop = get_crop(img, [50, 50, 100, 100])
    assert crop is not None
    assert crop.shape[0] > 0 and crop.shape[1] > 0



# ── Validator Tests ───────────────────────────────────────────────────────────


def test_validate_login_valid():
    from app.utils.validators import validate_login_payload
    ok, err = validate_login_payload({"email": "test@college.edu", "reg_no": "REG123", "password": "pass123"})
    assert ok is True
    assert err is None


def test_validate_login_missing_reg_no():
    from app.utils.validators import validate_login_payload
    ok, err = validate_login_payload({"password": "pass123"})
    assert ok is False
    assert "Registration number" in err


def test_validate_login_missing_password():
    from app.utils.validators import validate_login_payload
    ok, err = validate_login_payload({"reg_no": "REG123"})
    assert ok is False
    assert "Password is required" in err


def test_validate_login_short_password():
    from app.utils.validators import validate_login_payload
    ok, err = validate_login_payload({"email": "t@x.com", "reg_no": "REG123", "password": "ab"})
    assert ok is False
    assert "6" in err


def test_validate_verify_valid():
    import time
    from app.utils.validators import validate_verify_payload
    ok, err = validate_verify_payload({
        "frames": ["img1", "img2"],
        "latitude": 10.8505,
        "longitude": 76.2711,
        "timestamp": time.time(),
    })
    assert ok is True


def test_validate_verify_missing_gps():
    import time
    from app.utils.validators import validate_verify_payload
    ok, err = validate_verify_payload({
        "frames": ["img1"],
        "timestamp": time.time(),
    })
    assert ok is False
    assert "GPS" in err


def test_validate_verify_too_many_frames():
    import time
    from app.utils.validators import validate_verify_payload
    ok, err = validate_verify_payload({
        "frames": ["x"] * 60,
        "latitude": 10.0, "longitude": 76.0,
        "timestamp": time.time(),
    })
    assert ok is False
    assert "Too many" in err


def test_validate_verify_invalid_lat():
    import time
    from app.utils.validators import validate_verify_payload
    ok, err = validate_verify_payload({
        "frames": ["x"],
        "latitude": 200,  # ← out of range
        "longitude": 76.0,
        "timestamp": time.time(),
    })
    assert ok is False
    assert "Latitude" in err


# ── Flask App Integration Tests ────────────────────────────────────────────────

def test_health_endpoint(client):
    res = client.get("/health")
    assert res.status_code == 200
    data = res.get_json()
    assert data["status"] == "healthy"


def test_login_missing_body(client, db_setup):
    res = client.post("/login", json={})
    assert res.status_code == 400


def test_login_invalid_credentials(client, db_setup):
    res = client.post("/login", json={
        "reg_no": "REG123",
        "password": "password123",
        "device_id": "test_device_valid_id"
    })
    assert res.status_code == 401


def test_verify_without_token(client, db_setup):
    res = client.post("/verify", json={})
    assert res.status_code == 401  # JWT required returns 401


def test_verify_invalid_token(client, db_setup):
    import time
    res = client.post(
        "/verify",
        headers={"Authorization": "Bearer invalid.token.here"},
        json={
            "frames": ["test"],
            "latitude": 10.8505,
            "longitude": 76.2711,
            "timestamp": time.time(),
        },
    )
    assert res.status_code == 422


# ── Face Scanning & Multi-Face Guardrails Tests ──────────────────────────────

def test_process_frames_multi_face_guardrail(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    face1 = MagicMock()
    face1.det_score = 0.85
    face1.bbox = [50, 50, 150, 150]
    face1.embedding = np.ones(512)
    face1.kps = np.zeros((5, 2))

    face2 = MagicMock()
    face2.det_score = 0.80
    face2.bbox = [180, 50, 280, 150]
    face2.embedding = np.ones(512)
    face2.kps = np.zeros((5, 2))

    mock_app.get.return_value = [face1, face2]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: np.zeros((300, 300, 3), dtype=np.uint8))

    images, encodings, landmarks, bboxes, face_count, multi_detected, max_faces = face_service.process_frames(["dummy_b64"])
    assert multi_detected is True
    assert max_faces == 2
    assert face_count == 0


def test_enroll_face_multi_face_rejection(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    f1 = MagicMock()
    f1.det_score = 0.90
    f2 = MagicMock()
    f2.det_score = 0.88
    mock_app.get.return_value = [f1, f2]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: np.zeros((300, 300, 3), dtype=np.uint8))

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is None
    assert err_code == "MULTIPLE_FACES"
    assert "Multiple faces detected" in err_msg


def test_enroll_face_no_face_rejection(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    mock_app.get.return_value = []
    monkeypatch.setattr(face_service, "face_app", mock_app)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: np.zeros((300, 300, 3), dtype=np.uint8))

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is None
    assert err_code == "NO_FACE"


def test_enroll_face_single_valid_face(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    f1 = MagicMock()
    f1.det_score = 0.92
    f1.bbox = np.array([50, 50, 160, 160])
    f1.embedding = np.ones(512)
    # Frontal landmarks: left_eye, right_eye, nose, left_mouth, right_mouth
    f1.kps = np.array([
        [80.0, 80.0],
        [130.0, 80.0],
        [105.0, 105.0],
        [90.0, 130.0],
        [120.0, 130.0]
    ])
    mock_app.get.return_value = [f1]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    # Textured, well-lit test image (mean ~135, high sharpness)
    np.random.seed(42)
    valid_img = np.random.randint(90, 180, (300, 300, 3), dtype=np.uint8)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: valid_img.copy())

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is not None
    assert len(encoding) == 512
    assert err_code is None


def test_enroll_face_blurry_rejection(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    f1 = MagicMock()
    f1.det_score = 0.90
    f1.bbox = np.array([50, 50, 160, 160])
    f1.embedding = np.ones(512)
    f1.kps = np.array([[80.0, 80.0], [130.0, 80.0], [105.0, 105.0], [90.0, 130.0], [120.0, 130.0]])
    mock_app.get.return_value = [f1]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    # Perfectly flat image (variance 0.0 -> blurry)
    flat_img = np.full((300, 300, 3), 120, dtype=np.uint8)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: flat_img)

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is None
    assert err_code == "FACE_BLURRY"
    assert "blurry" in err_msg.lower()


def test_enroll_face_dark_lighting_rejection(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    f1 = MagicMock()
    f1.det_score = 0.90
    f1.bbox = np.array([50, 50, 160, 160])
    f1.embedding = np.ones(512)
    f1.kps = np.array([[80.0, 80.0], [130.0, 80.0], [105.0, 105.0], [90.0, 130.0], [120.0, 130.0]])
    mock_app.get.return_value = [f1]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    # Dim, noisy dark image (mean < 40)
    np.random.seed(1)
    dark_img = np.random.randint(5, 30, (300, 300, 3), dtype=np.uint8)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: dark_img)

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is None
    assert err_code == "POOR_LIGHTING"
    assert "dark" in err_msg.lower()


def test_enroll_face_tilted_pose_rejection(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    f1 = MagicMock()
    f1.det_score = 0.90
    f1.bbox = np.array([50, 50, 160, 160])
    f1.embedding = np.ones(512)
    # Tilted landmarks (roll angle ~30 degrees: right eye much lower than left eye)
    f1.kps = np.array([
        [80.0, 60.0],
        [130.0, 100.0],
        [105.0, 115.0],
        [90.0, 140.0],
        [120.0, 150.0]
    ])
    mock_app.get.return_value = [f1]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    np.random.seed(42)
    valid_img = np.random.randint(90, 180, (300, 300, 3), dtype=np.uint8)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: valid_img.copy())

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is None
    assert err_code == "HEAD_TILTED"
    assert "tilted" in err_msg.lower()


def test_enroll_face_clipped_margin_rejection(monkeypatch):
    from unittest.mock import MagicMock
    from app.services import face_service
    import numpy as np

    mock_app = MagicMock()
    f1 = MagicMock()
    f1.det_score = 0.90
    # Bbox clipped against left border (x1=2 < min_margin=6)
    f1.bbox = np.array([2, 50, 120, 160])
    f1.embedding = np.ones(512)
    f1.kps = np.array([[50.0, 80.0], [100.0, 80.0], [75.0, 105.0], [60.0, 130.0], [90.0, 130.0]])
    mock_app.get.return_value = [f1]
    monkeypatch.setattr(face_service, "face_app", mock_app)
    np.random.seed(42)
    valid_img = np.random.randint(90, 180, (300, 300, 3), dtype=np.uint8)
    monkeypatch.setattr(face_service, "decode_frame", lambda b64: valid_img.copy())

    encoding, err_code, err_msg = face_service.enroll_face("dummy_b64")
    assert encoding is None
    assert err_code == "FACE_CLIPPED"
    assert "cut off" in err_msg.lower()
