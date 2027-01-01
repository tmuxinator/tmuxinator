function __fish_tmuxinator_needs_project
    set -l cmd (commandline -opc)
    # A project name on its own is shorthand for start.
    test (count $cmd) -eq 1; and return 0
    switch "$cmd[2]"
        case delete d rm
            return 0
        case start s stop st debug copy c cp open o edit e
            # Recognize -a so argparse can reach -n or -p in a cluster like -an.
            argparse -i -s 'a/attach' 'n/name=' 'p/project-config=' -- $cmd[3..] 2>/dev/null
            or return 1
            for word in $argv
                string match -q -- '-*' "$word"; or return 1
            end
            return 0
        case '*'
            return 1
    end
end

complete -c tmuxinator -f -n 'contains -- (commandline -opc)[2] start s stop st debug copy c cp open o edit e'
complete -c tmuxinator -f -n __fish_use_subcommand -a '(tmuxinator commands)'
complete -c tmuxinator -f -n __fish_tmuxinator_needs_project -a '(tmuxinator completions start)'
complete -c tmuxinator -n 'contains -- (commandline -opc)[2] start s stop st debug' -s p -l project-config -r -F
complete -c tmuxinator -n 'contains -- (commandline -opc)[2] start s debug' -s a -l attach -f
