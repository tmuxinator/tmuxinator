#!/bin/bash


  # Clear rbenv variables before starting tmux
  unset RBENV_VERSION
  unset RBENV_DIR

cd /workspace/pane-titles
tmuxinator_cd_status=$?
if [ "$tmuxinator_cd_status" != 0 ]; then
  # The root is missing: run on_project_start from the nearest existing
  # folder above it, not from wherever tmuxinator was invoked, so a hook
  # that creates or clones the root can use a relative path.
  tmuxinator_cd_ancestor=/workspace/pane-titles
  while [ ! -d "$tmuxinator_cd_ancestor" ]; do
    tmuxinator_cd_ancestor=${tmuxinator_cd_ancestor%/*}
    [ -n "$tmuxinator_cd_ancestor" ] || tmuxinator_cd_ancestor=/
  done
  cd "$tmuxinator_cd_ancestor" || true
fi

# Run on_project_start command.
tmuxinator_cd_dir=$PWD
(exit $tmuxinator_cd_status)


# on_project_start may create a root that was missing, so try it once more.
[ "$tmuxinator_cd_status" = 0 ] || { [ "$PWD" != "$tmuxinator_cd_dir" ] && [ -d /workspace/pane-titles ]; } || cd /workspace/pane-titles || { printf 'Project %s: cannot enter root %s\n' pane-titles /workspace/pane-titles >&2; exit 1; }


  # Run pre command.
  

  # Run on_project_first_start command.
  

  tmux -L interface new-session -d -s pane-titles -n editor || { tmux -L interface new-session -d -s pane-titles -n editor; } || { echo Could\ not\ create\ the\ tmux\ session.\ No\ windows\ were\ changed. >&2; exit 1; }

  # Set the default path for versions prior to 1.7
  tmux -L interface set-option -t pane-titles default-path /workspace/pane-titles 1>/dev/null

  printf '%s\n' WARNING:\ You\ have\ enabled\ pane\ titles\ in\ your\ configuration,\ but\ the\ feature\ is\ not\ supported\ by\ your\ version\ of\ tmux.'
'Please\ consider\ upgrading\ to\ a\ version\ that\ supports\ it\ \(tmux\ \>\=2.6\).

  # Create windows.
  tmux -L interface new-window default-path /workspace/pane-titles -k -t pane-titles:0 -n editor


  # Window "editor"


  tmux -L interface send-keys -t pane-titles:0.0 bundle\ exec\ vim C-m

  tmux -L interface splitw default-path /workspace/pane-titles -t pane-titles:0
  tmux -L interface select-layout -t pane-titles:0 tiled
  tmux -L interface send-keys -t pane-titles:0.1 tail\ -f\ log/test.log C-m

  tmux -L interface select-layout -t pane-titles:0 tiled

  tmux -L interface select-layout -t pane-titles:0 
  tmux -L interface select-pane -t pane-titles:0.0


  tmux -L interface select-window -t pane-titles:0
  tmux -L interface select-pane -t pane-titles:0.0

  if [ -z "$TMUX" ]; then
    tmux -L interface -u attach-session -t pane-titles
  else
    tmux_socket=$({ tmux_status=0; tmux -L interface display-message -p '#{socket_path}' 2>/dev/null || tmux_status=$?; echo; echo "end:$tmux_status"; } | while IFS= read -r line; do case $line in (end:*) exit "${line#end:}" ;; esac; printf '%s\n' "$line"; done); if [ -n "$tmux_socket" ] && [ "$tmux_socket" != "${TMUX%,*,*}" ]; then printf '%s\n' The\ session\ was\ started\ on\ another\ tmux\ server.\ Attach\ to\ it\ with:\ TMUX\=\ tmux\ -L\ interface\ attach-session\ -t\ pane-titles >&2; else tmux -L interface -u switch-client -t pane-titles; fi
  fi



# Run on_project_exit command.
