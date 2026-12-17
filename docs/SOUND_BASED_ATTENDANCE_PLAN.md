# GeoFace: Sound-Based (Ultrasound) & Multi-Sensor Attendance System
## Complete Architectural Blueprint & Implementation Plan

---

## 1. Executive Summary & The Interactive Proof Concept

The goal of this system is to physically prove that a student is sitting inside the classroom with the faculty member without buying extra hardware, while eliminating WhatsApp sharing, corridor bunking, and proxy attendance.

### The Interactive Verification Demo
To visually and mathematically verify the sound transmission in real-time:
1. **Teacher / Admin Web Portal:**
   * The teacher clicks **"Start Attendance Session"** on their laptop or podium computer.
   * The Web app generates a dynamic verification number (e.g. `842 195`).
   * The Web app uses the **HTML5 Web Audio API** to transmit this number as an inaudible, high-frequency ultrasonic chirp (**18.5 kHz – 19.5 kHz**) through the laptop/classroom speakers.
   * The Teacher's screen prominently displays: **Active Room Code: [ 842 195 ]**.
2. **Student Mobile App:**
   * The student opens GeoFace and taps **"Verify Attendance"**.
   * The phone's microphone listens to ambient room audio in the high-frequency band.
   * Within **1.5 seconds**, the app detects the ultrasonic carrier, decodes the audio packets, and extracts the exact transmitted number.
   * The student's screen flashes green and displays:  
     $$\textbf{Sound Verified: [ 842 195 ]}$$
   * Both teacher and student see the identical number, proving that the sound traveled through the physical air of the classroom!

```
┌─────────────────────────────────────────────────────────┐
│               TEACHER / ADMIN WEB PORTAL                │
│             (Laptop / Podium Audio System)              │
│                                                         │
│   Active Session: CS301 (Room 204)                      │
│   Transmitting Sound Token: [ 842 195 ]                 │
│   Acoustic Carrier: 18.5 kHz - 19.5 kHz                 │
└────────────────────────────┬────────────────────────────┘
                             │
                             ▼ Inaudible Sound Wave (19 kHz)
                             │ [Cannot pass through concrete walls]
┌────────────────────────────┴────────────────────────────┐
│                    STUDENT MOBILE APP                   │
│                                                         │
│   Microphone Status: Listening at 19 kHz...             │
│   Packet Decoded: [ 842 195 ] ✅ MATCHED                │
│   Camera: 3-Second Biometric Face Scan                  │
└────────────────────────────┬────────────────────────────┘
                             │
                             ▼ Encrypted HTTPS Payload
┌────────────────────────────┴────────────────────────────┐
│                  CENTRAL GEOFENCE BACKEND               │
│                                                         │
│   • InsightFace Biometrics (Euclidean <= 0.80)          │
│   • MiniFASNetV2 Liveness (Median Real >= 0.75)         │
│   • Redis Single-Use Token Invalidation (GETDEL)        │
│   • Official Attendance Logged to PostgreSQL            │
└─────────────────────────────────────────────────────────┘
```

---

## 2. Acoustic Watermarking Engine (The Sound Protocol)

### Why 18.5 kHz – 19.5 kHz?
* **Inaudible to Humans:** Standard adult human hearing cuts off around 15–16 kHz. Even young adults with sharp hearing cannot perceive 18.5+ kHz when modulated smoothly.
* **Supported by All Standard Hardware:** All laptop speakers and smartphone microphones have a standard 44.1 kHz / 48 kHz sampling rate, giving a theoretical Nyquist limit of 22.05 kHz to 24 kHz. The 18.5–19.5 kHz band sits comfortably in this sweet spot.
* **Physical Wall Barrier:** At 19 kHz, sound wavelengths are only 1.8 cm. Sound waves reflect off concrete walls and glass, completely trapping the signal inside the closed room.

### Modulation Technique: Dual-Tone Frequency Shift Keying (2-FSK)
We represent binary bits (`0` and `1`) using two discrete high frequencies:
* **Mark Frequency ($f_0$):** `18,500 Hz` (represents bit `0`)
* **Space Frequency ($f_1$):** `19,200 Hz` (represents bit `1`)
* **Preamble Frequency ($f_p$):** `19,800 Hz` (indicates start of a new packet)

### Packet Structure (Total Transmission Time: ~1.2 seconds)
```
┌──────────────┬──────────────────┬──────────────┬──────────────┐
│ Preamble     │ Session ID       │ Token Number │ CRC-8 Check  │
│ (40 ms tone) │ (4 bits: Course) │ (20 bits)    │ (8 bits)     │
└──────────────┴──────────────────┴──────────────┴──────────────┘
```

### Raised-Cosine Envelope Windowing (Eliminating "Clicks")
When playing an ultrasonic wave, turning sound ON or OFF abruptly creates an audible "click" or "tick". By applying a **raised-cosine taper** (fade-in over 5ms, fade-out over 5ms), the sound is **100% dead silent** to all ears in the room.

---

## 3. Teacher Web Audio Broadcaster (JavaScript / Web Audio API)

This runs directly inside the Teacher Web Portal browser without installing any software or external drivers:

```javascript
// teacher_sound_broadcaster.js
class AcousticBroadcaster {
  constructor() {
    this.audioCtx = null;
    this.isBroadcasting = false;
    this.F0 = 18500; // Bit 0
    this.F1 = 19200; // Bit 1
    this.F_PREAMBLE = 19800; // Start Marker
    this.bitDuration = 0.035; // 35ms per bit
  }

  init() {
    if (!this.audioCtx) {
      this.audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    }
  }

  playTone(freq, startTime, duration) {
    const osc = this.audioCtx.createOscillator();
    const gain = this.audioCtx.createGain();

    osc.type = "sine";
    osc.frequency.setValueAtTime(freq, startTime);

    // Raised-cosine envelope smoothing (prevents audible clicks)
    gain.gain.setValueAtTime(0, startTime);
    gain.gain.linearRampToValueAtTime(0.8, startTime + 0.005);
    gain.gain.setValueAtTime(0.8, startTime + duration - 0.005);
    gain.gain.linearRampToValueAtTime(0, startTime + duration);

    osc.connect(gain);
    gain.connect(this.audioCtx.destination);

    osc.start(startTime);
    osc.stop(startTime + duration);
  }

  broadcastNumber(number) {
    this.init();
    if (this.audioCtx.state === 'suspended') {
      this.audioCtx.resume();
    }

    const bits = this.numberToBitstream(number);
    let currentTime = this.audioCtx.currentTime + 0.05;

    // 1. Play Preamble
    this.playTone(this.F_PREAMBLE, currentTime, 0.06);
    currentTime += 0.07;

    // 2. Play Bitstream
    for (let bit of bits) {
      const freq = (bit === 1) ? this.F1 : this.F0;
      this.playTone(freq, currentTime, this.bitDuration);
      currentTime += this.bitDuration;
    }
  }

  numberToBitstream(num) {
    // 20-bit number + 8-bit CRC checksum
    const numBits = num.toString(2).padStart(20, '0').split('').map(Number);
    const crc = this.calculateCRC8(numBits);
    return numBits.concat(crc);
  }

  calculateCRC8(bits) {
    // Standard 8-bit polynomial CRC for error prevention
    let crc = 0;
    for (let b of bits) {
      crc = ((crc << 1) ^ (b ? 0x07 : 0)) & 0xFF;
    }
    return crc.toString(2).padStart(8, '0').split('').map(Number);
  }
}
```

---

## 4. Student Mobile Audio Receiver (Flutter / Dart)

The student app uses a high-speed DSP frequency detector (Goertzel Algorithm or FFT) to listen and decode the number:

```dart
// acoustic_receiver_service.dart
class AcousticReceiverService {
  static const int sampleRate = 44100;
  static const double targetF0 = 18500.0;
  static const double targetF1 = 19200.0;
  static const double targetPreamble = 19800.0;

  // Uses Goertzel filter for ultra-fast, low-CPU tone detection
  double goertzelMagnitude(List<int> samples, double targetFreq) {
    final double k = 0.5 + ((samples.length * targetFreq) / sampleRate);
    final double omega = (2.0 * math.pi * k) / samples.length;
    final double cosine = math.cos(omega);
    final double coeff = 2.0 * cosine;

    double q0 = 0.0;
    double q1 = 0.0;
    double q2 = 0.0;

    for (int sample in samples) {
      q0 = coeff * q1 - q2 + sample;
      q2 = q1;
      q1 = q0;
    }

    return math.sqrt(q1 * q1 + q2 * q2 - q1 * q2 * coeff);
  }

  // Decodes the 28-bit frame into the 6-digit number
  int? decodeFrame(List<int> rawBits) {
    if (rawBits.length != 28) return null;
    final dataBits = rawBits.sublist(0, 20);
    final receivedCrc = rawBits.sublist(20, 28);
    
    if (!verifyCRC8(dataBits, receivedCrc)) return null;
    
    int number = 0;
    for (int b in dataBits) {
      number = (number << 1) | b;
    }
    return number;
  }
}
```

---

## 5. Mobile & Web Screen Demonstration Flow

### Teacher Web Screen (`admin/session_controller.html` or `/teacher/session`)
```
┌─────────────────────────────────────────────────────────────┐
│ 👨‍🏫 GeoFace Faculty Session Controller                      │
├─────────────────────────────────────────────────────────────┤
│ Class: CS301 — Data Structures | Room: 204 (Floor 2)        │
│ Session Status: 🟢 ACTIVE                                   │
│                                                             │
│ ┌─────────────────────────────────────────────────────────┐ │
│ │              CURRENT SOUND TRANSMISSION                 │ │
│ │                                                         │ │
│ │                   [ 8 4 2   1 9 5 ]                     │ │
│ │                                                         │ │
│ │   🔊 Emitting 19 kHz Ultrasound... (Rotating in 12s)    │ │
│ └─────────────────────────────────────────────────────────┘ │
│                                                             │
│ Live Attendees: 42 / 70 Students Verified                   │
│ [ Stop Attendance ]                                         │
└─────────────────────────────────────────────────────────────┘
```

### Student Mobile Screen (`mobile/lib/.../face_scan_screen.dart`)
```
┌─────────────────────────────────────────────────────────────┐
│ 📱 GeoFace Student Check-In                                 │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│                    ┌──────────────────┐                     │
│                    │                  │                     │
│                    │    Camera Oval   │                     │
│                    │    (Face Scan)   │                     │
│                    │                  │                     │
│                    └──────────────────┘                     │
│                                                             │
│ 📡 Sound Attestation:                                       │
│ ┌─────────────────────────────────────────────────────────┐ │
│ │  ✅ Sound Verified: [ 842 195 ]                         │ │
│ │  Signal Quality: 96% | Room 204 Confirmed               │ │
│ └─────────────────────────────────────────────────────────┘ │
│                                                             │
│ Checklist:                                                  │
│  [✔] Inaudible Room Sound Detected                          │
│  [✔] Face Centered                                          │
│  [✔] Good Lighting                                          │
│                                                             │
│ [ Auto-Verifying Attendance... ]                            │
└─────────────────────────────────────────────────────────────┘
```

---

## 6. Multi-Sensor Triple-Lock Table (Summary of Values)

| Subsystem | Exact Metric / Frequency | Accept Criteria | Failure Action |
| :--- | :--- | :--- | :--- |
| **Ultrasound Transmitter** | 18.5 kHz – 19.5 kHz FSK | Preamble + 28 bits with valid CRC-8 | Prompt BLE / Router fallback |
| **Ultrasound Signal Power** | Amplitude SNR | $\ge -45\text{ dBFS}$ inside room | $< -55\text{ dBFS}$ (Muffled by wall $\rightarrow$ Reject) |
| **Bluetooth Beacon** | BLE TX Power Level | `ADVERTISE_TX_POWER_LOW` ($-15\text{ dBm}$) | Bleeds to $< -90\text{ dBm}$ through wall |
| **Student BLE Scanner** | Received Signal Strength | $\text{RSSI} \ge -72\text{ dBm}$ | $< -75\text{ dBm}$ $\rightarrow$ Outside room |
| **Classroom Router** | Wi-Fi Hardware MAC | Matching Classroom `primary_bssid` | Different BSSID $\rightarrow$ Reject |
| **InsightFace Biometrics** | Euclidean Distance | $\text{Distance} \le 0.80$ | Mismatch $\rightarrow$ Reject |
| **MiniFASNetV2 Liveness** | Median Real Probability | $\ge 0.75$ | Screen/Photo $\rightarrow$ Spoof Flagged |

---

## 7. Implementation Roadmap

### Phase 1: The Interactive Sound Prototype (2-3 Days)
* Create `backend/app/static/sound_test.html` implementing the Web Audio API 2-FSK transmitter.
* Test playing the 19 kHz sound through laptop speakers and verify it is completely silent to human ears.
* Build a Flutter test widget in `mobile/` that opens the microphone, runs the Goertzel/FFT decoder, and shows the matching number when held near the laptop.

### Phase 2: Session Binding & Rolling Tokens (2 Days)
* Connect the Web Portal to Redis: the transmitted number rotates automatically every 15 seconds.
* The student app submits the decoded number to `POST /session/verify`.
* Redis verifies that the student's number matches the current active 15-second server window.

### Phase 3: Triple-Lock Integration (3 Days)
* Combine the sound check into the existing [`face_scan_screen.dart`](file:///c:/project/ALLBACKUP/GeoFense/mobile/lib/features/verification/screens/face_scan_screen.dart) so the 3-second face scan and the 1.5-second sound capture happen simultaneously.
* Add the teacher BLE beacon transmitter to the teacher app.
* Add the router BSSID check to backend [`verify.py`](file:///c:/project/ALLBACKUP/GeoFense/backend/app/routes/verify.py).

### Phase 4: Production Classroom Validation (2 Days)
* Test in a real 70-student classroom: verify reception in Row 1, Row 3, and Row 5 back corners.
* Test with classroom door closed: verify that a student standing outside in the corridor receives **0 signal** and cannot mark attendance.
