#!/usr/bin/env python3
"""Webcam-to-Godot UDP pose bridge using OpenCV and MediaPipe PoseLandmarker.

Streams normalized (0..1) mirrored player joint coordinates over UDP JSON to
Godot 4 (either locally via HDMI or over LAN to a Google TV).
"""

from __future__ import annotations

import argparse
import json
import os
import socket
import sys
import threading
import time
import urllib.request
from pathlib import Path
from typing import Any

MODEL_URLS = {
    "full": (
        "https://storage.googleapis.com/mediapipe-models/pose_landmarker/"
        "pose_landmarker_full/float16/latest/pose_landmarker_full.task"
    ),
    "lite": (
        "https://storage.googleapis.com/mediapipe-models/pose_landmarker/"
        "pose_landmarker_lite/float16/latest/pose_landmarker_lite.task"
    ),
}
MODELS_DIR = Path(__file__).resolve().parent / "models"
DEFAULT_MODEL_PATH = MODELS_DIR / "pose_landmarker_full.task"

# MediaPipe PoseLandmark indices
NOSE = 0
LEFT_ELBOW = 13
RIGHT_ELBOW = 14
LEFT_WRIST = 15
RIGHT_WRIST = 16
LEFT_INDEX = 19
RIGHT_INDEX = 20
LEFT_HIP = 23
RIGHT_HIP = 24
LEFT_KNEE = 25
RIGHT_KNEE = 26
LEFT_ANKLE = 27
RIGHT_ANKLE = 28


def clamp01(value: float) -> float:
    return max(0.0, min(1.0, float(value)))


def ensure_model(model_path: Path = DEFAULT_MODEL_PATH, tier: str = "full") -> Path:
    """Download the requested MediaPipe PoseLandmarker model if missing."""
    if model_path.exists() and model_path.stat().st_size > 100_000:
        return model_path
    model_path.parent.mkdir(parents=True, exist_ok=True)
    url = MODEL_URLS.get(tier, MODEL_URLS["full"])
    print(f"[vision_bridge] Downloading {tier} pose model to {model_path} ...")
    urllib.request.urlretrieve(url, str(model_path))
    print("[vision_bridge] Model ready.")
    return model_path


def _pick_point(
    landmarks: list[Any],
    indices: tuple[int, ...],
    mirror_x: bool,
    min_vis: float = 0.10,
) -> list[float] | None:
    """Pick the first visible landmark from priority indices and return [x, y] 0..1."""
    for idx in indices:
        if idx >= len(landmarks):
            continue
        lm = landmarks[idx]
        vis = getattr(lm, "visibility", 1.0)
        if vis is not None and vis < min_vis:
            continue
        x = 1.0 - float(lm.x) if mirror_x else float(lm.x)
        y = float(lm.y)
        return [round(clamp01(x), 4), round(clamp01(y), 4)]
    return None


def extract_players(
    pose_landmarks_list: list[list[Any]],
    mirror_x: bool = True,
    max_players: int = 2,
) -> list[dict[str, Any]]:
    """Convert MediaPipe pose landmarks into sorted player joint dicts."""
    raw_players: list[dict[str, Any]] = []
    for landmarks in pose_landmarks_list:
        head = _pick_point(landmarks, (NOSE,), mirror_x, min_vis=0.05)
        left_hand = _pick_point(landmarks, (LEFT_INDEX, LEFT_WRIST, LEFT_ELBOW), mirror_x)
        right_hand = _pick_point(landmarks, (RIGHT_INDEX, RIGHT_WRIST, RIGHT_ELBOW), mirror_x)
        left_foot = _pick_point(landmarks, (LEFT_ANKLE, LEFT_KNEE, LEFT_HIP), mirror_x)
        right_foot = _pick_point(landmarks, (RIGHT_ANKLE, RIGHT_KNEE, RIGHT_HIP), mirror_x)

        anchor_x = 0.5
        if head is not None:
            anchor_x = head[0]
        elif left_hand is not None and right_hand is not None:
            anchor_x = 0.5 * (left_hand[0] + right_hand[0])

        raw_players.append(
            {
                "_anchor_x": anchor_x,
                "head": head,
                "left_hand": left_hand,
                "right_hand": right_hand,
                "left_foot": left_foot,
                "right_foot": right_foot,
            }
        )

    raw_players.sort(key=lambda p: p["_anchor_x"])
    players: list[dict[str, Any]] = []
    for idx, p in enumerate(raw_players[:max_players]):
        p.pop("_anchor_x", None)
        p["id"] = idx
        players.append(p)
    return players


class LatestFrameGrabber:
    """Dedicated capture thread that discards stale USB frames for minimal latency."""

    def __init__(self, cap: Any) -> None:
        self._cap = cap
        self._lock = threading.Lock()
        self._frame: Any = None
        self._running = True
        self._thread = threading.Thread(target=self._loop, daemon=True)
        self._thread.start()

    def _loop(self) -> None:
        while self._running:
            ok, frame = self._cap.read()
            if ok:
                with self._lock:
                    self._frame = frame
            else:
                time.sleep(0.005)

    def read_latest(self) -> Any:
        with self._lock:
            frame = self._frame
            self._frame = None
            return frame

    def stop(self) -> None:
        self._running = False
        self._thread.join(timeout=1.0)


class PoseSmoother:
    """True 1-Euro adaptive filter with deadzone, 2-frame hold, and ID stability."""

    def __init__(self, alpha: float = 0.45, min_cutoff: float = 1.4, beta: float = 0.08, d_cutoff: float = 1.0) -> None:
        self.min_cutoff = max(0.4, min_cutoff * (alpha / 0.45))
        self.beta = beta
        self.d_cutoff = d_cutoff
        self.deadzone = 0.005
        self._state: dict[int, dict[str, list[float]]] = {}
        self._dstate: dict[int, dict[str, list[float]]] = {}
        self._hold: dict[int, dict[str, int]] = {}
        self._player_hold: dict[int, int] = {}
        self._anchors: dict[int, float] = {}
        self._last_t: float | None = None

    @staticmethod
    def _alpha_for(cutoff: float, dt: float) -> float:
        tau = 1.0 / (2.0 * 3.14159265 * max(0.01, cutoff))
        return 1.0 / (1.0 + tau / max(0.001, dt))

    def smooth(self, players: list[dict[str, Any]], now_sec: float | None = None) -> list[dict[str, Any]]:
        t = time.monotonic() if now_sec is None else now_sec
        dt = (t - self._last_t) if self._last_t is not None else (1.0 / 30.0)
        dt = max(0.005, min(0.15, dt))
        self._last_t = t

        # Hold last known players for up to 5 frames if PoseLandmarker briefly drops a kid
        if not players and self._state:
            held_players: list[dict[str, Any]] = []
            for pid in sorted(list(self._state.keys())):
                if self._player_hold.get(pid, 0) < 5:
                    self._player_hold[pid] = self._player_hold.get(pid, 0) + 1
                    held = {"id": pid}
                    for j in ("head", "left_hand", "right_hand", "left_foot", "right_foot"):
                        held[j] = self._state[pid].get(j)
                    held_players.append(held)
            if held_players:
                return held_players

        if len(players) == 2 and len(self._anchors) == 2 and 0 in self._anchors and 1 in self._anchors:
            a0 = (players[0].get("head") or [0.5])[0]
            a1 = (players[1].get("head") or [0.5])[0]
            stay_cost = abs(a0 - self._anchors[0]) + abs(a1 - self._anchors[1])
            swap_cost = abs(a0 - self._anchors[1]) + abs(a1 - self._anchors[0])
            if swap_cost + 0.05 < stay_cost:
                players[0]["id"], players[1]["id"] = players[1]["id"], players[0]["id"]
                players.sort(key=lambda p: p["id"])

        active_ids = {p["id"] for p in players}
        for stale_id in list(self._state.keys()):
            if stale_id not in active_ids:
                del self._state[stale_id]
                self._dstate.pop(stale_id, None)
                self._hold.pop(stale_id, None)
                self._player_hold.pop(stale_id, None)
                self._anchors.pop(stale_id, None)

        smoothed: list[dict[str, Any]] = []
        a_d = self._alpha_for(self.d_cutoff, dt)
        for p in players:
            pid = p["id"]
            self._player_hold[pid] = 0
            prev = self._state.setdefault(pid, {})
            dprev = self._dstate.setdefault(pid, {})
            holds = self._hold.setdefault(pid, {})
            out: dict[str, Any] = {"id": pid}
            if p.get("head") is not None:
                self._anchors[pid] = float(p["head"][0])
            for joint in ("head", "left_hand", "right_hand", "left_foot", "right_foot"):
                val = p.get(joint)
                if val is None:
                    if joint in prev and holds.get(joint, 0) < 2:
                        holds[joint] = holds.get(joint, 0) + 1
                        out[joint] = prev[joint]
                    else:
                        out[joint] = None
                    continue
                holds[joint] = 0
                if joint in prev:
                    px, py = prev[joint]
                    raw_dx = (val[0] - px) / dt
                    raw_dy = (val[1] - py) / dt
                    pdx, pdy = dprev.get(joint, [0.0, 0.0])
                    edx = a_d * raw_dx + (1.0 - a_d) * pdx
                    edy = a_d * raw_dy + (1.0 - a_d) * pdy
                    dprev[joint] = [edx, edy]

                    disp = ((val[0] - px) ** 2 + (val[1] - py) ** 2) ** 0.5
                    if disp < self.deadzone:
                        out[joint] = prev[joint]
                        continue
                    speed = (edx * edx + edy * edy) ** 0.5
                    cutoff = self.min_cutoff + self.beta * speed
                    a = self._alpha_for(cutoff, dt)
                    nx = a * val[0] + (1.0 - a) * px
                    ny = a * val[1] + (1.0 - a) * py
                    pt = [round(nx, 4), round(ny, 4)]
                else:
                    dprev[joint] = [0.0, 0.0]
                    pt = [round(val[0], 4), round(val[1], 4)]
                prev[joint] = pt
                out[joint] = pt
            smoothed.append(out)
        return smoothed


def compute_roi(players: list[dict[str, Any]], w: int, h: int, pad: float = 0.22) -> tuple[int, int, int, int] | None:
    """Compute a padded 16:9 pixel ROI around detected players for sharper kid tracking."""
    xs: list[float] = []
    ys: list[float] = []
    for p in players:
        for j in ("head", "left_hand", "right_hand", "left_foot", "right_foot"):
            pt = p.get(j)
            if pt is not None:
                xs.append(float(pt[0]))
                ys.append(float(pt[1]))
    if len(xs) < 2:
        return None
    min_x, max_x = max(0.0, min(xs) - pad), min(1.0, max(xs) + pad)
    min_y, max_y = max(0.0, min(ys) - pad), min(1.0, max(ys) + pad)
    span_x = max_x - min_x
    span_y = max_y - min_y
    if span_x > 0.78 and span_y > 0.78:
        return None
    cx, cy = 0.5 * (min_x + max_x), 0.5 * (min_y + max_y)
    half = max(0.28, 0.5 * max(span_x, span_y))
    x0 = max(0, int((cx - half) * w))
    y0 = max(0, int((cy - half) * h))
    x1 = min(w, int((cx + half) * w))
    y1 = min(h, int((cy + half) * h))
    if (x1 - x0) < 160 or (y1 - y0) < 90:
        return None
    return (x0, y0, x1, y1)


def remap_players_from_roi(
    players: list[dict[str, Any]],
    roi: tuple[int, int, int, int],
    full_w: int,
    full_h: int,
    mirror_x: bool,
) -> list[dict[str, Any]]:
    """Map normalized ROI coordinates back to full-frame 0..1 coordinates."""
    x0, y0, x1, y1 = roi
    rw, rh = float(x1 - x0), float(y1 - y0)
    for p in players:
        for j in ("head", "left_hand", "right_hand", "left_foot", "right_foot"):
            pt = p.get(j)
            if pt is None:
                continue
            raw_rx = (1.0 - pt[0]) if mirror_x else pt[0]
            full_x = (x0 + raw_rx * rw) / float(full_w)
            full_y = (y0 + pt[1] * rh) / float(full_h)
            out_x = (1.0 - full_x) if mirror_x else full_x
            p[j] = [round(clamp01(out_x), 4), round(clamp01(full_y), 4)]
    return players


def build_packet(players: list[dict[str, Any]], timestamp_ms: int, low_light: bool = False) -> bytes:
    """Serialize player poses into compact UTF-8 JSON for UDP."""
    payload = {"t": int(timestamp_ms), "low_light": bool(low_light), "players": players}
    return json.dumps(payload, separators=(",", ":")).encode("utf-8")


def apply_virtual_greenscreen(frame_bgr: Any, seg_masks: list[Any] | None) -> Any:
    """Dim/tint the living room background while keeping kids bright & crisp."""
    if not seg_masks:
        return frame_bgr
    import cv2
    import numpy as np

    h, w = frame_bgr.shape[:2]
    combined = np.zeros((h, w), dtype=np.float32)
    for m in seg_masks:
        arr = m.numpy_view()
        if arr.ndim == 3:
            arr = arr[:, :, 0]
        if arr.shape[0] != h or arr.shape[1] != w:
            arr = cv2.resize(arr, (w, h), interpolation=cv2.INTER_LINEAR)
        combined = np.maximum(combined, arr)

    alpha = np.clip((combined - 0.35) * 2.2, 0.0, 1.0)[:, :, None]
    bg = np.empty_like(frame_bgr)
    bg[:, :] = (46, 22, 16) # Deep arcade indigo BGR
    blended = (frame_bgr.astype(np.float32) * alpha + bg.astype(np.float32) * (1.0 - alpha))
    return blended.astype(np.uint8)


def encode_video_frame(frame_bgr: Any, width: int = 480, height: int = 270, quality: int = 62) -> bytes:
    """Resize and JPEG-encode a BGR frame so it fits inside a single UDP packet."""
    import cv2

    resized = cv2.resize(frame_bgr, (width, height), interpolation=cv2.INTER_AREA)
    ok, buf = cv2.imencode(".jpg", resized, [int(cv2.IMWRITE_JPEG_QUALITY), int(quality)])
    if not ok:
        return b""
    return buf.tobytes()


def run_bridge(args: argparse.Namespace) -> int:
    import cv2
    import mediapipe as mp
    from mediapipe.tasks.python import BaseOptions
    from mediapipe.tasks.python import vision

    tier = "lite" if args.lite else "full"
    chosen_path = (MODELS_DIR / "pose_landmarker_lite.task") if args.lite and args.model == str(DEFAULT_MODEL_PATH) else Path(args.model)
    model_path = ensure_model(chosen_path, tier=tier)

    options = vision.PoseLandmarkerOptions(
        base_options=BaseOptions(model_asset_path=str(model_path)),
        running_mode=vision.RunningMode.VIDEO,
        num_poses=args.players,
        min_pose_detection_confidence=0.25,
        min_pose_presence_confidence=0.25,
        min_tracking_confidence=0.25,
        output_segmentation_masks=not args.no_greenscreen,
    )

    cap = cv2.VideoCapture(args.camera)
    if not cap.isOpened():
        print(f"[vision_bridge] ERROR: Could not open camera index {args.camera}", file=sys.stderr)
        return 1

    cap.set(cv2.CAP_PROP_FRAME_WIDTH, args.width)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, args.height)
    cap.set(cv2.CAP_PROP_FPS, 60)
    cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    target = (args.host, args.port)
    video_target = (args.host, args.video_port)
    smoother = PoseSmoother(alpha=args.smooth)
    mirror_x = not args.no_mirror
    send_video = not args.no_video
    video_interval = 1.0 / max(5.0, float(args.video_fps))
    last_video_t = 0.0

    print(
        f"[vision_bridge] Streaming camera {args.camera} -> udp://{args.host}:{args.port} "
        f"(video={'udp://%s:%d' % video_target if send_video else 'off'}, players={args.players}, mirror={mirror_x})"
    )

    start_ns = time.monotonic_ns()
    last_fps_t = time.monotonic()
    frames = 0
    fps = 0.0

    grabber = LatestFrameGrabber(cap)
    active_roi: tuple[int, int, int, int] | None = None
    with vision.PoseLandmarker.create_from_options(options) as landmarker:
        while True:
            frame_bgr = grabber.read_latest()
            if frame_bgr is None:
                time.sleep(0.004)
                continue

            ts_ms = max(1, (time.monotonic_ns() - start_ns) // 1_000_000)
            fh, fw = frame_bgr.shape[:2]
            mean_luma = float(frame_bgr.mean())
            is_low_light = mean_luma < 65.0
            if mean_luma < 95.0:
                frame_bgr = cv2.convertScaleAbs(frame_bgr, alpha=1.35, beta=24)

            infer_bgr = frame_bgr
            used_roi = active_roi
            if used_roi is not None:
                rx0, ry0, rx1, ry1 = used_roi
                infer_bgr = frame_bgr[ry0:ry1, rx0:rx1]

            frame_rgb = cv2.cvtColor(infer_bgr, cv2.COLOR_BGR2RGB)
            mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=frame_rgb)
            result = landmarker.detect_for_video(mp_image, ts_ms)

            players = extract_players(
                result.pose_landmarks or [],
                mirror_x=mirror_x,
                max_players=args.players,
            )
            if used_roi is not None and players:
                players = remap_players_from_roi(players, used_roi, fw, fh, mirror_x)
            if not players:
                active_roi = None
            else:
                active_roi = compute_roi(players, fw, fh)
            players = smoother.smooth(players)
            sock.sendto(build_packet(players, ts_ms, low_light=is_low_light), target)

            now_mono = time.monotonic()
            if send_video and (now_mono - last_video_t) >= video_interval:
                vid_src = frame_bgr
                if not args.no_greenscreen and getattr(result, "segmentation_masks", None):
                    vid_src = apply_virtual_greenscreen(frame_bgr, result.segmentation_masks)
                disp_src = cv2.flip(vid_src, 1) if mirror_x else vid_src
                jpg_bytes = encode_video_frame(disp_src, width=args.video_width, height=args.video_height, quality=args.video_quality)
                if 0 < len(jpg_bytes) <= 60000:
                    sock.sendto(jpg_bytes, video_target)
                last_video_t = now_mono

            frames += 1
            now = time.monotonic()
            if now - last_fps_t >= 1.0:
                fps = frames / (now - last_fps_t)
                frames = 0
                last_fps_t = now

            if not args.no_preview:
                disp = cv2.flip(frame_bgr, 1) if mirror_x else frame_bgr.copy()
                h, w = disp.shape[:2]
                colors = [(255, 200, 40), (200, 90, 255)]
                for p in players:
                    color = colors[p["id"] % len(colors)]
                    for joint in ("head", "left_hand", "right_hand", "left_foot", "right_foot"):
                        pt = p.get(joint)
                        if pt is None:
                            continue
                        cx, cy = int(pt[0] * w), int(pt[1] * h)
                        radius = 12 if "hand" in joint else 9
                        cv2.circle(disp, (cx, cy), radius, color, -1)
                        cv2.circle(disp, (cx, cy), radius + 2, (255, 255, 255), 2)
                cv2.putText(
                    disp,
                    f"Playground Vision | {fps:.1f} FPS | Players: {len(players)} -> {args.host}:{args.port}",
                    (12, 28),
                    cv2.FONT_HERSHEY_SIMPLEX,
                    0.62,
                    (240, 248, 255),
                    2,
                )
                cv2.imshow("Living Room Playground - Vision Bridge (Q to quit)", disp)
                if cv2.waitKey(1) & 0xFF in (ord("q"), 27):
                    break

    grabber.stop()
    cap.release()
    cv2.destroyAllWindows()
    sock.close()
    return 0


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Webcam pose tracker -> Godot UDP bridge")
    parser.add_argument("--camera", type=int, default=0, help="OpenCV camera index (default: 0)")
    parser.add_argument("--host", default="127.0.0.1", help="Target IP (127.0.0.1 or Google TV IP)")
    parser.add_argument("--port", type=int, default=4242, help="UDP pose port (default: 4242)")
    parser.add_argument("--video-port", type=int, default=4243, help="UDP JPEG video port (default: 4243)")
    parser.add_argument("--video-fps", type=float, default=15.0, help="Live TV mirror video FPS (default: 15)")
    parser.add_argument("--video-width", type=int, default=320, help="Video stream width (default: 320)")
    parser.add_argument("--video-height", type=int, default=180, help="Video stream height (default: 180)")
    parser.add_argument("--video-quality", type=int, default=50, help="JPEG quality 20..95 (default: 50)")
    parser.add_argument("--no-video", action="store_true", help="Disable live video stream to TV")
    parser.add_argument("--no-greenscreen", action="store_true", help="Disable virtual green-screen background dimming")
    parser.add_argument("--players", type=int, default=2, help="Max simultaneous players (default: 2)")
    parser.add_argument("--width", type=int, default=640, help="Capture width (default: 640)")
    parser.add_argument("--height", type=int, default=360, help="Capture height (default: 360)")
    parser.add_argument("--smooth", type=float, default=0.45, help="EMA smoothing alpha 0.05..1.0")
    parser.add_argument("--no-mirror", action="store_true", help="Disable horizontal mirroring")
    parser.add_argument("--no-preview", action="store_true", help="Run headless without preview window")
    parser.add_argument("--lite", action="store_true", help="Use faster lite model (default uses full model for kid accuracy)")
    parser.add_argument("--model", default=str(DEFAULT_MODEL_PATH), help="Path to .task pose model")
    return parser.parse_args(argv)


if __name__ == "__main__":
    raise SystemExit(run_bridge(parse_args()))
