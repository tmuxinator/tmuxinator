#!/bin/bash


  # Clear rbenv variables before starting tmux
  unset RBENV_VERSION
  unset RBENV_DIR

cd /workspace/basic
tmuxinator_cd_status=$?
if [ "$tmuxinator_cd_status" != 0 ]; then
  # The root is missing: run on_project_start from the nearest existing
  # folder above it, not from wherever tmuxinator was invoked, so a hook
  # that creates or clones the root can use a relative path.
  tmuxinator_cd_ancestor=/workspace/basic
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
[ "$tmuxinator_cd_status" = 0 ] || { [ "$PWD" != "$tmuxinator_cd_dir" ] && [ -d /workspace/basic ]; } || cd /workspace/basic || { printf 'Project %s: cannot enter root %s\n' basic /workspace/basic >&2; exit 1; }


  # Run pre command.
  

  # Run on_project_first_start command.
  

  tmux -L interface new-session -d -s basic -n editor || { tmux -L interface new-session -d -s basic -n editor; } || { echo Could\ not\ create\ the\ tmux\ session.\ No\ windows\ were\ changed. >&2; exit 1; }

  # Set the default path for versions prior to 1.7
  tmux -L interface set-option -t basic default-path /workspace/basic 1>/dev/null


  # Create windows.
  tmux -L interface new-window default-path /workspace/basic/app -k -t basic:0 -n editor
  tmux -L interface new-window default-path /workspace/basic -k -t basic:1 -n shell


  # Window "editor"


  tmux -L interface send-keys -t basic:0.0 bundle\ exec\ ruby\ -v C-m
  tmux -L interface send-keys -t basic:0.0 bundle\ exec\ vim C-m

  tmux -L interface splitw default-path /workspace/basic/app -t basic:0
  tmux -L interface select-layout -t basic:0 tiled
  tmux -L interface send-keys -t basic:0.1 bundle\ exec\ ruby\ -v C-m
  tmux -L interface send-keys -t basic:0.1 bundle\ exec\ rake\ test C-m

  tmux -L interface select-layout -t basic:0 tiled

  tmux -L interface select-layout -t basic:0 
  tmux -L interface select-pane -t basic:0.0


  # Window "shell"


  tmux -L interface send-keys -t basic:1.0 bundle\ exec\ ruby\ -v C-m
  tmux -L interface send-keys -t basic:1.0 bin/setup C-m
  tmux -L interface send-keys -t basic:1.0 bundle\ exec\ rake\ test C-m

  tmux -L interface select-layout -t basic:1 tiled

  tmux -L interface select-layout -t basic:1 
  tmux -L interface select-pane -t basic:1.0


  tmux -L interface select-window -t basic:0
  tmux -L interface select-pane -t basic:0.0

  if [ -z "$TMUX" ]; then
    tmux -L interface -u attach-session -t basic
  else
    tmux_socket=$({ tmux_status=0; tmux -L interface display-message -p '#{socket_path}' 2>/dev/null || tmux_status=$?; echo; echo "end:$tmux_status"; } | while IFS= read -r line; do case $line in (end:*) exit "${line#end:}" ;; esac; printf '%s\n' "$line"; done); if [ -n "$tmux_socket" ] && [ "$tmux_socket" != "${TMUX%,*,*}" ]; then printf '%s\n' The\ session\ was\ started\ on\ another\ tmux\ server.\ Attach\ to\ it\ with:\ TMUX\=\ tmux\ -L\ interface\ attach-session\ -t\ basic >&2; else tmux -L interface -u switch-client -t basic; fi
  fi



# Run on_project_exit command.
