# frozen_string_literal: true

module Tmuxinator
  class Pane
    attr_reader :commands, :project, :index, :tab, :title

    def initialize(index, project, tab, *commands, title: nil)
      @commands = commands
      @index = index
      @project = project
      @tab = tab
      @title = title.to_s.shellescape unless title.nil?
    end

    def tmux_window_and_pane_target
      "#{project.tmux_session_target}:#{window_index}.#{pane_index}"
    end

    def tmux_pre_command
      _send_text(tab.pre) if tab.pre
    end

    def tmux_pre_window_command
      _send_text(project.pre_window) if project.pre_window
    end

    def tmux_main_command(command)
      if command
        _send_text(command.to_s)
      else
        ""
      end
    end

    def tmux_set_title
      unless title.nil?
        _set_title(title)
      end
    end

    def name
      project.name
    end

    def window_index
      tab.index + project.base_index
    end

    def pane_index
      index + tab.project.pane_base_index
    end

    def tmux_split_command
      path = if tab.root?
               "#{Tmuxinator::Config.default_path_option} #{tab.tmux_root}"
             end
      "#{project.tmux} splitw #{path} -t #{tab.tmux_window_target}"
    end

    def last?
      index == tab.panes.length - 1
    end

    private

    def _send_text(text)
      _send_target(TmuxArgument.escape(text).shellescape)
    end

    def _send_target(keys)
      _send_keys(tmux_window_and_pane_target, keys)
    end

    def _send_keys(target, keys)
      "#{project.tmux} send-keys -t #{target} #{keys} C-m"
    end

    def _set_title(title)
      target = tmux_window_and_pane_target
      argument = if title.include?("#")
                   project.tmux_pane_title(title)
                 else
                   TmuxArgument.escape_shellescaped(title)
                 end
      "#{project.tmux} select-pane -t #{target} -T #{argument}"
    end
  end
end
