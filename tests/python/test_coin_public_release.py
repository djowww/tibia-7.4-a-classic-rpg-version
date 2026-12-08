import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
# Client source version and the update package named in client/LEIA-ME.txt (they can differ).
RELEASE_VERSION = 126
CLIENT_VERSION = 126


class CoinPublicReleaseTests(unittest.TestCase):
    def test_client_source_snapshot_metadata_matches_release(self):
        init = (ROOT / "client/init.lua").read_text(encoding="utf-8")
        marker = (ROOT / "client/client.version").read_text(encoding="utf-8").strip()
        readme = (ROOT / "client/LEIA-ME.txt").read_text(encoding="utf-8")
        match = re.search(r"(?m)^APP_VERSION\s*=\s*(\d+)\b", init)
        self.assertIsNotNone(match)
        self.assertEqual(int(match.group(1)), CLIENT_VERSION)
        self.assertEqual(marker, str(CLIENT_VERSION))
        self.assertIn(f"CLIENTE v{CLIENT_VERSION}", readme)
        self.assertIn(f"Antigas-7.4-Update-v{RELEASE_VERSION}.zip", readme)


if __name__ == "__main__":
    unittest.main()
