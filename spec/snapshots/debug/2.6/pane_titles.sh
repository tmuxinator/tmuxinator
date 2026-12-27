#!/bin/bash


  # Clear rbenv variables before starting tmux
  unset RBENV_VERSION
  unset RBENV_DIR

  tmux -L interface start-server;

cd /workspace/pane-titles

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
    tmux -L interface start-server\; show-options -g\; show-window-options -g 2>/dev/null |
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
  tmux -L interface new-session -d -s pane-titles -n editor $(echo $tmuxinator_size)



  # Create windows.
  tmux -L interface new-window -c /workspace/pane-titles -k -t pane-titles:0 -n editor


  # Window "editor"

  tmux -L interface set-window-option -t pane-titles:0 pane-border-status bottom
  tmux -L interface set-window-option -t pane-titles:0 pane-border-format "[ #T ]"

  tmux -L interface select-pane -t pane-titles:0.0 -T editor
  tmux -L interface send-keys -t pane-titles:0.0 bundle\ exec\ vim C-m

  tmux -L interface splitw -c /workspace/pane-titles -t pane-titles:0
  tmux -L interface select-layout -t pane-titles:0 tiled
  tmux -L interface select-pane -t pane-titles:0.1 -T logs
  tmux -L interface send-keys -t pane-titles:0.1 tail\ -f\ log/test.log C-m

  tmux -L interface select-layout -t pane-titles:0 tiled

  tmux -L interface select-layout -t pane-titles:0 
  tmux -L interface select-pane -t pane-titles:0.0


  tmux -L interface select-window -t pane-titles:0
  tmux -L interface select-pane -t pane-titles:0.0

  if [ -z "$TMUX" ]; then
    tmux -L interface -u attach-session -t pane-titles
  else
    tmux -L interface -u switch-client -t pane-titles
  fi



# Run on_project_exit command.
