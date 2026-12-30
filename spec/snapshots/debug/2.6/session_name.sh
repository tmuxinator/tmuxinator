#!/bin/bash


  # Clear rbenv variables before starting tmux
  unset RBENV_VERSION
  unset RBENV_DIR

cd .

# Run on_project_start command.



  # Run pre command.
  

  # Run on_project_first_start command.
  

  tmux new-session -d -s home_arpa_lab -n main || { tmux new-session -d -s home_arpa_lab -n main; } || { echo Could\ not\ create\ the\ tmux\ session.\ No\ windows\ were\ changed. >&2; exit 1; }



  # Create windows.
  tmux new-window  -k -t home_arpa_lab:0 -n main


  # Window "main"


  
  tmux send-keys -t home_arpa_lab:0.0 echo\ ok C-m

  tmux select-layout -t home_arpa_lab:0 tiled

  tmux select-layout -t home_arpa_lab:0 
  tmux select-pane -t home_arpa_lab:0.0


  tmux select-window -t home_arpa_lab:0
  tmux select-pane -t home_arpa_lab:0.0

  if [ -z "$TMUX" ]; then
    tmux -u attach-session -t home_arpa_lab
  else
    tmux_socket=$({ tmux_status=0; tmux display-message -p '#{socket_path}' 2>/dev/null || tmux_status=$?; echo; echo "end:$tmux_status"; } | while IFS= read -r line; do case $line in (end:*) exit "${line#end:}" ;; esac; printf '%s\n' "$line"; done); if [ -n "$tmux_socket" ] && [ "$tmux_socket" != "${TMUX%,*,*}" ]; then printf '%s\n' The\ session\ was\ started\ on\ another\ tmux\ server.\ Attach\ to\ it\ with:\ TMUX\=\ tmux\ attach-session\ -t\ home_arpa_lab >&2; else tmux -u switch-client -t home_arpa_lab; fi
  fi



# Run on_project_exit command.
