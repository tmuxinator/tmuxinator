- Take `socket_name` and `socket_path` as written, apart from `~` at the start
  and `$VAR` or `${VAR}`, which the shell still expands. A folder name inserted
  there could run commands. `$(command)`, backticks, wildcards and quoting or
  backslashes of your own no longer work in them
- Stop the shell from expanding `pane_title_format`, and show it as text when
  it holds `#(command)` or another format that is not a lookup, condition,
  comparison or style. Use ERB for environment variables, and remove
  backslashes that you wrote for the shell, such as in `\"` or `\$`
- Print an invalid `pane_title_position` in its warning without running it
