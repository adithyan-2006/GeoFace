"""
GeoFace Faculty Authentication System - Frame Processing Service
(Powered by InsightFace)
"""

from __future__ import annotations

import base64
import logging
from typing import List, Optional, Tuple, Dict

import cv2
import numpy as np
from insightface.app import FaceAnalysis

logger = logging.getLogger(__name__)

# Initialize the face analysis model globally with only necessary modules for ultra-fast verification
try:
    face_app = FaceAnalysis(
        name='buffalo_l',
        root='/app/models',
        providers=['CPUExecutionProvider'],
        allowed_modules=['detection', 'recognition']
    )
    face_app.prepare(ctx_id=0, det_size=(320, 320))
except Exception as e:
    logger.error(f"Failed to initialize InsightFace model: {e}")
    face_app = None

def decode_frame(b64_string: str) -> Optional[np.ndarray]:
    """Decode base64 JPEG string into OpenCV BGR image."""
    try:
        if "," in b64_string:
            b64_string = b64_string.split(",", 1)[1]
        image_bytes = base64.b64decode(b64_string)
        nparr = np.frombuffer(image_bytes, dtype=np.uint8)
        return cv2.imdecode(nparr, cv2.IMREAD_COLOR)
    except Exception as exc:
        logger.warning("decode_frame failed: %s", exc)
        return None

def process_frames(
    b64_frames: List[str],
    max_frames: int = 25,
) -> Tuple[
    List[Optional[np.ndarray]],
    List[Optional[List[float]]],
    List[Optional[Dict[str, List[Tuple[int, int]]]]],
    List[Optional[List[float]]],
    int,
    bool,
    int,
]:
    """
    Process frames using InsightFace for recognition, landmarks, and multi-face guardrails.
    Returns:
        (images, encodings_seq, landmarks_seq, bboxes_seq, face_count, multiple_faces_detected, max_faces_in_frame)
    """
    frames = b64_frames[:max_frames]
    
    images: List[Optional[np.ndarray]] = []
    encodings_seq: List[Optional[List[float]]] = []
    landmarks_seq: List[Optional[Dict[str, List[Tuple[int, int]]]]] = []
    bboxes_seq: List[Optional[List[float]]] = []
    face_count = 0
    multi_face_count = 0
    max_faces_in_frame = 0

    if face_app is None:
        logger.error("FaceAnalysis app is not initialized.")
        return [], [], [], [], 0, False, 0

    for b64 in frames:
        image = decode_frame(b64)
        if image is None:
            images.append(None)
            encodings_seq.append(None)
            landmarks_seq.append(None)
            bboxes_seq.append(None)
            continue

        images.append(image)

        try:
            # InsightFace expects BGR images (which is cv2 default)
            faces = face_app.get(image)
            
            if not faces:
                encodings_seq.append(None)
                landmarks_seq.append(None)
                bboxes_seq.append(None)
                continue

            # Multi-face guardrail: filter real faces by confidence (det_score >= 0.40)
            valid_faces = [
                f for f in faces
                if f.det_score is not None and float(f.det_score) >= 0.40
            ]

            num_valid = len(valid_faces)
            if num_valid > max_faces_in_frame:
                max_faces_in_frame = num_valid

            if num_valid > 1:
                multi_face_count += 1
                logger.warning(
                    "Security guardrail triggered: %d faces detected in frame (multiple faces forbidden)",
                    num_valid
                )
                # Mark as multi-face; do not authenticate ambiguous multi-face frame
                encodings_seq.append(None)
                landmarks_seq.append(None)
                bboxes_seq.append(None)
                continue

            if num_valid == 0:
                encodings_seq.append(None)
                landmarks_seq.append(None)
                bboxes_seq.append(None)
                continue

            # Exactly one valid face in frame
            face = valid_faces[0]
            det_score = float(face.det_score) if face.det_score is not None else 0.0
            if det_score < 0.50:
                logger.debug(
                    "Frame rejected: det_score %.3f < 0.50 (low-quality face)",
                    det_score
                )
                encodings_seq.append(None)
                landmarks_seq.append(None)
                bboxes_seq.append(None)
                continue

            # Guardrail: minimum face bounding box size (reject tiny background artifacts)
            if face.bbox is not None:
                x1, y1, x2, y2 = face.bbox
                face_w = x2 - x1
                face_h = y2 - y1
                if face_w < 36 or face_h < 36:
                    logger.debug("Frame rejected: face bbox too small (%dx%d)", face_w, face_h)
                    encodings_seq.append(None)
                    landmarks_seq.append(None)
                    bboxes_seq.append(None)
                    continue

            face_count += 1
            
            # Get 512-d encodings
            if face.embedding is not None:
                encodings_seq.append(face.embedding.tolist())
            else:
                encodings_seq.append(None)

            # Get 5 landmarks (kps is 5x2 array)
            if face.kps is not None:
                kps = face.kps.astype(int)
                landmarks = {
                    'left_eye': [(kps[0][0], kps[0][1])],
                    'right_eye': [(kps[1][0], kps[1][1])],
                    'nose_bridge': [(kps[2][0], kps[2][1])],
                    'left_mouth': [(kps[3][0], kps[3][1])],
                    'right_mouth': [(kps[4][0], kps[4][1])]
                }
                landmarks_seq.append(landmarks)
            else:
                landmarks_seq.append(None)

            if face.bbox is not None:
                bboxes_seq.append(face.bbox.tolist())
            else:
                bboxes_seq.append(None)

        except Exception as exc:
            logger.error("InsightFace processing failed: %s", exc)
            encodings_seq.append(None)
            landmarks_seq.append(None)
            bboxes_seq.append(None)

    multiple_faces_detected = multi_face_count > 0
    return (
        images,
        encodings_seq,
        landmarks_seq,
        bboxes_seq,
        face_count,
        multiple_faces_detected,
        max_faces_in_frame,
    )

def compare_encodings(
    encodings: List[Optional[List[float]]],
    expected_teacher_encoding: List[float],
    threshold: float = 0.70,
) -> Tuple[bool, float]:
    """
    Check if the expected teacher encoding matches any of the frame encodings.
    Uses Euclidean distance on normalized embeddings.
    """
    best_distance = float('inf')
    matched = False

    if isinstance(expected_teacher_encoding, str):
        try:
            import json
            expected_teacher_encoding = json.loads(expected_teacher_encoding)
        except Exception:
            pass

    if not expected_teacher_encoding or len(expected_teacher_encoding) != 512:
        return False, 2.0

    expected_np = np.array(expected_teacher_encoding)
    norm = np.linalg.norm(expected_np)
    if norm > 0:
        expected_np = expected_np / norm

    for enc in encodings:
        if enc is None:
            continue
        
        enc_np = np.array(enc)
        norm_enc = np.linalg.norm(enc_np)
        if norm_enc > 0:
            enc_np = enc_np / norm_enc
        
        # Calculate Euclidean distance
        distance = float(np.linalg.norm(expected_np - enc_np))
        
        if distance < best_distance:
            best_distance = distance
            
        if distance <= threshold:
            matched = True

    return matched, round(best_distance, 4) if best_distance != float('inf') else 2.0

def check_face_blur(face_crop: np.ndarray, threshold: float = 45.0) -> Tuple[bool, float]:
    """
    Check if face crop is blurry using Laplacian variance.
    Returns (is_sharp, variance_score).
    """
    if face_crop is None or face_crop.size == 0:
        return False, 0.0
    gray = cv2.cvtColor(face_crop, cv2.COLOR_BGR2GRAY) if len(face_crop.shape) == 3 else face_crop
    variance = float(cv2.Laplacian(gray, cv2.CV_64F).var())
    return variance >= threshold, variance


def check_face_lighting(
    face_crop: np.ndarray,
    min_mean: float = 40.0,
    max_mean: float = 235.0,
    max_symmetry_diff: float = 65.0
) -> Tuple[bool, Optional[str], Optional[str]]:
    """
    Check if face has adequate and reasonably uniform lighting.
    Returns (is_good_lighting, error_code, error_message).
    """
    if face_crop is None or face_crop.size == 0:
        return False, "INVALID_CROP", "Cannot evaluate face lighting."
    gray = cv2.cvtColor(face_crop, cv2.COLOR_BGR2GRAY) if len(face_crop.shape) == 3 else face_crop
    mean_val = float(np.mean(gray))

    if mean_val < min_mean:
        return False, "POOR_LIGHTING", "Lighting is too dark. Please take photo in a brightly lit area."
    if mean_val > max_mean:
        return False, "OVEREXPOSED", "Lighting is too bright or overexposed. Avoid direct glare or harsh backlight."

    # Bilateral illumination symmetry (left half vs right half)
    h, w = gray.shape
    if w >= 24:
        mid_x = w // 2
        left_mean = float(np.mean(gray[:, :mid_x]))
        right_mean = float(np.mean(gray[:, mid_x:]))
        if abs(left_mean - right_mean) > max_symmetry_diff:
            return False, "UNEVEN_LIGHTING", "Uneven lighting detected. Please face the light source directly to avoid harsh shadows."

    return True, None, None


def check_face_pose(kps: np.ndarray) -> Tuple[bool, Optional[str], Optional[str]]:
    """
    Check head pose using 5-point facial landmarks [left_eye, right_eye, nose, left_mouth, right_mouth].
    Enforces passport-quality frontal portrait (roll, yaw, pitch).
    Returns (is_frontal, error_code, error_message).
    """
    if kps is None or len(kps) < 5:
        return True, None, None  # Cannot evaluate without landmarks

    try:
        left_eye, right_eye, nose, left_mouth, right_mouth = kps[:5]

        # 1. Roll angle (head tilting sideways)
        dx = float(right_eye[0] - left_eye[0])
        dy = float(right_eye[1] - left_eye[1])
        roll_deg = abs(np.degrees(np.arctan2(dy, dx)))
        if roll_deg > 16.0:
            return False, "HEAD_TILTED", "Head is tilted sideways. Please keep your head upright."

        # 2. Yaw ratio (looking left or right)
        eye_dist = dx if dx > 0 else 1.0
        nose_ratio = float(nose[0] - left_eye[0]) / eye_dist
        # Perfectly frontal is around 0.50. Reject if outside [0.32, 0.68]
        if nose_ratio < 0.32 or nose_ratio > 0.68:
            return False, "HEAD_TURNED", "Please look directly at the camera without turning your head sideways."

        # 3. Pitch ratio (chin up / looking down)
        eye_mid_y = float(left_eye[1] + right_eye[1]) / 2.0
        mouth_mid_y = float(left_mouth[1] + right_mouth[1]) / 2.0
        upper_h = float(nose[1] - eye_mid_y)
        lower_h = float(mouth_mid_y - nose[1])
        if upper_h > 0 and lower_h > 0:
            pitch_ratio = upper_h / lower_h
            if pitch_ratio < 0.40 or pitch_ratio > 2.0:
                return False, "HEAD_PITCHED", "Please hold camera level with your face (do not tilt head up or down)."

        return True, None, None
    except Exception:
        return True, None, None


def check_face_framing(
    img_shape: Tuple[int, int, ...],
    bbox: np.ndarray,
    min_size: int = 55,
    min_area_ratio: float = 0.05,
    max_area_ratio: float = 0.88,
    min_margin: int = 6,
) -> Tuple[bool, Optional[str], Optional[str]]:
    """
    Check if face is well-framed in image.
    Returns (is_well_framed, error_code, error_message).
    """
    img_h, img_w = img_shape[:2]
    x1, y1, x2, y2 = bbox
    face_w = x2 - x1
    face_h = y2 - y1

    if face_w < min_size or face_h < min_size:
        return False, "FACE_TOO_SMALL", "Face is too small in the frame. Please move closer to the camera."

    face_area = face_w * face_h
    img_area = img_w * img_h
    area_ratio = face_area / img_area if img_area > 0 else 0

    if area_ratio < min_area_ratio:
        return False, "FACE_TOO_FAR", "Face is too far from the camera. Please move closer."
    if area_ratio > max_area_ratio:
        return False, "FACE_TOO_CLOSE", "Face is too close to the camera. Please move slightly back."

    # Check boundaries (clipped face)
    if x1 < min_margin or y1 < min_margin or x2 > (img_w - min_margin) or y2 > (img_h - min_margin):
        return False, "FACE_CLIPPED", "Face is partially cut off at the edge. Please center your full face in the frame."

    return True, None, None


def enroll_face(
    b64_image: str,
) -> Tuple[Optional[List[float]], Optional[str], Optional[str]]:
    """
    Enroll a single face with strict biometric quality, pose, lighting, and multi-face guardrails.
    Returns:
        (encoding, error_code, error_message)
    """
    image = decode_frame(b64_image)
    if image is None:
        return None, "DECODE_ERROR", "Failed to decode the provided face image."

    if face_app is None:
        logger.error("FaceAnalysis app is not initialized.")
        return None, "MODEL_NOT_READY", "Face recognition model is not loaded. Contact administrator."

    try:
        faces = face_app.get(image)
        if not faces:
            return None, "NO_FACE", "No face detected in the image. Please ensure your face is clearly visible."

        # Filter valid confident faces
        valid_faces = [
            f for f in faces
            if f.det_score is not None and float(f.det_score) >= 0.40
        ]

        if len(valid_faces) == 0:
            return None, "NO_FACE", "No clear face detected in the image. Please take a clearer photo in good lighting."

        if len(valid_faces) > 1:
            logger.warning("Enrollment rejected: %d faces detected in enrollment image", len(valid_faces))
            return (
                None,
                "MULTIPLE_FACES",
                f"Multiple faces detected ({len(valid_faces)} faces found). Only one person is allowed in the photo."
            )

        face = valid_faces[0]
        det_score = float(face.det_score) if face.det_score is not None else 0.0
        if det_score < 0.55:
            return (
                None,
                "LOW_QUALITY",
                f"Face detection confidence is too low ({det_score:.2f} < 0.55). Please upload a clear passport-style portrait."
            )

        # ── Quality Gate 1: Framing & Bounding Box Size ───────────────────────
        if face.bbox is not None:
            frame_ok, frame_err, frame_msg = check_face_framing(image.shape, face.bbox)
            if not frame_ok:
                return None, frame_err, frame_msg

            # Extract face crop for blur & lighting evaluation
            ih, iw = image.shape[:2]
            bx1, by1, bx2, by2 = [int(v) for v in face.bbox]
            mx = max(2, int((bx2 - bx1) * 0.08))
            my = max(2, int((by2 - by1) * 0.08))
            cx1 = max(0, bx1 - mx)
            cy1 = max(0, by1 - my)
            cx2 = min(iw, bx2 + mx)
            cy2 = min(ih, by2 + my)
            face_crop = image[cy1:cy2, cx1:cx2]

            # ── Quality Gate 2: Sharpness / Blur Detection ────────────────────
            sharp_ok, var_score = check_face_blur(face_crop, threshold=40.0)
            if not sharp_ok:
                return (
                    None,
                    "FACE_BLURRY",
                    f"Photo is too blurry or out of focus. Please hold the camera steady and take a sharper portrait."
                )

            # ── Quality Gate 3: Lighting & Exposure Quality ───────────────────
            light_ok, light_err, light_msg = check_face_lighting(face_crop)
            if not light_ok:
                return None, light_err, light_msg

        # ── Quality Gate 4: Head Pose Geometry (Roll, Yaw, Pitch) ─────────────
        if getattr(face, 'kps', None) is not None:
            pose_ok, pose_err, pose_msg = check_face_pose(face.kps)
            if not pose_ok:
                return None, pose_err, pose_msg

        # ── Quality Gate 5: Biometric Feature Vector ──────────────────────────
        if face.embedding is None:
            return None, "LOW_QUALITY", "Could not extract biometric facial features. Please try another photo."

        return face.embedding.tolist(), None, None

    except Exception as exc:
        logger.error("Face enrollment failed: %s", exc)
        return None, "SYSTEM_ERROR", f"Face processing error: {exc}"


def add_face_to_collection(
    b64_image: str,
) -> Optional[List[float]]:
    """
    Enroll a new face (backward-compatible wrapper around enroll_face).
    Returns the 512-d encoding or None.
    """
    encoding, err_code, err_msg = enroll_face(b64_image)
    if err_code:
        logger.warning("add_face_to_collection rejected: [%s] %s", err_code, err_msg)
    return encoding


def evaluate_pre_scan_frame(b64_frame: str) -> Dict[str, Any]:
    """
    Robust real-time evaluation of a single pre-scan frame.
    Checks:
      1. Lighting & exposure (rejects dark rooms < 55 mean brightness, low contrast < 18 std, or overexposure > 235)
      2. Face detection & count (strictly 1 face required, rejects multiple faces)
      3. Face centering & scale (face centered in circular guide: 30-70% H, 20-70% V, area 6-80%)
      4. Head pose geometry (frontal pose: yaw, pitch, roll within bounds)
    """
    default_res = {
        "face_detected": False,
        "good_lighting": False,
        "face_centered": False,
        "facing_camera": False,
        "single_face": False,
        "multiple_faces": False,
        "face_count": 0,
        "all_good": False,
        "hint": "Position your face in the camera circle"
    }

    image = decode_frame(b64_frame)
    if image is None:
        default_res["hint"] = "Unable to process camera frame"
        return default_res

    # 1. Full-frame illumination & contrast evaluation
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    frame_mean = float(np.mean(gray))
    frame_std = float(np.std(gray))

    lighting_ok = True
    lighting_hint = None

    if frame_mean < 55.0:
        lighting_ok = False
        lighting_hint = "Too dark — move to a brighter, evenly-lit area"
    elif frame_mean > 235.0:
        lighting_ok = False
        lighting_hint = "Too bright — avoid direct glare"
    elif frame_std < 18.0:
        lighting_ok = False
        lighting_hint = "Low contrast — ensure face is lit"

    # 1b. Sharpness & blur evaluation via Laplacian variance
    laplacian_var = float(cv2.Laplacian(gray, cv2.CV_64F).var())
    clarity_ok = True
    clarity_hint = None
    if laplacian_var < 35.0:
        clarity_ok = False
        clarity_hint = "Too blurry — hold the camera steady"

    if face_app is None:
        default_res["good_lighting"] = lighting_ok
        default_res["hint"] = lighting_hint or "Face model initializing..."
        return default_res

    try:
        faces = face_app.get(image)
        valid_faces = [
            f for f in faces
            if getattr(f, 'det_score', None) is not None and float(f.det_score) >= 0.40
        ]

        num_faces = len(valid_faces)
        if num_faces == 0:
            return {
                "face_detected": False,
                "good_lighting": lighting_ok,
                "face_centered": False,
                "facing_camera": False,
                "single_face": False,
                "multiple_faces": False,
                "face_count": 0,
                "all_good": False,
                "hint": lighting_hint or "Position your face in the camera circle"
            }

        if num_faces > 1:
            return {
                "face_detected": True,
                "good_lighting": lighting_ok,
                "face_centered": False,
                "facing_camera": False,
                "single_face": False,
                "multiple_faces": True,
                "face_count": num_faces,
                "all_good": False,
                "hint": f"Multiple faces detected ({num_faces})! Only 1 person allowed"
            }

        # Exactly 1 valid face
        face = valid_faces[0]
        det_score = float(face.det_score or 0.0)
        if det_score < 0.50:
            return {
                "face_detected": True,
                "good_lighting": lighting_ok,
                "face_centered": False,
                "facing_camera": False,
                "single_face": True,
                "multiple_faces": False,
                "face_count": 1,
                "all_good": False,
                "hint": lighting_hint or "Move closer and face the camera directly"
            }

        # 2. Framing & Centering evaluation
        ih, iw = image.shape[:2]
        x1, y1, x2, y2 = [float(v) for v in face.bbox]
        cx = ((x1 + x2) / 2.0) / iw
        cy = ((y1 + y2) / 2.0) / ih
        face_w = max(1.0, x2 - x1)
        face_h = max(1.0, y2 - y1)
        face_area_ratio = (face_w * face_h) / max(1.0, float(iw * ih))

        # Viewfinder circle centered at H: 50%, V: 45%
        face_centered = (0.30 <= cx <= 0.70) and (0.20 <= cy <= 0.70) and (0.06 <= face_area_ratio <= 0.80)

        centering_hint = None
        if not face_centered:
            if face_area_ratio < 0.06:
                centering_hint = "Move slightly closer to camera"
            elif face_area_ratio > 0.80:
                centering_hint = "Move slightly back from camera"
            elif cx < 0.30:
                centering_hint = "Move face to the right"
            elif cx > 0.70:
                centering_hint = "Move face to the left"
            elif cy < 0.20:
                centering_hint = "Move face down"
            elif cy > 0.70:
                centering_hint = "Move face up"
            else:
                centering_hint = "Keep face centered in circle"

        # 3. Face crop lighting & symmetry
        bx1 = max(0, int(x1))
        by1 = max(0, int(y1))
        bx2 = min(iw, int(x2))
        by2 = min(ih, int(y2))
        if bx2 > bx1 and by2 > by1:
            face_crop = image[by1:by2, bx1:bx2]
            f_light_ok, _, f_light_msg = check_face_lighting(face_crop, min_mean=55.0, max_mean=230.0, max_symmetry_diff=65.0)
            if not f_light_ok:
                lighting_ok = False
                lighting_hint = f_light_msg

        # 4. Head pose geometry (Roll, Yaw, Pitch)
        pose_ok = True
        pose_hint = None
        if getattr(face, 'kps', None) is not None:
            pose_ok, _, pose_msg = check_face_pose(face.kps)
            if not pose_ok:
                pose_hint = pose_msg

        all_good = bool(lighting_ok and face_centered and pose_ok)

        # Select most actionable user hint
        if not lighting_ok:
            final_hint = lighting_hint
        elif not face_centered:
            final_hint = centering_hint
        elif not pose_ok:
            final_hint = pose_hint or "Face the camera without tilting"
        else:
            final_hint = "Face aligned ✓"

        return {
            "face_detected": True,
            "good_lighting": lighting_ok,
            "face_centered": face_centered,
            "facing_camera": pose_ok,
            "single_face": True,
            "multiple_faces": False,
            "face_count": 1,
            "all_good": all_good,
            "hint": final_hint
        }
    except Exception as exc:
        logger.error("evaluate_pre_scan_frame failed: %s", exc)
        default_res["good_lighting"] = lighting_ok
        default_res["hint"] = lighting_hint or "Analyzing facial features..."
        return default_res
