"""
GeoFace Faculty Authentication System - Background Scheduler
"""

from apscheduler.schedulers.background import BackgroundScheduler
from apscheduler.triggers.cron import CronTrigger
from datetime import datetime, date
import logging

from .extensions import db
from .models.teacher import Teacher
from .models.attendance import AttendanceLog

logger = logging.getLogger(__name__)

def mark_absent_teachers(app):
    """
    Scans all active teachers at the end of the day.
    Delegates to the unified auto-absent logic in admin.py to maintain a single source of truth.
    """
    from .routes.admin import run_auto_absent_job
    res = run_auto_absent_job(app)
    logger.info(f"Scheduled auto-absent execution complete: {res}")

def init_scheduler(app):
    """Initialize and start the background scheduler."""
    scheduler = BackgroundScheduler(daemon=True)
    
    # Schedule the job to run every day at 17:00 (5:00 PM) server time
    scheduler.add_job(
        func=mark_absent_teachers,
        args=[app],
        trigger=CronTrigger(hour=17, minute=0),
        id="auto_absent_marker",
        replace_existing=True
    )
    
    scheduler.start()
    logger.info("APScheduler initialized. Auto-absent marker scheduled for 17:00 daily.")
    return scheduler
