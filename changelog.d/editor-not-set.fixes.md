- When `$EDITOR` is not set or blank, say so and exit with an error from `edit`,
  `open`, `new` and `copy`, instead of trying to run the project file. `new` and
  `copy` still create the file, but now exit 1 where they exited 0, so set
  `EDITOR` in unattended scripts, for example to `true`
