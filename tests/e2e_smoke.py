#!/usr/bin/env python3
"""Automated local E2E smoke test: streams synthetic 1-Euro poses + JPEG video
over UDP to a live Godot 4 Hub instance under Xvfb and extracts a PNG frame.
"""

from __future__ import annotations

import math
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "vision"))

from vision_bridge import PoseSmoother, build_packet, encode_video_frame  # noqa: E402


def main() -> int:
    videos_dir = ROOT / "videos"
    videos_dir.mkdir(parents=True, exist_ok=True)
    avi_path = videos_dir / "e2e_hub.avi"
    png_path = videos_dir / "e2e_hub_frame.png"
    avi_path.unlink(missing_ok=True)
    png_path.unlink(missing_ok=True)

    stop_event = threading.Event()
    smoother = PoseSmoother()

    def udp_sender() -> None:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        t0 = time.monotonic()
        while not stop_event.is_set():
            elapsed = time.monotonic() - t0
            p0_x = 0.30 + 0.06 * math.sin(elapsed * 2.2)
            p1_x = 0.70 + 0.06 * math.cos(elapsed * 2.0)
            players = smoother.smooth(
                [
                    {
                        "id": 0,
                        "head": [p0_x, 0.28],
                        "left_hand": [p0_x - 0.12, 0.48 + 0.10 * math.sin(elapsed * 3.0)],
                        "right_hand": [p0_x + 0.12, 0.44 + 0.10 * math.cos(elapsed * 3.0)],
                        "left_foot": [p0_x - 0.05, 0.85],
                        "right_foot": [p0_x + 0.05, 0.85],
                    },
                    {
                        "id": 1,
                        "head": [p1_x, 0.30],
                        "left_hand": [p1_x - 0.11, 0.50],
                        "right_hand": [p1_x + 0.11, 0.46],
                        "left_foot": [p1_x - 0.05, 0.85],
                        "right_foot": [p1_x + 0.05, 0.85],
                    },
                ],
                now_sec=time.monotonic(),
            )
            sock.sendto(build_packet(players, int(elapsed * 1000) + 1), ("127.0.0.1", 4242))

            # Synthetic gradient camera frame (320x180)
            frame = np.zeros((180, 320, 3), dtype=np.uint8)
            frame[:, :, 0] = 40
            frame[:, :, 1] = 60
            frame[:, :, 2] = 95
            jpg = encode_video_frame(frame, width=320, height=180, quality=50)
            sock.sendto(jpg, ("127.0.0.1", 4243))
            time.sleep(1.0 / 20.0)
        sock.close()

    sender = threading.Thread(target=udp_sender, daemon=True)
    sender.start()

    cmd = [
        "xvfb-run",
        "-a",
        "-s",
        "-screen 0 1280x720x24",
        "godot4",
        "--path",
        str(ROOT),
        "--write-movie",
        str(avi_path),
        "--fixed-fps",
        "30",
        "--quit-after",
        "90",
    ]
    proc = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True)
    stop_event.set()
    sender.join(timeout=1.0)

    if proc.returncode != 0 or not avi_path.exists():
        print("E2E Godot run failed:", proc.stderr)
        return 1

    # Extract frame 60 as PNG for visual inspection
    ff = subprocess.run(
        ["ffmpeg", "-y", "-i", str(avi_path), "-vf", "select=eq(n\\,60)", "-vframes", "1", str(png_path)],
        capture_output=True,
        text=True,
    )
    avi_path.unlink(missing_ok=True)
    if ff.returncode != 0 or not png_path.exists():
        print("ffmpeg frame extract failed:", ff.stderr)
        return 1

    print(f"[e2e_smoke] OK -> {png_path} ({png_path.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
