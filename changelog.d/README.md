# Changelog entries

Add one new Markdown file here for each change, instead of editing
`CHANGELOG.md`. Separate files keep pull requests from conflicting.

Name it `<description>.<category>.md`, for example
`keep-window-names-with-spaces.fixes.md`. Make the description specific to your
change, using ASCII letters, digits, `-` or `_`. The category is one of:

| Category       | Heading in `CHANGELOG.md` |
| -------------- | ------------------------- |
| `security`     | Security                  |
| `dependencies` | Third-party Dependencies  |
| `features`     | Features                  |
| `enhancements` | Enhancements              |
| `fixes`        | Fixes                     |
| `misc`         | Misc                      |
| `tmux`         | tmux                      |

One file can hold several entries of the same category, so a pull request needs
only one file per category. Write each entry as it should appear in the
changelog:

```
- Keep window names containing spaces when creating a project from a session,
  indenting any continuation lines by two spaces
```

`rake unit` checks the files. A release combines them into `CHANGELOG.md` and
removes them; see "Releasing" in [CONTRIBUTING.md](../CONTRIBUTING.md).
