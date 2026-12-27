"""Unit tests for vision_bridge pose extraction, mirroring, smoothing, and UDP packets."""

from __future__ import annotations

import json
import unittest
from types import SimpleNamespace

from vision_bridge import (
    LEFT_ELBOW,
    LEFT_INDEX,
    LEFT_KNEE,
    NOSE,
    RIGHT_ANKLE,
    RIGHT_WRIST,
    PoseSmoother,
    apply_virtual_greenscreen,
    build_packet,
    compute_roi,
    encode_video_frame,
    extract_players,
    remap_players_from_roi,
)


def _blank_pose() -> list[SimpleNamespace]:
    return [SimpleNamespace(x=0.5, y=0.5, visibility=0.0) for _ in range(33)]


class VisionBridgeTests(unittest.TestCase):
    def test_extract_players_mirrors_and_sorts_left_to_right(self) -> None:
        # Raw camera x=0.8 mirrors to 0.2 (Player 0 on left)
        p_left = _blank_pose()
        p_left[NOSE] = SimpleNamespace(x=0.8, y=0.25, visibility=0.9)
        p_left[LEFT_INDEX] = SimpleNamespace(x=0.75, y=0.5, visibility=0.9)
        p_left[RIGHT_WRIST] = SimpleNamespace(x=0.85, y=0.4, visibility=0.9)
        p_left[LEFT_KNEE] = SimpleNamespace(x=0.78, y=0.8, visibility=0.9)

        # Raw camera x=0.2 mirrors to 0.8 (Player 1 on right)
        p_right = _blank_pose()
        p_right[NOSE] = SimpleNamespace(x=0.2, y=0.3, visibility=0.9)
        p_right[RIGHT_ANKLE] = SimpleNamespace(x=0.25, y=0.9, visibility=0.9)

        players = extract_players([p_right, p_left], mirror_x=True, max_players=2)
        self.assertEqual(len(players), 2)
        self.assertEqual(players[0]["id"], 0)
        self.assertAlmostEqual(players[0]["head"][0], 0.2, places=3)
        self.assertAlmostEqual(players[0]["left_hand"][0], 0.25, places=3)
        self.assertAlmostEqual(players[0]["right_hand"][0], 0.15, places=3)
        self.assertAlmostEqual(players[0]["left_foot"][1], 0.8, places=3)

        self.assertEqual(players[1]["id"], 1)
        self.assertAlmostEqual(players[1]["head"][0], 0.8, places=3)
        self.assertAlmostEqual(players[1]["right_foot"][0], 0.75, places=3)

    def test_smoother_reduces_jitter(self) -> None:
        smoother = PoseSmoother(alpha=0.5)
        frame1 = [{"id": 0, "head": [0.2, 0.2], "left_hand": None, "right_hand": None, "left_foot": None, "right_foot": None}]
        # Tiny jitter (0.005) should be heavily smoothed
        frame2 = [{"id": 0, "head": [0.205, 0.2], "left_hand": None, "right_hand": None, "left_foot": None, "right_foot": None}]
        out1 = smoother.smooth(frame1)
        out2 = smoother.smooth(frame2)
        self.assertEqual(out1[0]["head"], [0.2, 0.2])
        self.assertLess(out2[0]["head"][0], 0.203)

    def test_elbow_fallback_and_player_hold(self) -> None:
        p = _blank_pose()
        p[NOSE] = SimpleNamespace(x=0.5, y=0.3, visibility=0.3)
        p[LEFT_ELBOW] = SimpleNamespace(x=0.6, y=0.5, visibility=0.25)
        players = extract_players([p], mirror_x=True)
        self.assertEqual(len(players), 1)
        self.assertAlmostEqual(players[0]["left_hand"][0], 0.4, places=3)

        smoother = PoseSmoother()
        smoother.smooth(players, now_sec=1.0)
        # Brief 1-frame total drop should hold player instead of disappearing
        held = smoother.smooth([], now_sec=1.033)
        self.assertEqual(len(held), 1)

    def test_virtual_greenscreen_dims_background(self) -> None:
        import numpy as np

        frame = np.full((64, 64, 3), 200, dtype=np.uint8)
        mask = SimpleNamespace(numpy_view=lambda: np.zeros((64, 64), dtype=np.float32))
        out = apply_virtual_greenscreen(frame, [mask])
        self.assertLess(int(out.mean()), 60)

    def test_auto_zoom_roi_and_remap(self) -> None:
        p = [{"id": 0, "head": [0.5, 0.4], "left_hand": [0.45, 0.55], "right_hand": [0.55, 0.55], "left_foot": None, "right_foot": None}]
        roi = compute_roi(p, 640, 360)
        self.assertIsNotNone(roi)
        assert roi is not None
        remapped = remap_players_from_roi([{"id": 0, "head": [0.5, 0.5]}], roi, 640, 360, mirror_x=True)
        self.assertAlmostEqual(remapped[0]["head"][0], 0.5, places=1)

    def test_build_packet_valid_json(self) -> None:
        pkt = build_packet([{"id": 0, "head": [0.5, 0.2]}], timestamp_ms=1234)
        decoded = json.loads(pkt.decode("utf-8"))
        self.assertEqual(decoded["t"], 1234)
        self.assertEqual(decoded["players"][0]["head"], [0.5, 0.2])

    def test_encode_video_frame_fits_udp(self) -> None:
        import numpy as np

        dummy = np.zeros((360, 640, 3), dtype=np.uint8)
        jpg = encode_video_frame(dummy, width=480, height=270, quality=62)
        self.assertTrue(jpg.startswith(b"\xff\xd8"))
        self.assertLess(len(jpg), 60000)


if __name__ == "__main__":
    unittest.main()
