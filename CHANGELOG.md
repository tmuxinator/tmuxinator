## 3.6.0
### Features
- Set environment variables for an entire tmux session with the `environment`
  project option ([#781](https://github.com/tmuxinator/tmuxinator/issues/781))
### Fixes
- Make `stop-all` and `list --active` look for a project on the tmux server that
  its `socket_name`, `socket_path` or `tmux_command` leads to, unless the project
  file uses ERB or its `tmux_command` or `tmux_options` have variables or more
  than tmux and options for reaching a server. This needs tmux 2.1 or newer
- Name the project in the missing root error when appending its windows
  to another session
- Start and stop projects with a backslash in their name on tmux 3.9, and
  include them in `list --active` and `stop-all`
  ([#1167](https://github.com/tmuxinator/tmuxinator/issues/1167))
- Complete project names containing a colon in Bash 3.2 without duplicating the
  prefix ([#1076](https://github.com/tmuxinator/tmuxinator/issues/1076))
- Complete filenames for redirections after `delete`, `rm` and `d` in Bash
- Complete project names in Bash after `debug` and project command aliases,
  and restore support for loading Bash completion in Zsh via `bashcompinit`
- Complete project names containing `=` or `@` in Bash 3.2 without duplicating
  the prefix ([#1076](https://github.com/tmuxinator/tmuxinator/issues/1076))
- Complete filenames for redirections after `start`, `s`, `stop`, `st` and
  `debug` in Bash
- Fix a crash of `list --active` and `stop-all` in the C locale when older tmux
  versions list non-ASCII session names
  ([#1132](https://github.com/tmuxinator/tmuxinator/issues/1132))
- Fix a crash in the C locale when older tmux versions list non-ASCII session
  names ([#1129](https://github.com/tmuxinator/tmuxinator/issues/1129))
- Capture panes and options from the requested session when a window in the
  current session has the same name
- Report clear errors naming the project file when it is empty or not a
  mapping, when `windows` (or `tabs`) is not a list, or when an entry in
  `windows` (or `tabs`) is not a mapping
  ([#1074](https://github.com/tmuxinator/tmuxinator/issues/1074))
- Print fatal errors to standard error so redirecting `tmuxinator debug` does
  not save an error message as a shell script. tmux `run-shell` bindings need
  `2>&1` to keep showing these messages.
- Ask before `new [PROJECT] [SESSION]` overwrites an existing project file, and
  add `--force` to overwrite it without asking
  ([#1064](https://github.com/tmuxinator/tmuxinator/issues/1064))
- Process each project name once when deleting projects, so `delete foo foo` no
  longer offers a second configuration named `foo`, and continue deleting
  existing projects if writing a missing-project message to standard error fails
- Exit with status 1 from `delete` if one of the projects does not exist, and
  print the message on standard error. The projects that exist are still deleted
  ([#1171](https://github.com/tmuxinator/tmuxinator/issues/1171))
- Stop `start` from failing now and then with "server exited unexpectedly" or
  "lost server" when no tmux server is running. The start script no longer
  runs `tmux start-server`, and it runs `new-session` once more if that fails
  ([#1071](https://github.com/tmuxinator/tmuxinator/issues/1071))
- Show command help with `--help` or `-h` for `stop-all`, `implode`, `doctor`,
  and `version` without running the command.
- Ignore an empty or relative `XDG_CONFIG_HOME`, so that `./tmuxinator` in the
  current folder is not used as the project folder, or deleted by `implode`
- Make `implode` name the configuration directories and remove only project
  files, preserving other files and nonempty directories
- Make `list --active` use the `name:` in a project file, as `stop-all` does
- Leave other sessions alone when a project name is one that tmux 3.9 reads as
  target syntax, such as `{exact}x`, and stop projects called `{current}` or
  `{active}`. A `startup_window` such as `{best}x` or `{current}` selects the
  window with that name
  ([#1166](https://github.com/tmuxinator/tmuxinator/issues/1166))
- Stop `start` (also with `--append`) with a message when the project root does
  not exist, unless `on_project_start` creates it, instead of running the other
  hooks and opening the windows in another folder. Projects whose windows all set
  an absolute `root` still start. `stop` still kills the session, but skips
  `on_project_stop` and says so. A running session is still attached. If `pre`,
  `pre_window`, `on_project_first_start` or a window or pane command creates your
  root, move that to `on_project_start`, which runs on every start and so must be
  safe to repeat
- Skip `on_project_restart` with a warning if the project root is still
  unavailable after `on_project_start`, and allow attaching to the session
- Fix `-n` or `--name` without a value, as in `stop web -n`, starting or
  stopping a session called `name`
  ([#1119](https://github.com/tmuxinator/tmuxinator/issues/1119))
- With `$TMUXINATOR_CONFIG` set, `new NAME` and `copy PROJECT NAME` write to that
  folder and leave project files in other folders alone
- Skip the confirmation prompt when there are no active projects to stop,
  and silence missing-server messages in `stop-all` and `list --active`
- Send pane and window commands such as `true` and `7` as text and suggest
  quoting commands that YAML reads as mappings in a command list
- Warn when a project's tmux server is too old for the client and continue
  checking other servers in `list --active`, `list --no-active` and `stop-all`
- Exit with status 1 when refusing to talk to an older tmux server with
  standard error closed ([#1157](https://github.com/tmuxinator/tmuxinator/issues/1157))
- Say that the tmux server needs a restart whichever version the client is, when
  the server is too old for it to read. With a client older than 3.2 or newer
  than 3.5a, `new PROJECT SESSION` wrote a project without windows, `stop` and
  `list --active` found no session, and `start` ran `on_project_first_start`
  again
- Print the pane title warnings without color when `NO_COLOR` is not empty, with
  `TERM=dumb` or when the output is not a terminal
- Report plain errors when creating a project from a missing session or an
  unsupported tmux version, or when a project file cannot be written
  ([#1074](https://github.com/tmuxinator/tmuxinator/issues/1074))
- Send scalar `pre_window` and `pre_tab` commands such as `true` and `7` as
  text, and say to quote a command there that YAML reads as a mapping
  ([#1074](https://github.com/tmuxinator/tmuxinator/issues/1074))
- Ask yes/no questions once, before the answer is read and without cursor
  control codes, also with `TERM=dumb` or into a pipe
- Report clear errors for ERB syntax errors in new-project templates, failures
  to create the configured project directory, and YAML mappings in
  `pre_window` and `pre_tab` command lists
  ([#1074](https://github.com/tmuxinator/tmuxinator/issues/1074))
- Prefer the project name shown by `list` over a matching file name in a
  sub-folder. Keep `new` and `copy` from targeting a nested file unless its
  name includes the sub-folder.
- Make `edit`, `open` and `new` use the project file that `start` would run, and
  list projects in `.yaml` files
- Let `stop-all -y` stop projects on their own servers, and `list --active`
  show them, when the default tmux server is missing and standard error is
  closed ([#1160](https://github.com/tmuxinator/tmuxinator/issues/1160))
- Make `stop-all` faster with many projects, by reading the project folders once
  instead of once for each project
- Make `stop-all` compare the tmux server too, if it can, when it puts the
  session you are in last, and name the projects that `stop-all` and
  `list --active` skip because their file contains `<%`
  ([#1120](https://github.com/tmuxinator/tmuxinator/issues/1120))
- Exit with status 1 when `stop-all` skips an active project whose file cannot
  be loaded ([#1074](https://github.com/tmuxinator/tmuxinator/issues/1074))
- Stop tmuxinator from hanging, for example in `start`, `stop` and
  `list --active`, when the running tmux server is older than 3.2 and the
  client is 3.2 to 3.5a. With a server of 3.0a or older, which such a client
  cannot read from, say that the server needs a restart
- Fix `stop` and `st` to pass positional arguments and settings to the project
  and honor custom session names given with `-n` or `--name`
- Stop waiting for Enter on unrecognized tmux versions and accept new
  releases without updating a list of supported versions
- Type a window or pane command, `pre_window` or the `pre` of a window with panes
  that is the name of an arrow, function or editing key, such as `up`, `F2`,
  `Enter`, `Escape` or `Space`, instead of pressing that key, and type one that
  begins with `-`. Keys such as `C-c`, `M-x` and `^L` are still pressed. To press
  Enter, use `C-m`; for Escape, use `C-[`; for Tab, `C-i`; and for Space, a quoted
  `" "`. For the names of the arrow and function keys, there is no known spelling
  that tmux still reads as the plain key
  ([#1069](https://github.com/tmuxinator/tmuxinator/issues/1069))
- Ask a project's `tmux_command`, not the `tmux` on PATH, for the tmux version
  that the project's script is written for, and ask the running tmux server how
  it reads and stores names
- Print the version for `tmuxinator --version`, and do not read a local
  `.tmuxinator.yml` for an option that tmuxinator does not know
- Avoid a set-option error when starting wemux projects with a root on tmux 1.8 and later
- Complete file paths in Zsh for the `-p` and `--project-config` options
  ([#1076](https://github.com/tmuxinator/tmuxinator/issues/1076))
- Complete multiple project names for `delete`, `rm` and `d` in Bash and Zsh
  ([#1076](https://github.com/tmuxinator/tmuxinator/issues/1076))
- Complete project names that contain `:` or `\` directly after `tmuxinator` in
  Zsh, and complete project names after the aliases `st` and `d`
### Misc
- Add `ACCESSIBILITY.md`, which says what helps, what the known limits are and
  how to report an accessibility problem
- Test the lines that the specs did not run, and remove unused code from the
  specs
- Say more in the gem's description than in its summary, which `gem build` warned
  about ([#1092](https://github.com/tmuxinator/tmuxinator/issues/1092))
- Say in the README that project hooks are run by `/bin/sh`, not by your shell
  ([#839](https://github.com/tmuxinator/tmuxinator/issues/839))
- Keep the specs from overwriting `test.yml` or deleting a local
  `.tmuxinator.yml` ([#1099](https://github.com/tmuxinator/tmuxinator/issues/1099))
- Test project names containing U+FFFE without creating a file name that
  macOS rejects
- Fix the README badges: take the gem version from Shields instead of
  badge.fury.io, which lagged behind a release, and remove the Code Climate and
  Gemnasium badges, which no longer load
- Say in the README that closing the terminal in which `tmuxinator start`
  attached can skip `on_project_exit`
  ([#1118](https://github.com/tmuxinator/tmuxinator/issues/1118))
- Document in the README how to stop a local project started with arguments,
  and that an empty `environment` value sets an empty string
- Add a star history chart from star-history.com to the README
- Exercise generated scripts against a private tmux server in CI
  ([#1077](https://github.com/tmuxinator/tmuxinator/issues/1077))
- Remove unreachable code, duplicate definitions and unused configuration,
  with no change in behavior
- Run the specs with spaces in the temporary directory path and gems installed
  under the user’s home directory
- Run Zsh completion specs in CI and reap the interactive shells used by the
  Bash and Zsh completion specs.

## 3.5.0
### Security
- Pass project and window roots to tmux 1.9 and later as plain paths. tmux read
  a "#" in them as the start of a format, so the name of a folder could make
  tmux run a command or open panes somewhere else. Update if you use roots that
  depend on the current directory. A tmux format written in a root on purpose
  is no longer expanded, and a "#" that you doubled by hand in a root has to be
  single again
- Take `socket_name` and `socket_path` as written, apart from `~` at the start
  and `$VAR` or `${VAR}`, which the shell still expands. A folder name inserted
  there could run commands. `$(command)`, backticks, wildcards and quoting or
  backslashes of your own no longer work in them
- Stop the shell from expanding `pane_title_format`, and show it as text when
  it holds `#(command)` or another format that is not a lookup, condition,
  comparison or style. Use ERB for environment variables, and remove
  backslashes that you wrote for the shell, such as in `\"` or `\$`
- Print an invalid `pane_title_position` in its warning without running it
- Show window names and pane titles as written, on the versions of tmux that
  read them as formats, unless every "#" in them belongs to a short alias such
  as `#H`, a variable or user option such as `#{pane_index}` or `#{@name}`,
  "##" or a style. A name or title built from a folder name could otherwise make
  tmux run a command. Conditions, modifiers such as `#{=10:pane_title}`,
  `#(command)` and `#,` are no longer expanded in them
- Keep a window name with a line break inside the comment of the script that
  `start` and `debug` write. The text after the line break ran as a command
### Third-party Dependencies
- Allow thor 1.5 and later 1.x releases (`>= 1.4`, `< 2`), without the `tree`
  command that thor 1.5 adds
### Fixes
- Say how to attach when a project with its own socket is started from inside
  another tmux server, instead of running `switch-client` against a server the
  terminal is not attached to
- Complete file paths in Bash for the `-p` and `--project-config` options.
- Stop `copy` from emptying the project file when both names refer to the same
  file ([#1037](https://github.com/tmuxinator/tmuxinator/issues/1037))
- When `$EDITOR` is not set or blank, say so and exit with an error from `edit`,
  `open`, `new` and `copy`, instead of trying to run the project file. `new` and
  `copy` still create the file, but now exit 1 where they exited 0, so set
  `EDITOR` in unattended scripts, for example to `true`
- Run every command in a list given to a project hook, `pre` or `post`. One that
  ended with `&` or a line break was a syntax error, and a comment in one
  dropped the commands after it
- Treat directories named like project files as non-projects, so `copy` refuses
  them instead of emptying the destination file
  ([#1047](https://github.com/tmuxinator/tmuxinator/issues/1047))
- Create the session at the size of the terminal when started outside tmux, with
  tmux 2.6 and later, so that layouts are not stretched on attach
  ([#568](https://github.com/tmuxinator/tmuxinator/issues/568))
- Show local project help when the command also contains unknown options
- Pass positional arguments and `key=value` settings to local project templates
  when running `tmuxinator local`
- Honor `--attach`, `--no-attach`, `--name`, `--append` and `--no-pre-window` in
  `tmuxinator local`
- Stop `--suppress-tmux-version-warning` of `start` and `stop` from taking a
  value, so that a project name after it is read as the project
- In a directory with a `.tmuxinator.yml`, act on the project that you name, also
  with command aliases such as `s` and `st`. `start`, `stop` and `debug` use the
  local file without a name, for `.` and for its own `name`. Other names,
  including `local`, are no longer read as the local project
- Pass a `key=value` setting given in place of the project name, as in
  `tmuxinator start env=dev`, to the local project with every spelling of
  `start` and `debug`
- Set the root to `.` instead of `~/` in the sample config that
  `tmuxinator new --local` uses; your own `default.yml` is used as before
- Stop the session of a project whose `name:` differs from its file name with
  `stop-all`, and list those sessions at the confirmation prompt. A project
  file that uses ERB and whose name differs from its file name still needs
  `tmuxinator stop <project>`
- Stop projects even if a window command is invalid
- Stop when `tmux new-session` fails, instead of replacing the windows of a
  session that appeared meanwhile, as when a project is started twice. The start
  now also stops when a hook or `tmux.conf` already created the project's
  session, or when a tmux `after-new-session` hook fails on tmux 2.6 and later.
  For the session group workaround in issue 806, remove the hook and run
  `tmux new-session -d -s child -t main` once the project has started
- Stop `start` from crashing with `NoMethodError` on a project that only uses
  the deprecated `tabs` option, so the deprecation warning is shown
  ([#1048](https://github.com/tmuxinator/tmuxinator/issues/1048))
### Misc
- Add `AGENTS.md` and `CLAUDE.md` with guidance for coding agents, and ask
  contributors to fill in the pull request template
- Limit the CI workflow token to reading the repository, and do not keep it in
  the checkout
- Deprecate wemux support (`tmux_command: wemux`), which will be removed in a
  future major release. Projects that use it now show a deprecation notice
- Document when project hooks run, that `pre_window` does not affect panes
  created later, and how to use native tmux hooks instead
- Set the GitHub issue type from the bug report and feature request templates
- Require MFA of the gem's owners for releases from this version on
  (`rubygems_mfa_required`)
- Include `LICENSE` in the gem
- Show in the README how to name a local project after its directory
- Correct README statements about tmux 2.5, completion install commands, dots in
  project names, creating a project from a session, `focused_pane`, the `mux`
  alias, and the `File.basename` and `key=value` ERB examples
- Keep the specs from waiting for input at a terminal, and from depending on
  an installed tmux or on the contributor's own projects and settings

## 3.4.4
### Fixes
- Read project files and templates as UTF-8, so that non-ASCII projects load
  and are found again under a C or POSIX locale
- Pass the session name to tmux without a shell when creating a project from a
  session
- Keep window names containing spaces, and keep the panes of windows with the
  same name apart, when creating a project from a session
- Keep a trailing `;` in window names, pane titles, roots, the session name and
  pane commands, which tmux otherwise reads as the end of a command
- Quote the startup window and pane selectors, so that `startup_window` can name
  a window containing spaces, `;` or other shell syntax. Shell variables in
  `startup_window` and `startup_pane` are no longer expanded; use ERB instead,
  for example `<%= ENV["WIN"] %>`
- Keep `stop` and `stop-all` from killing another session, and make them work,
  for names starting with `=`, `@` or `%`, and names such as `~`
- Make a name starting with `$` work, by replacing the `$` with `_`. `stop-all`
  does not stop such a project yet; use `stop <project>`. A session already
  running under such a name has to be stopped by its ID, which
  `tmux ls -F '#{session_id} #{session_name}'` shows. The ID starts with `$`,
  so quote it as shown, for example `tmux kill-session -t '$3'`
- Make names containing a backslash work, so that a second start no longer
  replaces their windows
- Stop the current session last in `stop-all` when its name has spaces,
  brackets or other characters that need escaping
- Recognize a running session whose name contains characters such as `+`, `(` or
  `[`, so that starting its project again does not replace its windows
- Create a project with `new` or `open` in a directory with a `.tmuxinator.yml`,
  instead of failing on a missing `default.yml`
- Stop `--append` before it changes a window when the project's tmux commands do
  not reach the current session, for example because of its socket or a hook,
  instead of adding to or replacing windows of a session on another tmux server
  (tmux 1.8 and later)
- Add windows to the current session with `--append` on tmux 3.8 when its name
  contains "." or ":", and in a locale such as "C" when its name is not ASCII
- Insert project names in Bash completion quoted, and names with spaces whole:
  names containing "$", backticks or "*" were expanded by the shell
- Make `new`, `edit` and `copy` work for project names with spaces or
  characters such as "(" or ";", which the shell read as part of its command
- Write names such as "[x]", "a: b" or "false" to new project files as text,
  and keep ERB tags and line breaks in a name out of the file's first comment
- Resolve a relative window root when the project root contains spaces or other
  characters that need quoting
- Create sessions whose names contain "#" under that name on tmux 2.7 and
  later, which read it as a format: "a##b" became "a#b" and "#(...)" ran as a
  command
- Set up, find and stop sessions whose names have "$" before a letter, "_"
  or "{" on tmux 3.2 to 3.4, which only got their first window
- Add windows to the current session with `--append` when its name starts
  with "$", instead of refusing because the session does not exist
- Add windows to the current session with `--append` when its name starts or
  ends with a space, instead of to a session named without it
- Show projects such as "a.b", whose session tmux stores under another form of
  the name, as running in `list --active`
- Select the `startup_window` named in the project file when tmux would read
  its name as something else, such as "a.b", "=w" or "!"
### Misc
- Add a security policy
- Add changelog entries as separate files in `changelog.d/`, so that pull
  requests no longer conflict in `CHANGELOG.md`

## 3.4.3
### Fixes
- Quote captured pane paths when creating a project from a session
- Keep ERB tags in captured values literal when creating a project from a session
- Preserve paths containing whitespace when creating a project from a session
- Refuse to create a project from a session when a window name or path contains
  a control character, `#(` or `#{`
### Misc
- Note in the README that project files are executable code
- Test with the latest patch release of each Ruby series in CI
- Include tmux 3.8a in supported versions list

## 3.4.2
### Fixes
- Avoid bash-only `[[` when resolving the current session name so `stop_all` works under POSIX `/bin/sh` (e.g. dash on Debian)
### Misc
- Include tmux 3.7c, and 3.8 in supported versions list

## 3.4.1
### Misc
- Update interface snapshots for the basic fixture commands pane
- Add `UPDATE_SNAPSHOTS` support for regenerating interface snapshots
- Update Ruby versions tested in CI interface tests
- Include tmux 3.7, 3.7a, and 3.7b in supported versions list

## 3.4.0
### Features
- Add ability to focus panes via `focused_pane`
### Fixes
- Reintroduce `open` as an explicit create-or-open editor command
- Reintroduce `edit` as an explicit existing-config editor command
- Normalize project session names containing `.` or `:` to match tmux-created session names
### Misc
- Include tmux 3.6b in supported versions list

## 3.3.8
### Features
- Add completion support for 'stop' command in tmuxinator
### Misc
- Revert gemspec required ruby version to >= 2.6

## 3.3.7
## Misc
- Update CI tmux versions to include 3.6a
- Include tmux 3.6a in supported versions list

## 3.3.6
### Features
- Add `help` to the list of commands output by `tmuxinator commands`
- Add `--help`/`-h` flag support to subcommands (start, stop, new, debug, copy, delete, list) for easier access to command-specific help
## Misc
- Update CI ruby versions to latest, remove Ruby 3.1
- Update CI tmux versions to include 3.6
- Include tmux 3.6 in supported versions list

## 3.3.5
## Misc
- Add Ruby 3.4 to the test matrix
- Document new from session feature in the README
- Update required Ruby version to >=2.7 
- Update runtime dependencies to up-to-date versions
- Update development dependencies to up-to-date versions
## Fixes
- Properly pass args with equals (=) in their values
- Fix `fish-shell` completion
### Features
- Add support for tmuxinator stop-all

## 3.3.4
### Features
- Add support for tmuxinator start --append
- Add support for tmuxinator start --no-pre-window
### Fixes
- Properly pass additional arguments to the start command when no command is given
### Misc
- Fix code coverage reporting via coveralls, now with GitHub Actions

## 3.3.3
### Features
- Add active (-a) option to tmuxinator list

## 3.3.2
### Misc
- Bump patch versions of Ruby 3.1, 3.2, 3.3 in the test matrix
### tmux
- Add tmux 3.5a to test matrix

## 3.3.1
### Misc
- Update Ruby 3.1, 3.2, 3.3 in the test matrix; rm ruby 3.0
### tmux
- Add tmux 3.5 to test matrix
- Add tmux 3.5 to supported tmux versions list
### Fixes
- Don't unset TMUX env variable for new-session

## 3.3.0
### Enhancements
- Detect relative window root, join with project root
### Fixes
- Session path is project root, not first window root
### Misc
- Unpin activesupport as a development depenedency

## 3.2.1
### Enhancements
- Use `tmux -c` if available to reduce spam
### Fixes
- Fix pane title configuration options only applying to first window

## 3.2.0
### Third-party Dependencies
- Replace erubis with erubi
- Upgrade rubocop to 0.61 for Ruby > 3.0 support
### Enhancements
- Add configuration options for pane titles
### Fixes
- Shell escape pane titles to fix multi word and special character titles
- Replace exists? with exist? for Ruby >= 3.2
### Misc
- Remove `mux` alias from Fish and Bash completions
- Add Ruby 3.2, 3.1 to the test matrix; rm ruby < 3>

## 3.1.2
### Fixes
- Fix tmux 3.4 version in the supported versions list

## 3.1.1
### Enhancements
- add support for stop command without project name
- add support for optional `--project-config` flag to `tmuxinator stop` command
### Misc
- Fix typos and remove extra whitespace
- Set pane title if provided in config file
### tmux
- Add tmux 3.4 to test matrix
- Add tmux 3.4 to supported tmux versions list

## 3.1.0
- add a FAQ entry about how long commands may be lost/corrupted by TTY typeahead
- increment thor minor version in tmuxinator.gemspec

## 3.0.5
### tmux
- add tmux 3.3a to (currently defunct) Travis test matrix; add 3.3a to supported tmux versions list
### CI
- replace Travis CI config with GH Actions

## 3.0.4
### tmux
- fix tmux 3.3 version detection

## 3.0.3
### Misc
- use stable tmux links in README.md
### tmux
- add tmux 3.3 to (currently defunct) Travis test matrix; add 3.3 to supported tmux versions list

## 3.0.2
### Third-party Dependencies
- Bump Thor version to handle DidYouMean deprecation warning


## 3.0.1
### tmux
- add tmux 3.2a to Travis test matrix; add 3.2a to supported tmux versions list
### Misc
- add support for local project configs using the .yaml extension

## 3.0.0
### Misc
- Deprecate Ruby 2.5; bump min Ruby version in gemspec; bump Ruby versions in Travis test matrix
- Fix config file parsing error: wrong number of arguments (given 4, expected 1) (#819)

## 2.0.3
### Misc
- Add Ruby 3 to the Travis test matrix
- add support for tmux 3.2

## 2.0.2
### Misc
- add tmux 3.1c to Travis CI test matrix
- add Ruby support link and RVM/rbenv links to README (#707)
- add tmux 3.1b to Travis CI test matrix
- document support for unnamed windows in README (#773)

## 2.0.1
### Misc
- add support for tmux 3.1b

## 2.0.0
### Security
- bump rake development dependency version to address CVE-2020-8130
### Misc
- add support for tmux 3.1a
- document removal of Zsh mux alias; suggest users migrate to RC based aliases
- synchronize project configs in README and sample.yml
- remove support for Ruby 2.4
- bump patch versions of supported Rubies in gemspec and Travis config

## 1.1.5
### Misc
- add support for tmux 3.1 (#754)
- bump copyright year in README

## 1.1.4
### Misc
- bump Thor version to ~> 1.0 in order to accommodate Arch package and ecosystem
(#739)
- add Ruby 2.7.0 to Travis test matrix

### Bugfixes
- fix various completion script issues (#705/#737)

## 1.1.3
### Bugfixes
- correct edge tmux version detection (#728)

### Misc
- document local project creation (#439)
- add support for tmux 3.0 and 3.0a (#734)

## 1.1.2
### Bugfixes
- prevent commands from being re-run when re-attaching to session using custom
socket (#719)

### Misc
- add zshell completions for command aliases
- add note to README which covers temporary workaround for layout issues (#651)

## 1.1.1
### Bugfixes
- increase min XDG version in gemspec in order to exclude broken release (#708)

## 1.1.0
### Misc
- add support for tmux 2.9a

## 1.0.0
### Misc
- add support for tmux 2.9

## 0.16.0
### Bugfixes
- fix wemux class_eval error (#590)
### Misc
- drop support for ruby 2.3
- bump required_ruby_version
- bump test matrix patch versions
- Add `-n, [--newline], [--no-newline]` flag for list command
    Force output to be one entry per line
- make pre/post deprecation warnings more descriptive
- remove pre/post from project configuration template
- remove support for Ruby 2.2
- bundler version constraint now supports bundler >= 2 (required by TravisCI)

## 0.15.0
### Misc
- add support for Ruby 2.6 to the TravisCI test matrix
- add support for project config files using .yaml extension (#663)
- allow test suite to pass when $TMUXINATOR_CONFIG is set (#665)

## 0.14.0
### Misc
- Add `--suppress-tmux-version-warning` flag to prevent tmux version warning (#583)
- Separate version warning from deprecation messages
- Add unsupported version warnings for `stop` and `local` as well
- quiet deprecation warnings in test output (#619)
- reword "Project Configuration Location" section of README to reflect current
behavior (#621)
- correct some type on readme about aliases (#660)

## 0.13.0
### Bugfixes
- prevent optargs from being lost when using the project-config flag (#639)
- Add support for tmux 2.8 (#653)

## 0.12.0
### Bugfixes
- Fix zsh completion when there are no projects
- Run stop hook before killing the session

### Misc
- Allow YAML Anchors & Aliases as per [spec](http://yaml.org/spec/1.2/spec.html#id2765878)
- Remove confusing README section about the pane-base-index and
  window-base-index options. These options can be set independently of one
  another now that #542 and #543 are merged.

## 0.11.3
### Misc
- replace j3rn's email with ethagnawl's in COC
- use correct paths in generated config file comment (#440)

### Bugfixes
- fix "wrong namespace" RuboCop warnings (#620)
- fix [#431](https://github.com/tmuxinator/tmuxinator/issues/431), where Thor-based commands (e.g. "-v", "help") were failing

## 0.11.2
### Bugfixes
- Fix [#555](https://github.com/tmuxinator/tmuxinator/issues/555), restoring
  `on_project_exit` hook behaviour (same as deprecated `post`)

## 0.11.1
### Misc
- Add support for tmux 2.7 (#611)
- Fix load order when multiple versions of tmuxinator are installed (#603)

## 0.11.0
### Misc
- Make Config#xdg comment reference correct XDG variable and include example of
  degenerate case (#597)
- Introduce factory_bot, to replace factory_girl, which was renamed
  recently.
- Add Ruby 2.5 to the TravisCI test matrix and bump patch level of existing Rubies
  (2.2, 2.3, 2.4)
### New Features
- Add optional `--project-config=...` parameter to `tmuxinator start` (#595)

## 0.10.1
- Handle emojis in project names (#564)
- Fix remaining sites where the base-index option (for windows) was incorrectly
  used in place of the pane-base-index option.
- Treat 'tmux master' as an arbitrarily high version and display a deprecation
  warning for unsupported tmux versions (#524, #570)
- Add tmux 2.4, 2.5, and 2.6 to the TravisCI test matrix
- Updates `rubocop` to resolve security vulnerability

## 0.10.0
- Fix a bug causing the user's global pane-base-index setting not to be
  respected
- Remove Object#blank? monkey patch (#458)
- Add _Project Configuration Location_ entry to README (#360, #534)
- Attach original exception message to exception re-raised by Project::load
- Remove unused attr_readers from Tmuxinator::Window
- Add ability for pre_window commands to parse yaml arrays
- Refactor Tmuxinator::Config by extracting a Tmuxinator::Doctor class (#457)
- Fix a bug where startup_window and startup_pane were not respected if running
  tmuxinator from within an existing tmux session (#537)
- Fix a bug causing the pane-base-index option to override base-index

### Misc
- Removed support for Ruby 1.9.3, 2.0, & 2.1
- Move gem dependencies from Gemfile to tmuxinator.gemspec
- Add tmux 2.2 and 2.3 the TravisCI test matrix
- Fix typos
- Support user-specified and XDG Base Dirs configuration directories

### New Features
- add on_project_start, on_project_first_start, on_project_restart, on_project_exit and on_project_stop hooks for project

## 0.9.0
### Misc
- Temporarily hiding Shorthand entry in README.md to prevent new bug reports
  about the mux symlink being broken
- Use `alias` (bash, zsh) and `abbr` (fish) instead of a symlink to hash `mux`. #401
- replace instances of `File.exists?` (deprecated) with `File.exist?`
- Refactor Config.root

### New Features
- Allow multiple panes to be defined using yaml hash or array #266, #406
- Add `startup_pane` #380
- Add synchronizations panes support #97
- Add `before` and `after` options to synchronization functionality
- Add deprecation warning if `synchronize: true` or `before` is used

### Bugfixes
- Suppress `tmux ls` non-zero exit status/message when no sessions exist (#414)
- Will no longer crash when no panes are specified in a window
- Locking activesupport at < 5.0.0 to prevent broken builds on Ruby < 2.2.3
- Fixed whitespace issues in help

## 0.8.1
### Bugfixes

- Fixed broken shell completions

## 0.8.0
### New features

- Add support for deleting multiple projects at once, using `mux delete <p1> <p2> ...`
- Add stop command to kill tmux sessions

### Bugfixes

- Bugfix for issue with using numbers as window names
- Bugfix for zsh-completion loading throwing an error if tmuxinator is not yet available.
- Bugfix for using `mux delete` to delete local projects

## 0.7.2
- Bugfix for attaching to sessions by prefix when running `start`
- Bugfix for "pane could not be created" error

## 0.7.1
- Bugfix where `mux open` or similar would delete the contents of the file

## 0.7.0
### New features

- Add support for starting in detached mode #307
- Support windows without names #292, #323
- Add per project `.tmuxinator.yml` support #335 :sparkles:
- Support passing args on the command line #343 :tada:

### Bug fixes and Misc
- Fix some RSpec deprecations
- Explain what ERB is in the readme #319
- Prevent project names containing only numbers from raising a NoMethodError #324
- Fix YAML syntax highlighting in readme #325
- Add `asset_path` helper #326
- Switch to just plain Rubocop instead of hound #339
- Fix typo in readme #346
- Fix thor not returning correct exit status #192
- Add gitter badge

## 0.6.11
- Add aliasing of projects to create multiple sessions for a single project #143, #273
- ERB support for projects #267
- Post and attach options #293
- Fix typo in gemspec #294
- Fix completions not searching subdirectory #295
- Remove duplicate attribute #298
- Fix support for tmux 1.8 and below
- Project cleanup #311
- Fix error when no project name is provided #303

## 0.6.10
- Interpret config file as ERB template #255
- Fix zsh completions #262
- Alias `e` to edit and `o` to open #275
- Fix fish completions #280
- Add `startup_window` #282
- Add per window root option #283
- Fix project path detection #274
- Include completions in gemspec #270

## 0.6.9
- Update to RSpec 3.x
- Allow for earlier versions of thor #234, #235
- Remove dependency on git and fix warnings in gemspec #232, #233, #239
- Switch from `which` to `type` to stop errors in OSX 10.10 #236, #237
- Optional project root #185, #144
- Clear rbenv environment variables before starting tmux #208
- Update readme with correct fish completions path #247
- Escape path to deal with special characters #251, #256, #257
- Fix `copy` overwriting files #254, #258

## 0.6.8
- Remove some duplication #212
- Add wemux support #88 - Thanks to Andrew Thal (@athal7)
- Fix typos in readme #217, #216
- Fix encoding bug #229
- Fix specs not running due to changes in thor

## 0.6.7
- Remove use of grep for base-index #171
- Fix bugs in `Tmuxinator::Config.default?` #169
- Fix path for Rails log in directory sample #177
- Add completions for fish shell #179
- Fix grammar in readme #184
- Make commands take precedence over project names #182
- Improve error messages when $EDITOR isn't set #186, #194
- Add confirmation to deletion prompt #197
- Fix broken badge references after organisation move
- Remove dependency on ActiveSupport #199
- Fix compatibility with tmux 1.9

## 0.6.6
- Fix a bug caused by not escaping the root path #145
- Fix bash completion with a single argument #148
- Fix regression where an array of commands for a window wasn't working #149
- Add an option to call tmux wrappers or derivatives #154
- Refactor build\_panes to always return an array #157
- Clean up some branching code using `.presence` #163
- Setup TravisCI test matrix for different tmux versions #164
- Fix some grammar and spelling in readme #166
- Make multiple commands use tmux's `send-keys` rather than just using `&&` for both panes and windows #100

## 0.6.5
- Change deprecation continue message from any key to just the enter key
- Dramatically clean up the readme to be clearer for new users
- Update the contributing guide with references to the GitHub styleguide and add examples of how to leave good commit messages
- Use Erubis to render the project sample and fix a bad binding reference
- Update the sample project to be much simpler
- Fix not working delete command #142
- Fix an error in the bash completion script
- Fix an issue where the wrong project path was being returned
- Fix an issue where command aliases were being ignored

## 0.6.4
- Fixes broken backwards compatibility of multiple pre commands #129
- Fixes tmuxinator ignoring project root when started from within a tmux session #132
- Add gem version badge

## 0.6.3
- Remove stray pry #128
- Allow starting a tmuxinator project while inside a tmux session #130
- Set the tmux layout after pane creation to avoid pane too small errors #131
- Check for both pane-base-index and base-index #126

## 0.6.2
- Also pass command line options to the `base_index` lookup.
- Fixed bug #116.

## 0.6.1
- Remove stray binding.pry
- Fix nil error when creating a new project.

## 0.6.0

- Rewrote core functionality with proper abstractions and unit tests
- Fixed outstanding bugs #72 #89 #90 #93 #101 #102 #103 #104 #109
- Switched to thor for command line argument parsing
- Switched to Erubis for more Rails like ERB
- Added simplecov for test coverage
- Added debug command line option to view generated shell commands
- Added commands and completion options for completion scripts
- Added `pre_window` option for running commands before all panes and windows
- Deprecated `rbenv` in favour of `pre_window`
- Deprecated `rvm` in favour of `pre_window`
- Deprecated `cli_args` in favour of `tmux_options`
- Deprecated `tabs` in favour of `windows`
- Dropped support for Ruby 1.9.2

## 0.5.0
- Added optional socket name support (Thanks to Adam Walters)
- Added auto completion (Thanks to Jose Pablo Barrantes)

## 0.4.0
- Does not crash if given an invalid yaml file format. report it and exit gracefully.
- Removed clunky scripts & shell aliases (Thanks to Dane O'Connor)
- Config files are now rendered JIT (Thanks to Dane O'Connor)
- Can now start sessions from cli (Thanks to Dane O'Connor)

## 0.3.0
- Added pre command (Thanks to Ian Yang)
- Added multiple pre command (Thanks to Bjørn Arild Mæland)
- Using tmux set default-path for project root
- New aliases

## 0.2.0
- Added pane support (Thanks to Aaron Spiegel)
- RVM support (Thanks to Jay Adkisoon)
