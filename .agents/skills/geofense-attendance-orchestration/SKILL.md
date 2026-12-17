---
name: geofense-attendance-orchestration
description: >-
  GeoFense Multi-Tier Verification Pipeline & Teacher Portal Sync skill. Use when coordinating
  GPS geofence, Bluetooth witness mesh, face verification, and real-time attendance ledger synchronization.
---

# GeoFense Multi-Tier Attendance Orchestration

Architecture and operational runbook for the unified multi-factor attendance verification pipeline.

## 1. 4-Tier Verification Architecture

Every attendance check-in must sequentially satisfy all 4 verification barriers:

```mermaid
flowchart TD
    L1[Layer 1: GPS Geofence Anchor] -->|Pass| L2[Layer 2: BLE Peer Mesh Witness]
    L2 -->|Pass| L3[Layer 3: Ultrasonic Air-Gap Code]
    L3 -->|Pass| L4[Layer 4: 3D Face Biometric Match]
    L4 --> Verified[Attendance Ledger Recorded]
```

1. **Layer 1 (Campus Geofence)**: Confirms device is physically within the campus coordinate polygon.
2. **Layer 2 (BLE Peer Mesh)**: Confirms device is co-located with nearby classmates via mutual Bluetooth scanning.
3. **Layer 3 (Acoustic Demodulation)**: Confirms device is inside the specific lecture room by capturing the rotating ultrasonic token.
4. **Layer 4 (3D Facial Biometrics)**: Confirms the enrolled student is holding the device using ArcFace embeddings.

## 2. Real-Time Teacher Portal Sync

- Real-time attendance ledger displays live roster status: `Verified In-Room`, `Corridor Outlier`, `Waiting Face`, `Resting/Absent`.
- Teacher override capabilities allow manual exception handling with cryptographic audit logging.
