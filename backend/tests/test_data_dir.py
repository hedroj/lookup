import unittest
from pathlib import Path
from unittest.mock import patch

from app import db


class DataDirTest(unittest.TestCase):
    def test_uses_the_chosen_folder_or_the_backend_one(self) -> None:
        with patch.dict("os.environ", {"LOOKUP_DATA_DIR": " /var/data "}):
            self.assertEqual(db.data_dir(), Path("/var/data"))
        with patch.dict("os.environ", {"LOOKUP_DATA_DIR": ""}):
            self.assertEqual(db.data_dir(), Path(db.__file__).parent.parent / "data")


if __name__ == "__main__":
    unittest.main()
