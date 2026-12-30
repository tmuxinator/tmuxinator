# frozen_string_literal: true

module Tmuxinator
  class Window
    include Tmuxinator::Util

    attr_reader :index, :name, :project

    def initialize(window_yaml, index, project)
      @raw_name = window_yaml.keys.first&.to_s
      @name = TmuxArgument.escape(@raw_name).shellescape if @raw_name
      @yaml = window_yaml.values.first
      @project = project
      @index = index
    end

    def panes
      @panes ||= build_panes(yaml["panes"]) || []
    end

    def _hashed?
      @yaml.is_a?(Hash)
    end

    def yaml
      _hashed? ? @yaml : {}
    end

    def layout
      yaml["layout"]&.shellescape
    end

    def synchronize
      yaml["synchronize"] || false
    end

    # The expanded, joined window root path
    # Relative paths are joined to the project root
    def root
      return _project_root unless _yaml_root

      # The project root is already escaped for the shell
      File.expand_path(_yaml_root, _project_root&.shellsplit&.join).shellescape
    end

    # The root path as an argument to tmux
    def tmux_root
      project.tmux_start_directory(root) if root?
    end

    def _yaml_root
      yaml["root"]
    end

    def _project_root
      project.root if project.root?
    end

    def build_panes(panes_yml)
      return if panes_yml.nil?

      Array(panes_yml).map.with_index do |pane_yml, index|
        commands, title = case pane_yml
                          when Hash
                            [pane_yml.values.first, pane_yml.keys.first]
                          else
                            [pane_yml, nil]
                          end

        commands = [] if commands == {}
        validate_commands(commands)
        Tmuxinator::Pane.new(index, project, self, *commands, title: title)
      end
    end

    def commands
      @commands ||= build_commands(tmux_window_command_prefix, @yaml)
    end

    def build_commands(_prefix, command_yml)
      if command_yml.is_a?(Array)
        validate_commands(command_yml)
        command_yml.map do |command|
          send_keys_command(command) if command
        end.compact
      elsif command_yml && !command_yml.is_a?(Hash) && command_yml != ""
        [send_keys_command(command_yml)]
      else
        []
      end
    end

    def pre
      _pre = yaml["pre"]

      if _pre.is_a?(Array)
        _pre.join(" && ")
      elsif _pre.is_a?(String)
        _pre
      end
    end

    # A relative window root is inside the project root
    def own_root?
      !_yaml_root.nil? && _yaml_root.start_with?("/", "~")
    end

    def root?
      !root.nil?
    end

    def panes?
      panes.any?
    end

    def tmux_window_target
      "#{project.tmux_session_target}:#{index + project.base_index}"
    end

    def tmux_pre_window_command
      return unless project.pre_window

      keys = TmuxArgument.typed(project.pre_window)
      "#{project.tmux} send-keys -t #{tmux_window_target} #{keys} C-m"
    end

    def tmux_window_command_prefix
      "#{project.tmux} send-keys -t #{tmux_window_target}"
    end

    def tmux_window_name_option
      return "" unless name

      "-n #{name.include?('#') ? project.tmux_window_name(name) : name}"
    end

    def tmux_new_window_command
      path = root? ? "#{project.default_path_option} #{tmux_root}" : nil
      "#{project.tmux} new-window #{path} -k -t #{tmux_window_target} #{tmux_window_name_option}"
    end

    def tmux_tiled_layout_command
      "#{project.tmux} select-layout -t #{tmux_window_target} tiled"
    end

    def tmux_focus_pane_command
      "#{project.tmux} select-pane -t #{focused_pane}"
    end

    def tmux_synchronize_panes
      "#{project.tmux} set-window-option -t #{tmux_window_target} synchronize-panes on"
    end

    def tmux_layout_command
      "#{project.tmux} select-layout -t #{tmux_window_target} #{layout}"
    end

    def synchronize_before?
      [true, "before"].include?(synchronize)
    end

    def synchronize_after?
      synchronize == "after"
    end

    private

    def validate_commands(commands)
      values = commands.is_a?(Array) ? commands : [commands]
      return unless values.any?(Hash) || values.any?(Array)

      raise "Window #{@raw_name || index}: expected a command, not a YAML " \
            "mapping or list. Quote the command."
    end

    def send_keys_command(command)
      keys = TmuxArgument.typed(command.to_s)
      "#{tmux_window_command_prefix} #{keys} C-m"
    end

    def focused_pane
      "#{tmux_window_target}.#{tmux_pane_index}"
    end

    def tmux_pane_index
      # Adjust for tmux pane base index
      pane_index + project.pane_base_index
    end

    def pane_index
      focused_pane_config = yaml["focused_pane"]
      # Select the first pane if the user hasn't set focused_pane
      return 0 unless focused_pane_config

      # The user may provide the focused pane index.
      if integer?(focused_pane_config)
        idx = Integer(focused_pane_config)
        return idx if idx >= 0 && panes[idx]

        return 0
      end

      # If no pane with the given name is found fall back to the first pane
      panes.index { |pane| pane.title == focused_pane_config.to_s.shellescape } || 0
    end

    def integer?(str)
      !!Integer(str)
    rescue StandardError
      false
    end
  end
end
