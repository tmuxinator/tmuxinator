# Tmuxinator

[![Gem Version](https://img.shields.io/gem/v/tmuxinator)](https://rubygems.org/gems/tmuxinator) [![Integration Tests](https://github.com/tmuxinator/tmuxinator/actions/workflows/ci.yaml/badge.svg)](https://github.com/tmuxinator/tmuxinator/actions/workflows/ci.yaml) [![Coverage Status](https://img.shields.io/coveralls/tmuxinator/tmuxinator.svg)](https://coveralls.io/r/tmuxinator/tmuxinator?branch=master) [![Gitter](https://badges.gitter.im/Join%20Chat.svg)](https://gitter.im/tmuxinator/tmuxinator?utm_source=badge&utm_medium=badge&utm_campaign=pr-badge)

Create and manage tmux sessions easily.

<table>
    <tbody>
        <tr align="center">
            <td>
                <img src="https://user-images.githubusercontent.com/289949/44366875-1a6cee00-a49c-11e8-9322-76e70df0c88b.gif" alt="Screenshot" width="80%" />
            </td>
        </tr>
    </tbody>
</table>

## Installation

### RubyGems
```
gem install tmuxinator
```

### Homebrew
```
brew install tmuxinator
```

Some users have [reported issues](https://github.com/tmuxinator/tmuxinator/issues/841) when installing via Homebrew, so the RubyGems installation is preferred until these are resolved.

tmuxinator aims to be compatible with [the currently maintained versions of Ruby](https://www.ruby-lang.org/en/downloads/).

Some operating systems may provide an unsupported version of Ruby as their "system ruby". In these cases, users should use [RVM](https://rvm.io/) or [rbenv](https://github.com/rbenv/rbenv) to install a supported Ruby version and use that version's `gem` binary to install tmuxinator.

## Editor and Shell

tmuxinator uses your shell's default editor for opening files. If you're not
sure what that is type:

``` bash
echo $EDITOR
```

For me that produces "vim". If you want to change your default editor simply
put a line in ~/.bashrc that changes it. Mine looks like this:

```bash
export EDITOR='vim'
```

## tmux

The recommended version of tmux to use is 1.8 or later. tmux 2.5 had a bug that could keep a session from starting when no other session existed (see [issue 536](https://github.com/tmuxinator/tmuxinator/issues/536)); if you run into it, use 2.6 or later. Your mileage may vary for
versions before 1.8. Refer to the FAQ for any odd behaviour.

## Completion

Your distribution's package manager may install the completion files in the
appropriate location for the completion to load automatically on startup. But,
if you installed tmuxinator via Ruby's `gem`, you'll need to run the following
commands to put the completion files where they'll be loaded by your shell.

### bash
```bash
sudo wget https://raw.githubusercontent.com/tmuxinator/tmuxinator/master/completion/tmuxinator.bash -O /etc/bash_completion.d/tmuxinator.bash
```
### zsh
```bash
sudo wget https://raw.githubusercontent.com/tmuxinator/tmuxinator/master/completion/tmuxinator.zsh -O /usr/local/share/zsh/site-functions/_tmuxinator
```
Note: ZSH's completion files can be put in other locations in your `$fpath`. Please refer to the [manual](http://zsh.sourceforge.net/Doc/Release/Functions.html) for more details.

### fish
```bash
wget https://raw.githubusercontent.com/tmuxinator/tmuxinator/master/completion/tmuxinator.fish -O ~/.config/fish/completions/tmuxinator.fish
```
## Usage

A working knowledge of tmux is assumed. You should understand what windows and
panes are in tmux. If not please consult the [man pages](https://web.archive.org/web/20220308205829/https://man.openbsd.org/OpenBSD-current/man1/tmux.1) for tmux.

### Create a project

Create a project with:

```
tmuxinator new [project]
```

Create a local project where the config file will be stored in the current
working directory (in `.tmuxinator.yml`) instead of the default project
configuration file location (e.g. `~/.config/tmuxinator`):

```
tmuxinator new --local [project]
```

Use `tmuxinator open [project]` to create or open a config in your editor, or
`tmuxinator edit [project]` to edit an existing config without creating a new
one. `new`, `open`, and `edit` are aliased to `n`, `o`, and `e`. tmux uses `.`
and `:` to delimit between sessions, windows and panes, so tmuxinator replaces
them with `_` in the session name. Your default editor (`$EDITOR`) is used to
open the file.
If this is a new project you will see this default config:

```yaml
# ~/.tmuxinator/sample.yml

name: sample
root: ~/

# Optional tmux socket
# socket_name: foo

# Note that the pre and post options have been deprecated and will be replaced by
# project hooks.

# Project hooks

# Runs on project start, always
# on_project_start: command

# Run on project start, the first time
# on_project_first_start: command

# Run on project start, after the first time
# on_project_restart: command

# Run on project exit ( detaching from tmux session )
# on_project_exit: command

# Run on project stop
# on_project_stop: command

# Runs in each window and pane before window/pane specific commands. Useful for setting up interpreter versions.
# pre_window: rbenv shell 2.0.0-p247

# Set environment variables for the whole session (requires tmux 3.2 or newer).
# environment:
#   PROJECT: /home/me/dev/ensemble

# Pass command line options to tmux. Useful for specifying a different tmux.conf.
# tmux_options: -f ~/.tmux.mac.conf

# Change the command to call tmux. This can be used by derivatives/wrappers like byobu.
# tmux_command: byobu

# Specifies (by name or index) which window will be selected on project startup. If not set, the first window is used.
# startup_window: editor

# Specifies (by index) which pane of the startup window will be selected on project startup. If not set, the first pane is used.
# startup_pane: 1

# Controls whether the tmux session should be attached to automatically. Defaults to true.
# attach: false

# Enables the display of pane titles. For example "editor" below. Defaults to false.
# enable_pane_titles: true

# Configures pane title position. Can be: bottom, top, or "off". Note: "off" must be provided in quotes to avoid being interpreted as a boolean false. Defaults to top.
# pane_title_position: bottom

# Configures pane title format. Defaults to "#{pane_index}: #{pane_title}".
# Please see the tmux manpage for details, on valid formats.
# pane_title_format: " [ #T ] "

windows:
  - editor:
      layout: main-vertical
      panes:
        - editor: vim
        - guard
      # Focus a pane by name or index. Indices are based off zero and automatically adjusted to your pane-base-index.
      focused_pane: editor
      # Synchronize all panes of this window, can be enabled before or after the pane commands run.
      # synchronize: after
  - server: bundle exec rails s
  - logs: tail -f log/development.log
```

It's also possible to create a new tmuxinator project from an existing tmux
session. This can be done by running the following command:

```bash
tmuxinator new [project] [session]
```

This will record the windows of the specified tmux session, with their layouts
and the folder of each pane, in the new tmuxinator project. The project root is
the folder of that session's current pane (before tmux 1.9, its `default-path`,
if set). Commands running in the panes and tmux session options are not
recorded. If the project already exists, tmuxinator asks before overwriting it.
Use `--force` to overwrite it without asking.

## Windows

The windows option allows the specification of any number of tmux windows. Each window is denoted by a YAML array entry, followed by a name* and command to be run.

*Users may optionally provide a null YAML value (e.g. `null` or `~`) in place of a named window key, which will cause the window to use its default name (usually the name of their shell).

```yaml
windows:
  - editor: vim
```

### Window specific root

An optional root option can be specified per window:

```yaml
name: test
root: ~/projects/company

windows:
  - small_project:
      root: ~/projects/company/small_project
      panes:
        - start this
        - start that
```

This takes precedence over the main root option.

### Formats in window names and pane titles

tmux reads window names and pane titles as
[formats](https://github.com/tmux/tmux/wiki/Formats). tmuxinator leaves a name
or title as a format when each `#` in it is part of one of these:

- a short alias: `#D`, `#F`, `#H`, `#h`, `#I`, `#P`, `#S`, `#T` or `#W`
- a variable or user option by name, such as `#{pane_index}` or `#{@project}`
- `##` for a literal `#`, or `#[` to start a style

If it contains anything else, such as `#(command)`, a condition or a modifier,
the whole name or title is shown as written. `root` is not affected by this
rule, and `pane_title_format` has [its own](#pane-titles).

## Panes

Panes are optional and are children of window entries, but unlike windows, they do not need a name. In the following example, the `editor` window has 2 panes, one running vim, the other guard.

```yaml
windows:
  - editor:
      layout: main-vertical
      panes:
        - vim
        - guard
```

The layout setting gets handed down to tmux directly, so you can choose from
one of [the five standard layouts](https://web.archive.org/web/20220308205829/https://man.openbsd.org/OpenBSD-current/man1/tmux.1#even-horizontal)
or [specify your own](http://stackoverflow.com/a/9976282/183537).

**Please note the indentation here is deliberate. YAML's indentation rules can be confusing, so if your config isn't working as expected, please check the indentation.** For a more detailed explanation of _why_ YAML behaves this way, see [this](https://stackoverflow.com/questions/50594758/why-isnt-two-spaced-yaml-parsed-like-four-spaced-yaml/50600253#50600253) Stack Overflow question.

**Note:** tmux scales a layout to the size of the window it is applied to. With
tmux 2.6 and later, `tmuxinator start` creates the session at the size of your
terminal, so that layouts are not stretched when you attach. This does not
happen without a terminal (for example from cron), inside tmux (where recent
versions of tmux size the session themselves), or if you have set
`default-size` or `window-size manual`. If you attach later from a terminal of
another size, the layout is scaled to it.

### Pane Titles

Starting with tmux v2.6 it is possible to give a title to panes. tmuxinator shows pane titles only when `enable_pane_titles: true` is set.

```yaml
enable_pane_titles: true

windows:
  - editor:
      layout: main-vertical
      panes:
        - editor: vim
        - guard: guard
```

`pane_title_format` sets the text of the pane border. tmux reads it as a
format when each `#` in it is part of one of these:

- a short alias, `##`, `#,`, `#}` or `#[` to start a style
- a variable or option by name, such as `#{pane_index}`, with at most one
  length (`=10`), padding (`p10`), `b:`, `d:` or `t:` modifier
- a condition on a name or on another `#{...}`, such as `#{?pane_active,a,b}`
- a comparison: `==`, `!=`, `<`, `>`, `<=`, `>=`, `||` or `&&`

With anything else, such as `#(command)`, the whole value is shown as text
instead (tmux still applies styles and time codes such as `%H` to it). If you
need such a format, leave `enable_pane_titles` off and set
`pane-border-status` and `pane-border-format` in your `tmux.conf`. The shell
does not expand `pane_title_format`: use ERB for environment variables, for
example `<%= ENV["USER"] %>`.

### Settings that reach the shell

In `socket_name` and `socket_path`, `~` at the start and `$VAR` or `${VAR}` are
expanded by the shell, and everything else is taken as written. `tmux_command`,
`tmux_options`, `cli_args`, `rbenv`, `rvm`, `pre`, `post`, `pre_window`,
`pre_tab`, the project hooks and the commands of windows and panes are run by
the shell as they are. Do not build them from a folder name or anything else
that someone else chose.

### Focus Pane

Focus a pane within a specific window by specifying `focused_pane` on that window. Focused panes can be specified by their index. Indices start with zero and are automatically adjusted to your tmux `pane-base-index`.

```yaml
windows:
  - editor:
      layout: main-vertical
      panes:
        - vim
        - guard
        - devlog
      focused_pane: 2 # Focus the last pane (for the startup window, see below)
```

When using named panes, you may specify a pane by its name.

```yaml
windows:
  - editor:
      layout: main-vertical
      panes:
        - editor: vim
        - guard: guard
      focused_pane: guard
```

`focused_pane` selects the active pane within that window when the window is configured. The top-level `startup_window` and `startup_pane` options still control which window and pane are finally selected when tmuxinator finishes starting the project. In the startup window (the first window unless `startup_window` is set), the first pane is selected unless `startup_pane` is set, whatever that window's `focused_pane`.

## Project hooks

Project hooks are shell commands that tmuxinator runs around the lifecycle of
a project. They are not tmux hooks and only run when tmuxinator acts on the
project:

- `on_project_start` runs on every `tmuxinator start`.
- `on_project_first_start` runs when `tmuxinator start` creates the project's
  windows, in a new session or with `--append`.
- `on_project_restart` runs when `tmuxinator start` finds an existing session.
- `on_project_exit` runs at the end of the start script. Outside tmux, that is
  after you detach or the session ends. Closing the terminal in which `start`
  attached can skip it, even if the session keeps running. If the hook has to
  run, detach normally and wait for it to finish before you close the terminal.
  With `--no-attach`, `attach: false` or `--append`, or from inside tmux, it
  runs right after startup.
- `on_project_stop` runs on `tmuxinator stop` and `tmuxinator stop-all`, if the
  session is running.

`tmuxinator local` runs the same hooks as `tmuxinator start`.

If tmuxinator cannot enter the project root, `on_project_start` still runs
in the directory you started tmuxinator from. This lets the hook create or
clone the project. Use absolute paths in that hook when the root might be
missing. Before running `on_project_restart`, tmuxinator retries the root.
If it is still unavailable, tmuxinator warns and skips the restart hook.
You can still attach to the existing session.

tmuxinator runs hooks with `/bin/sh`, not with your `$SHELL`, so write them in
POSIX shell syntax or call another shell yourself, for example
`zsh -c '...'`. To run something in every pane, such as activating an
environment, use `pre_window`.

The `pre_window` option is different: tmuxinator sends it to each pane it
configures while starting the project. It does not apply to panes or windows
you create later with tmux (for example with `tmux split-window` or
`tmux new-window`).

To do the same for panes and windows you add to one session, run these in a
shell inside that session after it has started (tmux 2.4 or later). The keys go
to whatever runs in the new pane:

```sh
tmux set-hook after-split-window 'send-keys "rbenv shell 2.0.0-p247" C-m'
tmux set-hook after-new-window 'send-keys "rbenv shell 2.0.0-p247" C-m'
```

See the tmux manual for the available hooks and their scope.

## Interpreter Managers & Environment Variables

To use tmuxinator with rbenv, RVM, NVM etc, use the `pre_window` option.

```yaml
pre_window: rbenv shell 2.0.0-p247
```

These command(s) will run before any subsequent commands in all panes and windows.

### Session environment variables

The `environment` mapping sets the initial environment of the session. Windows
and panes inherit it, including ones opened later. This requires tmux 3.2 or
newer on both the client and server.

```yaml
environment:
  PROJECT: '<%= ENV["HOME"] %>/dev/ensemble'
```

Values are passed literally. Use ERB as shown above to insert values the shell
would otherwise expand. Quote values that YAML would change, such as `"3.10"`
or `"yes"`. `environment` has no effect if the session is already running or
when you use `--append`.

An empty value or `~` sets the variable to an empty string; it does not unset
it.

tmux sets some variables itself in every pane, such as `TERM`, `SHELL` and
`TMUX`. New panes started by tmuxinator get the `PATH` of the shell that ran it,
so use `pre_window` to set `PATH`. Attaching replaces or removes the variables
listed in tmux's `update-environment` option, such as `SSH_AUTH_SOCK`.

## Custom session attachment

You can set tmuxinator to skip auto-attaching to the session by using the `attach` option.

```yaml
attach: false
```
If you want to attach to tmux in a non-standard way (e.g. for a program that makes use of tmux control mode like iTerm2), you can run arbitrary commands by using a project hook:

```yaml
on_project_exit: tmux -CC attach
```

## Passing directly to send-keys

tmuxinator passes commands directly to send keys. This differs from simply chaining commands together using `&&` or `;`, in that
tmux will directly send the commands to a shell as if you typed them in. This allows commands to be executed on a remote server over
SSH for example.

To support this both the window and pane options can take an array as an argument:

```yaml
name: sample
root: ~/

windows:
  - stats:
    - ssh stats@example.com
    - tail -f /var/log/stats.log
  - logs:
      layout: main-vertical
      panes:
        - logs:
          - ssh logs@example.com
          - cd /var/logs
          - tail -f development.log
```

A whole command that is the name of an arrow, function or editing key, such as
`up`, `F2`, `Home`, `Enter`, `Escape`, `Space` or `Tab`, is typed as text, in
upper or lower case. To press Enter, use `C-m`; for Escape, use `C-[`; for Tab,
`C-i`; and for Space, a quoted `" "`. Like any command, each is followed by
Enter. For the names of the arrow and function keys, there is no known spelling
that tmux still reads as the plain key.

## ERB

Project files support [ERB](https://en.wikipedia.org/wiki/ERuby#erb) for reusability across environments. Eg:

```yaml
root: <%= ENV["MY_CUSTOM_DIR"] %>
```

In a local `.tmuxinator.yml`, you can name the project after the current directory, so the same file can be copied to several directories without editing it:

```yaml
# ./.tmuxinator.yml

name: <%= File.basename(Dir.pwd).to_json %>
```

`to_json` adds the quotes, and keeps names with characters such as `"` or `\` intact.

You can also pass arguments to your projects, and access them with ERB. Simple arguments are available in an array named `@args`.

Eg:
```bash
$ tmuxinator start project foo
```

```yaml
# ~/.tmuxinator/project.yml

name: project
root: ~/<%= @args[0] %>

...
```

You can also pass key-value pairs using the format `key=value`. These will be available in a hash named `@settings`.

Eg:
```bash
$ tmuxinator start project workspace=workspace/todo
```

```yaml
# ~/.tmuxinator/project.yml

name: project
root: ~/<%= @settings["workspace"] %>

...
```

For a local project, omit the project name and use `tmuxinator local`.
For example, `tmuxinator local foo env=dev` sets `@args[0]` to `"foo"` and
`@settings["env"]` to `"dev"` in `./.tmuxinator.yml`. `local` also takes the
`--attach`, `--no-attach`, `--name`, `--append` and `--no-pre-window` options of
`start`.

## Project files are code

Treat a project file like a script. ERB tags are evaluated when the file is
loaded, project hooks are run by `/bin/sh` and pane commands by the shell in
the pane. Only load project files that you would be willing to run as a script,
including a local `.tmuxinator.yml` that came with a directory or repository.

## Starting a session

This will fire up tmux with all the tabs and panes you configured, `start` is aliased to `s`.

```
tmuxinator start [project] -n [name] -p [project-config]
```

If you use the optional `[name]` argument, it will start a new tmux session with the custom name provided. This is to enable reuse of a project without tmux session name collision.

If there is a `./.tmuxinator.yml` file in the current working directory, tmuxinator will use it when you give no project name, `.`, or the `name` set in that file. Any other name means the project of that name, and a project of your own comes before the local file. To compare such a name with the one in the local file, tmuxinator reads that file, which runs its ERB code. A `key=value` setting in place of the name is passed to the local file by `start`, `debug` and `stop`. This is primarily intended to be used for sharing tmux configurations in complex development environments.

You can provide tmuxinator with a project config file using the optional `[project-config]` argument (e.g. `--project-config=path/to/my-project.yaml` or `-p path/to/my-project.yaml`). This option will override a `[project]` name (if provided) and a local tmuxinator file (if present).

## Shorthand

You can use a shorter name, such as `mux`, in place of the full name by adding
an alias to your shell's RC file:

```bash
alias mux=tmuxinator
```

```
mux [command]
```

The [shell completion files](#completion) no longer define this alias.

## Other Commands

Copy an existing project. Aliased to `c` and `cp`
```
tmuxinator copy [existing] [new]
```

List all the projects you have configured. Aliased to `l` and `ls`
```
tmuxinator list
```

Stop a project. Aliased to `st`. Pass the same positional arguments and
`key=value` settings you used with `start`. If you gave the session a custom
name, specify it with `-n` or `--name`.

```
tmuxinator stop [project] [args] -n [name] -p [project-config]
```

For example, to stop a session started with
`tmuxinator start myproject foo env=dev -n mysession`, run
`tmuxinator stop myproject foo env=dev -n mysession`.

With a local project file, give `.` as the project before positional
arguments: stop a session started with `tmuxinator local foo` with
`tmuxinator stop . foo`.

Stop all active projects.
```
tmuxinator stop-all
```

It does not run ERB to find out which projects are active, and can warn that it
skipped projects because of that. To stop one of them, use
`tmuxinator stop [project]` with the arguments and `--name` that you started it
with.

Remove a project. Aliased to `rm`
```
tmuxinator delete [project]
```

Remove the project files (`.yml` and `.yaml`) shown by `list` from the
configuration directories, leaving other files and unrelated directories
alone. Remove subdirectories emptied by deleting projects, and remove the
configuration directory if empty. If a configuration directory is a symlink,
remove only the link, not its target. Aliased to `i`
```
tmuxinator implode
```

Examines your environment and identifies problems with your configuration
```
tmuxinator doctor
```

Shows tmuxinator's help. Aliased to `h`
```
tmuxinator help
```

Shows the shell commands that get executed for a project
```
tmuxinator debug [project]
```

Shows tmuxinator's version.
```
tmuxinator version
```

Append a project's windows to the current session (instead of creating a new session)
```
tmuxinator start [project] --append
```

## Project Configuration Location

Using environment variables, it's possible to define which directory
tmuxinator will use when creating or searching for project config
files. (See [PR #511](https://github.com/tmuxinator/tmuxinator/pull/511).)

Tmuxinator will attempt to use the following locations (in this order) when
creating or searching for existing project configuration files:

- `$TMUXINATOR_CONFIG`
- `$XDG_CONFIG_HOME/tmuxinator`
- `~/.tmuxinator`

## FAQ

### Window names are not displaying properly?

Add `export DISABLE_AUTO_TITLE=true` to your `.zshrc` or `.bashrc`

### Commands being lost or corrupted

If a lot of commands or long commands are sent to a pane, and commands or characters seem to be lost or corrupted, it could be that the TTY typeahead buffer is full and losing new characters. This may happen when an earlier command takes a long time to complete. This seems to affect macOS with zsh more than other platforms.

When this occurs, try putting your commands in a separate script and calling that from your tmuxinator configuration using e.g.: `source`.

## Contributing

To contribute, please read the [contributing guide](https://github.com/tmuxinator/tmuxinator/blob/master/CONTRIBUTING.md).

### Interface snapshots

Run the interface snapshot tests with:

```bash
bundle exec rake interface
```

When an intentional change affects the generated shell script output, regenerate
the snapshots with:

```bash
UPDATE_SNAPSHOTS=1 bundle exec rake interface
```

## Accessibility

See [ACCESSIBILITY.md](https://github.com/tmuxinator/tmuxinator/blob/master/ACCESSIBILITY.md) for what helps, the known limits and how to report a problem.

## Star History

<a href="https://www.star-history.com/?repos=tmuxinator%2Ftmuxinator&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=tmuxinator/tmuxinator&type=date&theme=dark&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=tmuxinator/tmuxinator&type=date&legend=top-left" />
   <img alt="Line chart of tmuxinator's total GitHub stars over time, since December 2010" src="https://api.star-history.com/chart?repos=tmuxinator/tmuxinator&type=date&legend=top-left" />
 </picture>
</a>

## Copyright

Copyright (c) 2010-2025 Allen Bargi, Christopher Chow. See LICENSE for further details.
