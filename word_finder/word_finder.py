"""Count words in text or search a UTF-8 file for one or more words."""

import argparse
import re
from collections import Counter
from pathlib import Path
from typing import Optional, Sequence

WORD = re.compile(r"[^\W_]+(?:['’][^\W_]+)*")


def count_words(text: str) -> dict[str, int]:
    """Return case-insensitive word counts, in order of first appearance."""
    if not isinstance(text, str):
        raise TypeError("text must be a string")
    return dict(Counter(match.group().casefold() for match in WORD.finditer(text)))


def count_in_file(filename: str, word: str) -> int:
    """Count whole-word matches in a UTF-8 file, one line at a time."""
    return _file_counts(filename, [word])[0]


def _file_counts(filename: str, words: Sequence[str]) -> list[int]:
    """Scan once and return counts in query order, including duplicates."""
    if not isinstance(filename, str) or any(not isinstance(w, str) for w in words):
        raise TypeError("filename and words must be strings")
    if not filename.strip() or "\x00" in filename:
        raise ValueError("provide a nonblank filename without null characters")
    targets = []
    for word in words:
        word = word.strip()
        if not WORD.fullmatch(word):
            raise ValueError(f"expected a single word, got {word!r}")
        targets.append(word.casefold())

    counts = dict.fromkeys(targets, 0)
    with Path(filename).open(encoding="utf-8") as source:
        for line in source:
            for match in WORD.finditer(line):
                token = match.group().casefold()
                if token in counts:
                    counts[token] += 1
    return [counts[target] for target in targets]


def main(argv: Optional[Sequence[str]] = None) -> int:
    """Parse command-line arguments and print the match count."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-f", dest="filename", required=True, help="UTF-8 text file to search")
    parser.add_argument(
        "-w", dest="words", metavar="WORD", required=True, action="append",
        help="word to count, ignoring case (repeat -w for each word)",
    )
    args = parser.parse_args(argv)
    try:
        counts = _file_counts(args.filename, args.words)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    if len(counts) == 1:
        print(counts[0])
    else:
        for word, count in zip(args.words, counts):
            print(f"{word.strip()}: {count}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
