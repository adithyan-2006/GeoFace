---
name: geofense-device-attestation
description: >-
  GeoFense Hardware Device Attestation & Anti-Proxy skill. Use when enforcing single-device hardware locks,
  UUID fingerprinting, multi-account device sharing prevention, and student account binding.
---

# GeoFense Hardware Device Attestation & Anti-Proxy

Security protocol for binding student identities to authenticated physical mobile hardware.

## 1. Single-Device Binding Invariants

- **Hardware UUID Fingerprint**:
  - Each mobile device generates an immutable cryptographic hardware signature combining device ID, screen density, CPU architecture, and secure enclave tokens.
  - Upon first login, the student account is locked to this `hardware_uuid_hash`.
- **Multi-Account Prevention**:
  - A physical device can only ever be bound to ONE active student registration number.
  - If Student B attempts to log in on Student A's phone, the backend rejects with HTTP 403 `DEVICE_ALREADY_BOUND_TO_ANOTHER_STUDENT`.
- **Admin Unbind Workflow**:
  - Device unbinding requires elevated teacher/admin authorization to prevent students from passing a phone around to clock in proxies.
