import io
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory

from word_finder import count_in_file, count_words, main


class WordFinderTests(unittest.TestCase):
    def test_empty_text(self) -> None:
        for text in ("", " \t\n", "...!?"):
            self.assertEqual(count_words(text), {})

    def test_tokens(self) -> None:
        self.assertEqual(
            count_words("Straße STRASSE, don't DON'T! café_42-42"),
            {"strasse": 2, "don't": 2, "café": 1, "42": 2},
        )

    def test_invalid_inputs(self) -> None:
        with self.assertRaises(TypeError):
            count_words(None)
        with self.assertRaises(TypeError):
            count_in_file("file", 42)
        with self.assertRaises(ValueError):
            count_in_file(" ", "cat")
        for word in ("", " ", "two words", "!", "cat?"):
            with self.assertRaises(ValueError):
                count_in_file("file", word)

    def test_file_and_cli(self) -> None:
        with TemporaryDirectory() as directory:
            path = Path(directory) / "sample text.txt"
            path.write_text("", encoding="utf-8")
            self.assertEqual(count_in_file(str(path), "cat"), 0)
            path.write_text("Cat, catfish!\nCAT cat's cat", encoding="utf-8")
            self.assertEqual(count_in_file(str(path), "dog"), 0)
            with redirect_stdout(io.StringIO()) as output:
                self.assertEqual(main(["-f", str(path), "-w", " cat "]), 0)
            self.assertEqual(output.getvalue(), "3\n")
            base = ["-f", str(path), "-w", "cat"]
            with redirect_stdout(io.StringIO()) as output:
                self.assertEqual(main(base + ["-w", "dog", "-w", "CAT", "-w", "catfish"]), 0)
            self.assertEqual(output.getvalue(), "cat: 3\ndog: 0\nCAT: 3\ncatfish: 1\n")
            invalid = [
                [], [str(path), "cat"], ["-f", str(path)], ["-w", "cat"],
                base + ["dog"], base + ["-w"], base + ["-w", "two words"],
                ["-f", directory, "-w", "cat"],
                ["-f", str(path) + ".missing", "-w", "cat"],
            ]
            for args in invalid + [base]:
                if args == base:
                    path.write_bytes(b"\xff")
                with redirect_stderr(io.StringIO()) as errors, self.assertRaises(SystemExit) as caught:
                    main(args)
                self.assertEqual(caught.exception.code, 2)
                self.assertIn("error:", errors.getvalue())
