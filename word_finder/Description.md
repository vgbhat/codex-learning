# Word finder

Use Python 3.9 or newer. The script uses only the standard library.

## Search a file

Use `-f` for the UTF-8 file and a separate `-w` for each word. Both switches are required. Quote paths that contain spaces.

```sh
python3 word_finder.py -f "my notes.txt" -w cat
```

For a file containing `Cat, catfish! CAT cat's cat`, the command prints `3`.
For multiple words, results appear in the order requested, including repeated words.

```sh
python3 word_finder.py -f "my notes.txt" -w cat -w dog -w catfish
```

```text
cat: 3
dog: 0
catfish: 1
```

The script scans the file once, one line at a time. An empty file or a missing word produces
`0`. Both are successful searches with exit code 0.

Missing arguments, invalid queries, unreadable files, directories and invalid
UTF-8 produce an error on standard error and exit code 2. Run
`python3 word_finder.py --help` for usage.

## Count words in Python

```python
from word_finder import count_words, count_in_file

print(count_words("Hello, hello world!"))  # {'hello': 2, 'world': 1}
print(count_in_file("my notes.txt", "cat"))  # 3 for the sample above
```

Both functions use Unicode case folding. Words consist of letters and digits.
Straight and curly apostrophes can join parts of a word and remain distinct.
Hyphens, underscores, whitespace and other punctuation separate words.
Empty text and text without words return an empty dictionary.

Both functions expect strings and raise `TypeError` for other types.
`count_in_file` trims surrounding whitespace from the query and raises
`ValueError` for a blank filename or a query that isn't exactly one word.
File access errors raise `OSError` and invalid UTF-8 raises `UnicodeDecodeError`.

## Run the tests

```sh
python3 -m unittest -v
```
