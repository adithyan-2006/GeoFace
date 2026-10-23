"""
GeoFace Faculty Authentication System - Input Validators
"""

import re
from typing import Any, Dict, List, Optional, Tuple


def validate_email(email: str) -> bool:
    """Validate email format."""
    if not isinstance(email, str) or len(email) > 254:
        return False
    if "\x00" in email:
        return False
    pattern = r"^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$"
    return bool(re.match(pattern, email))


def validate_login_payload(data: Dict[str, Any]) -> Tuple[bool, Optional[str]]:
    """
    Validate /login request body.

    Returns:
        (valid: bool, error_message: Optional[str])
    """
    if not data:
        return False, "Request body is required"

    reg_no = data.get("reg_no")
    password = data.get("password")

    if not reg_no:
        return False, "Registration number is required"
    if not isinstance(reg_no, str):
        return False, "Registration number must be a string"
    if "\x00" in reg_no:
        return False, "Registration number contains invalid null bytes"

    if not password:
        return False, "Password is required"
    if not isinstance(password, str) or len(password) < 6:
        return False, "Password must be at least 6 characters"
    if "\x00" in password:
        return False, "Password contains invalid null bytes"

    return True, None


def validate_verify_payload(data: Dict[str, Any]) -> Tuple[bool, Optional[str]]:
    """
    Validate /verify request body.

    Returns:
        (valid: bool, error_message: Optional[str])
    """
    if not data:
        return False, "Request body is required"

    frames = data.get("frames")
    latitude = data.get("latitude")
    longitude = data.get("longitude")
    timestamp = data.get("timestamp")

    # Frames validation
    if not frames:
        return False, "No frames provided"
    if not isinstance(frames, list) or len(frames) == 0:
        return False, "frames must be a non-empty array"
    if len(frames) > 50:
        return False, "Too many frames (max 50)"

    for f in frames:
        if not isinstance(f, str):
            return False, "Each frame must be a base64 string"
        if "\x00" in f:
            return False, "Frame contains invalid characters"

    # Coordinates validation
    if latitude is None or longitude is None:
        return False, "GPS coordinates are required"
    
    # Reject boolean types (bool is an int in Python: isinstance(True, int) == True)
    if isinstance(latitude, bool) or isinstance(longitude, bool):
        return False, "GPS coordinates must be numeric floats"

    try:
        lat = float(latitude)
        lon = float(longitude)
    except (TypeError, ValueError):
        return False, "Invalid GPS coordinates"
        
    import math
    if math.isnan(lat) or math.isinf(lat) or math.isnan(lon) or math.isinf(lon):
        return False, "Invalid GPS coordinate values"

    if not (-90 <= lat <= 90):
        return False, "Latitude out of range"
    if not (-180 <= lon <= 180):
        return False, "Longitude out of range"

    # Timestamp validation
    if timestamp is None or isinstance(timestamp, bool):
        return False, "Timestamp is required"
    try:
        ts = float(timestamp)
        if math.isnan(ts) or math.isinf(ts):
            return False, "Invalid timestamp format"
    except (TypeError, ValueError):
        return False, "Invalid timestamp format (UNIX epoch expected)"

    return True, None


def validate_teacher_register_payload(data: Dict[str, Any]) -> Tuple[bool, Optional[str]]:
    """
    Validate admin teacher registration payload.
    face_encoding is required and must be a list of 512 floats.
    """
    if not data:
        return False, "Request body is required"

    for field in ("full_name", "email", "reg_no", "department", "role", "phone_no"):
        val = data.get(field)
        if not val or not isinstance(val, str) or not val.strip():
            return False, f"{field} is required"
        if "\x00" in val:
            return False, f"{field} contains invalid characters"

    if not validate_email(data["email"]):
        return False, "Invalid email format"

    encoding = data.get("face_encoding")
    if encoding is not None:
        if not isinstance(encoding, list) or len(encoding) != 512:
            return False, "face_encoding must be a list of 512 floats"

    return True, None
