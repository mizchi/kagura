import unittest

import numpy as np
from extract import measure


class BrightImpulse(unittest.TestCase):
    def test_known_pulse_and_area(self):
        clip = np.zeros((12, 10, 10, 3), dtype=np.uint8)
        clip[5:7, :5, :5] = 200
        m = measure(clip, 50, 4, (0, 0, 1, 1))
        self.assertEqual((m["onset_ms"], m["bright_duration_ms"]), (20, 40))
        self.assertEqual(m["peak_changed_screen_pct"], 25)
        self.assertIsNone(m["hitstop_ms"])

    def test_clipped_tail_is_unknown(self):
        clip = np.zeros((12, 10, 10, 3), dtype=np.uint8)
        clip[5:] = 120
        self.assertIsNone(measure(clip, 50, 4, (0, 0, 1, 1))["end_ms"])

    def test_no_change_is_not_a_pulse(self):
        with self.assertRaises(ValueError):
            measure(np.zeros((12, 10, 10, 3), dtype=np.uint8), 50, 4, (0, 0, 1, 1))


if __name__ == "__main__":
    unittest.main()
