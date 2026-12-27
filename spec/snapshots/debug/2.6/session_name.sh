#!/bin/bash


  # Clear rbenv variables before starting tmux
  unset RBENV_VERSION
  unset RBENV_DIR

  tmux start-server;

cd .

# Run on_project_start command.



  # Run pre command.
  

  # Run on_project_first_start command.
  

  # A detached session is 80x24 unless it is given a size, and a layout applied
  # at that size is stretched on attach. Use the size of the terminal instead,
  # but never less than tmux would use. Without a terminal, or where the user
  # has set "window-size manual", give no size.
  tmuxinator_size=$(
    if [ -n "$TMUX" ]; then
      tmux display-message -p '#{client_height} #{client_width}'
    else
      stty size </dev/tty
    fi 2>/dev/null
  )
  [ -n "$tmuxinator_size" ] && tmuxinator_size=$(
    tmux start-server\; show-options -g\; show-window-options -g 2>/dev/null |
      awk -v terminal="$tmuxinator_size" '
        { gsub(/"/, "") }
        $1 == "status" { status = $2 == "on" ? 1 : $2 + 0; found = 1 }
        $1 == "default-size" { split($2, size, "x") }
        $1 == "window-size" { manual = $2 == "manual" }
        END {
          split(terminal, t, " ")
          if (!found || manual || t[1] < 1 || t[2] < 1) exit
          width = size[1] ? size[1] + 0 : 80
          height = size[2] ? size[2] + 0 : 24
          rows = t[1] - status
          cols = t[2] + 0
          if (cols <= width && rows <= height) exit
          print "-x", (cols > width ? cols : width),
                "-y", (rows > height ? rows : height)
        }'
  )
  tmux new-session -d -s home_arpa_lab -n main $(echo $tmuxinator_size)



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
    tmux -u switch-client -t home_arpa_lab
  fi



# Run on_project_exit command.
