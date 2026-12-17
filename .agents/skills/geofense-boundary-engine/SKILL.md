---
name: geofense-boundary-engine
description: >-
  GeoFense High-Precision GPS Boundary & Geofence Engine skill. Use when calculating polygon containment,
  ray-casting algorithms, Haversine/Vincenty distance geodesics, corridor exclusion buffers, and anti-mock GPS detection.
---

# GeoFense High-Precision GPS Boundary Engine

Technical runbook for configuring and auditing spatial GPS geofence boundaries for campus perimeter validation.

## 1. Geodesic Distance & Geofence Invariants

- **Haversine Geodesic Formulation**:
  $$d = 2R \arcsin\left(\sqrt{\sin^2\left(\frac{\Delta \phi}{2}\right) + \cos(\phi_1)\cos(\phi_2)\sin^2\left(\frac{\Delta \lambda}{2}\right)}\right)$$
  Where $R = 6,371,000\text{ meters}$.
- **Polygon Boundary Ray-Casting**:
  - Point-in-polygon algorithm tests how many times a ray shooting from the student coordinate intersects classroom/campus polygon segments.
  - Odd number of intersections = inside boundary; even = outside.
- **Corridor & Reverse-Vector Exclusion**:
  - Buffer zones are placed along hallways outside classrooms to exclude students standing outside the door or looking through windows.

## 2. Anti-Mock Location & Telemetry Verification

- **Mock Provider Flags**: Detect `isFromMockProvider` or fake GPS apps on Android/iOS.
- **Speed & Altitude Jump Bounds**: Flag sudden teleportation (e.g., speed $> 50\text{ m/s}$ or instantaneous elevation shifts) as GPS spoofing anomalies.
- **Accuracy Radius Bar**: Only accept coordinates with GPS horizontal accuracy $\le 25\text{ meters}$.
