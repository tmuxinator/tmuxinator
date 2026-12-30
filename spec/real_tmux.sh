#!/usr/bin/env bash
# Run from the repository root with bundle exec bash spec/real_tmux.sh.
set -eu

version=$(tmux -V)
if [[ "$version" =~ ([0-9]+)\.([0-9]+) ]] && ((BASH_REMATCH[1] * 100 + BASH_REMATCH[2] < 206)); then
  echo "This script needs tmux 2.6 or later for pane titles, found $version" >&2
  exit 1
fi

unset TMUX TMUX_PANE XDG_CONFIG_HOME TMUXINATOR_CONFIG
HOME=$(mktemp -d /tmp/tmuxinator.XXXXXXXX)
# tmux 1.8 ignores TMUX_TMPDIR and puts its socket under TMPDIR.
export HOME TMPDIR="$HOME" TMUX_TMPDIR="$HOME" SHELL=/bin/bash HISTFILE=/dev/null
trap 'tmux kill-server 2>/dev/null || true; rm -rf "$HOME"' EXIT

check() {
  if [[ "$1" != "$2" ]]; then
    echo "Expected '$2', got '$1'" >&2
    exit 1
  fi
}

mkdir -p "$HOME/.config/tmuxinator"
cat > "$HOME/.config/tmuxinator/demo.yml" <<'YAML'
name: demo
enable_pane_titles: true
on_project_restart: echo restart >> "$HOME/events"
on_project_exit: echo exit >> "$HOME/events"
on_project_stop: echo stop >> "$HOME/events"
windows:
  - work:
      synchronize: after
      panes:
        - left: echo one
        - right: echo two
YAML

# A login shell may overwrite the pane titles from its prompt.
echo 'set -g default-command "exec /bin/bash --noprofile --norc"' > "$HOME/.tmux.conf"
tmux new-session -d -s unrelated
ruby bin/tmuxinator start demo --no-attach
pane_ids() { tmux list-panes -t demo:work -F '#{pane_id}'; }
original=$(pane_ids)
check "$(tmux list-panes -t demo:work -F '#{pane_title}')" $'left\nright'
check "$(tmux show-options -wv -t demo:work synchronize-panes)" on

ruby bin/tmuxinator start demo --no-attach
check "$(pane_ids)" "$original"
check "$(tmux list-windows -t demo -F '#W')" work
check "$(cat "$HOME/events")" $'exit\nrestart\nexit'

ruby bin/tmuxinator stop demo
check "$(tmux list-sessions -F '#S')" unrelated
check "$(tail -n 1 "$HOME/events")" stop

# Run --append inside the remaining session.
tmux run-shell -t unrelated 'ruby bin/tmuxinator start demo --append'
check "$(tmux display-message -p -t unrelated:work '#{window_panes}')" 2

ruby bin/tmuxinator start demo --no-attach
tmux has-session -t demo
ruby bin/tmuxinator stop-all -y
check "$(tmux list-sessions -F '#S')" unrelated
check "$(tail -n 1 "$HOME/events")" stop
