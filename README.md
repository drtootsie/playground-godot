# Living Room Playground (DIY Nex Playground)

A full-body & hand-tracking party game hub built with **Godot 4.8 (GL Compatibility)** and a **Python OpenCV + MediaPipe** pose bridge. Plays on your TV via **HDMI** or natively on **Google TV** over Wi-Fi/LAN.

## Included Games
1. **Fruit Slice** — Wave your hands fast to slice flying fruit combos, build 3x–5x streaks, and dodge bombs!
2. **Keepy Uppy** — Bounce balloons using your hands, head, knees, or feet! Milestones spawn extra balloons.
3. **Star Catcher** — Catch golden stars & comets with your hands and head while dodging red meteors!
4. **Floor Is Lava** — Hop to safe rocks and jump over rising lava waves while grabbing Ice Gems!
5. **Pup Rescue Patrol** — Rotate through Blaze's Fire Hose Splash, Dash's Parachute Kitten Rescue, and Rubble's Boulder Smash!

## Live Kids-on-TV Mirror
The vision bridge streams mirrored JPEG frames over UDP port `4243` alongside pose tracking (`4242`), so your kids see themselves **live on the TV screen** behind every game (toggleable via **TV Mirror: ON/OFF** in the Hub).

## Quick Start (HDMI to TV or Desktop)
1. Start the USB webcam pose bridge:
   ```bash
   python3 vision/vision_bridge.py
   ```
   *(First run automatically downloads `pose_landmarker_lite.task` into `vision/models/`.)*
2. Launch the Godot Hub:
   ```bash
   godot4 --path .
   ```
3. **No camera handy?** Move your mouse (or connect 1–2 Xbox/Bluetooth controllers) — the Hub and every game work with **Mouse + Gamepad fallback** automatically!

## Running on Google TV (LAN Mode)
1. Export the **Android Google TV** preset (`export_presets.cfg`) and install `build/android/playground_godot_tv.apk` onto your Google TV (`adb install -r ...`).
2. Launch **Living Room Playground** on the TV and open **Camera Setup** to see the TV's local IP (or check Google TV Network Settings).
3. On your laptop/mini-PC with the USB webcam plugged in, stream poses to the TV:
   ```bash
   python3 vision/vision_bridge.py --host <GOOGLE_TV_IP> --port 4242 --no-preview
   ```

## Tests
- **Python vision unit tests:**
  ```bash
  python3 -m unittest discover -s vision -p "test_*.py"
  ```
- **Godot headless tests:**
  ```bash
  godot4 --headless --path . --script res://tests/test_runner.gd
  ```
