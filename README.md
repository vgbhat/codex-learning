# Codex Learning

A collection of small Python projects for practicing command-line programming, file handling, and automated testing.

## Projects

### [Word Finder](word_finder/)

Count every word in a Python string or search a UTF-8 file for specific words. Word Finder ignores case and matches whole words, so searching for `cat` counts `Cat` but skips `catfish`.

[Usage and examples](word_finder/README.md) · [Source code](word_finder/word_finder.py) · [Tests](word_finder/test_word_finder.py)

## Try it

Use Python 3.9 or newer. Word Finder uses only the standard library.

From the repository root, search the project's own documentation for two words. Use `-f` for the file and repeat `-w` for each word.

```sh
python3 word_finder/word_finder.py -f word_finder/README.md -w cat -w catfish
```

## Run the tests

From the repository root, run the Word Finder test suite with the following command.

```sh
python3 -m unittest discover -s word_finder -v
```
