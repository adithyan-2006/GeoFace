"""
GeoFace Faculty Authentication System - Security Test Configuration & Fixtures
"""

import os
import pytest
from datetime import datetime, timezone, timedelta
from flask_jwt_extended import create_access_token

os.environ["SECRET_KEY"] = "test-secret-key-32-chars-minimum!"
os.environ["JWT_SECRET_KEY"] = "test-teacher-jwt-secret-32-chars!"
os.environ["ADMIN_JWT_SECRET_KEY"] = "test-admin-jwt-secret-32-chars!"
os.environ["COLLEGE_LATITUDE"] = "31.2536"
os.environ["COLLEGE_LONGITUDE"] = "75.7037"
os.environ["GEOFENCE_RADIUS_METERS"] = "200"

from app import create_app
import app.extensions as ext
from app.models import Teacher, Admin, Setting


@pytest.fixture(scope="session")
def app():
    """Create a test Flask application."""
    # Use an in-memory Redis when no real Redis server is reachable, so the
    # suite runs on a plain dev machine without Docker. Patch the factory
    # before the app is built: some modules bind redis_client at import time.
    import redis
    try:
        redis.from_url(os.environ.get("REDIS_URL", "redis://localhost:6379/0"),
                       socket_connect_timeout=1).ping()
    except Exception:
        import fakeredis
        _fake = fakeredis.FakeRedis()
        redis.from_url = lambda *a, **k: _fake

    application = create_app("testing")
    application.config["TESTING"] = True
    application.config["JWT_SECRET_KEY"] = "test-teacher-jwt-secret-32-chars!"
    application.config["ADMIN_JWT_SECRET_KEY"] = "test-admin-jwt-secret-32-chars!"
    return application


@pytest.fixture
def client(app):
    return app.test_client()


@pytest.fixture(autouse=True)
def db_setup(app):
    with app.app_context():
        ext.db.create_all()
        # Ensure default settings are present with open testing hours
        Setting.query.delete()
        ext.db.session.add(Setting(key="demo_mode", value=False))
        ext.db.session.add(Setting(key="attendance_rules", value={
            "class_start": "00:00",
            "half_day_limit": "23:58",
            "absent_limit": "23:59",
            "class_end": "23:59"
        }))
        ext.db.session.add(Setting(key="verification_limits", value={
            "max_checkin_attempts": 4,
            "max_checkout_attempts": 10
        }))

        # Ensure seed head admin exists
        if Admin.query.filter_by(is_head_admin=True).count() == 0:
            head_admin = Admin(
                name="Head Admin",
                reg_no="123456",
                password_hash=ext.bcrypt.generate_password_hash("AdminPass@123").decode("utf-8"),
                is_head_admin=True,
                is_active=True
            )
            ext.db.session.add(head_admin)

        ext.db.session.commit()
        if ext.redis_client:
            try:
                ext.redis_client.flushdb()
            except Exception:
                pass

        yield ext.db
        ext.db.session.remove()
        ext.db.drop_all()


@pytest.fixture
def test_teacher(app, db_setup):
    """Creates a sample registered faculty member."""
    with app.app_context():
        teacher = Teacher(
            full_name="Dr. Alan Turing",
            email="alan.turing@college.edu",
            reg_no="FAC_CS_001",
            department="Computer Science",
            role="Professor",
            phone_no="9876543210",
            password_hash=ext.bcrypt.generate_password_hash("ValidPass@123").decode("utf-8"),
            locked_device_id="device_uuid_alan_phone",
            face_encoding=[0.05] * 512,  # Dummy 512-dim embedding
            is_active=True,
            setup_complete=True,
        )
        ext.db.session.add(teacher)
        ext.db.session.commit()
        return Teacher.query.filter_by(reg_no="FAC_CS_001").first()


@pytest.fixture
def teacher_token(app, test_teacher):
    with app.app_context():
        return create_access_token(identity=test_teacher.teacher_id)


@pytest.fixture
def test_admin(app, db_setup):
    """Creates a standard (non-head) admin."""
    with app.app_context():
        admin = Admin(
            name="Admin Bob",
            reg_no="ADMIN_BOB",
            password_hash=ext.bcrypt.generate_password_hash("AdminBob@123").decode("utf-8"),
            is_head_admin=False,
            is_active=True,
        )
        ext.db.session.add(admin)
        ext.db.session.commit()
        return Admin.query.filter_by(reg_no="ADMIN_BOB").first()


@pytest.fixture
def admin_token(app, test_admin):
    with app.app_context():
        if ext.redis_client:
            ext.redis_client.set("active_admin_session", "session_bob_active")
            ext.redis_client.set("active_admin_reg_no", test_admin.reg_no)
        return create_access_token(
            identity=f"admin:{test_admin.reg_no}",
            additional_claims={"session_id": "session_bob_active"}
        )


@pytest.fixture
def test_head_admin(app, db_setup):
    """Creates the Head Admin fixture."""
    with app.app_context():
        head = Admin.query.filter_by(is_head_admin=True).first()
        if not head:
            head = Admin(
                name="Chief Officer",
                reg_no="HEAD_001",
                password_hash=ext.bcrypt.generate_password_hash("HeadAdmin@123").decode("utf-8"),
                is_head_admin=True,
                is_active=True,
            )
            ext.db.session.add(head)
            ext.db.session.commit()
        return head


@pytest.fixture
def head_admin_token(app, test_head_admin):
    with app.app_context():
        if ext.redis_client:
            ext.redis_client.set("active_admin_session", "session_head_active")
            ext.redis_client.set("active_admin_reg_no", test_head_admin.reg_no)
        return create_access_token(
            identity=f"admin:{test_head_admin.reg_no}",
            additional_claims={"session_id": "session_head_active"}
        )
