"""Offline checks for the native Python CLI. No installed media tools required."""

import contextlib
from decimal import Decimal
import io
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import yt


class DownloaderTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.output = Path(folder.name) / "My clip.mp4"
        self.args = ["-u", "https://youtu.be/abcdefghijk", "-o", str(self.output)]

    def test_fractional_time(self):
        self.assertEqual(yt.seconds("5:30.000001"), Decimal("330.000001"))
        for bad in ("1:60", "5:30.1234567", "00:70:00", "-1:00"):
            with self.assertRaises(ValueError):
                yt.seconds(bad)

    def test_invalid_range(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            yt.main(self.args + ["-b", "5:30.300", "-e", "05:30.30"])
        self.assertEqual(error.exception.code, 2)

    @patch("yt.sys.platform", "win32")
    @patch("yt.shutil.which", return_value="winget.exe")
    @patch("yt.subprocess.run")
    def test_windows_update(self, run, which):
        run.return_value.returncode = 0
        self.assertEqual(yt.main(["-U"]), 0)
        run.assert_called_once_with(["winget", "upgrade", "--id", "yt-dlp.yt-dlp",
                                     "--exact", "--source", "winget"])

    @patch("yt.shutil.which", return_value="installed")
    def test_staging_and_no_overwrite(self, which):
        def fixture(args, work):
            source = work / "source.mp4"
            source.write_bytes(b"fixture")
            return source

        with patch("yt.download", fixture), patch("yt.convert", shutil.copyfile):
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(yt.main(self.args), 0)
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
                yt.main(self.args)
            self.assertEqual(error.exception.code, 1)
            self.assertEqual(self.output.read_bytes(), b"fixture")
            self.assertEqual(list(self.output.parent.iterdir()), [self.output])


if __name__ == "__main__":
    unittest.main()
