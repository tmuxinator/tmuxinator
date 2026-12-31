# frozen_string_literal: true

module Tmuxinator
  class Project
    include Tmuxinator::Util
    include Tmuxinator::Deprecations
    include Tmuxinator::Hooks::Project

    RBENVRVM_DEP_MSG = <<-M
    DEPRECATION: rbenv/rvm-specific options have been replaced by the
    `pre_tab` option and will not be supported in 0.8.0.
    M
    TABS_DEP_MSG = <<-M
    DEPRECATION: The tabs option has been replaced by the `windows` option
    and will not be supported in 0.8.0.
    M
    CLIARGS_DEP_MSG = <<-M
    DEPRECATION: The `cli_args` option has been replaced by the `tmux_options`
    option and will not be supported in 0.8.0.
    M
    SYNC_DEP_MSG = <<-M
    DEPRECATION: The `synchronize` option's current default behaviour is to
    enable pane synchronization before running commands. In a future release,
    the default synchronization option will be `after`, i.e. synchronization of
    panes will occur after the commands described in each of the panes
    have run. At that time, the current behavior will need to be explicitly
    enabled, using the `synchronize: before` option. To use this behaviour
    now, use the 'synchronize: after' option.
    M
    PRE_DEP_MSG = <<-M
    DEPRECATION: The `pre` option has been replaced by project hooks (`on_project_start` and
    `on_project_restart`) and will be removed in a future release.
    M
    POST_DEP_MSG = <<-M
    DEPRECATION: The `post` option has been replaced by project hooks (`on_project_stop` and
    `on_project_exit`) and will be removed in a future release.
    M
    WEMUX_DEP_MSG = <<-M
    DEPRECATION: wemux support will be removed in a future major release, as
    wemux is no longer maintained. If you use it, please tell us at
    https://github.com/tmuxinator/tmuxinator/discussions/1057
    M

    # What tells a pane and its session from those of any other tmux server:
    # the session's ID and when it was created, the server's pid (tmux 2.1+)
    # and the pid of the pane's process
    PANE_IDENTITY =
      "\#{session_id} \#{session_created} \#{pid} \#{pane_pid}"

    APPEND_REFUSED =
      "Cannot append: the tmux commands of this project do not reach the " \
      "current session. Nothing was added to any session."

    NEW_SESSION_FAILED =
      "Could not create the tmux session. No windows were changed."

    # Window names that a tmux target reads as something else: "." starts a
    # pane, "=", "@", "+" and "-" change what follows, and some words mean a
    # window by its place. tmux may also store "#" or "\\" in another form.
    MISREAD_WINDOW_NAME =
      /[.#\\]|\A(?:[=@+-]|\{(?:best|exact)\})|
       \A(?:[!^$]|\{(?:start|last|end|next|previous|current)\})\z/x.
      freeze

    # A word that a shell takes as it is, but for "~". It has no variables, as
    # one that is empty or has a space in it, like IFS, makes other words of it
    PLAIN_WORD = %r{[\w~./:@%+,-]+}.freeze

    # A command that is known to be tmux with options which only say how to
    # reach a server. Nothing else may be run just to list projects.
    PLAIN_TMUX = %r{
      \A(?:#{PLAIN_WORD}/)?tmux
      (?:[ \t]+(?:-[2luN] | -[LSfT][ \t]+(?!-)#{PLAIN_WORD}))*[ \t]*\z
    }x.freeze

    attr_reader :yaml, :force_attach, :force_detach, :custom_name,
                :no_pre_window

    class << self
      include Tmuxinator::Util

      def load(path, options = {})
        yaml = begin
          args = options[:args] || []
          @settings = parse_settings(args)
          @args = args

          content = render_template(path, binding)
          YAML.safe_load(content, aliases: true)
        rescue SyntaxError, StandardError => e
          raise "Failed to parse config file: #{e.message}"
        end

        unless yaml.is_a?(Hash)
          raise "#{path}: the project file must be a mapping, " \
                "such as `name: my-project`"
        end

        new(yaml, options)
      end

      def parse_settings(args)
        settings = args.select { |x| x.match(/.*=.*/) }
        args.reject! { |x| x.match(/.*=.*/) }

        settings.map! do |setting|
          parts = setting.split("=", 2)
          [parts[0], parts[1]]
        end

        Hash[settings]
      end

      # Pairs of project file name and session name for the projects that have
      # a running session. Files named like a running session come first, as
      # in Config.configs. The other files are only read for the name they
      # give, and only if they have no ERB, so that a project that is not
      # running is not run before the confirmation prompt. A session is listed
      # once, for the first file of it in this order. Projects with a tmux
      # server of their own come last.
      def active
        paths = Config.project_paths
        own_server = on_own_server(Config.config_file_basenames, paths)
        sessions = Config.active_sessions
        named = Config.configs(
          active: true, stored_names: true, own_server: own_server
        ) - own_server.keys
        warn_skipped_erb(named, paths)
        pairs = named.map do |config|
          name = plain_session_name(config, paths)
          [config, name || listed_session(config, sessions)]
        end
        unless sessions.empty?
          others = Config.config_file_basenames.uniq - named - own_server.keys
          others.each do |config|
            session = plain_session_name(config, paths)
            pairs << [config, session] if session && sessions.include?(session)
          end
        end
        pairs.select { |_, session| sessions.include?(session) }.uniq(&:last) +
          own_server.compact.uniq(&:last).
          map { |config, (_, session)| [config, session] }
      end

      # Name the projects with "<%" in their file that are not among +active+.
      # They may be running, but only running the ERB could tell. "default" is
      # the template for new projects.
      def warn_skipped_erb(active, paths)
        configs = Config.config_file_basenames.uniq - active - ["default"]
        configs.select! do |config|
          config_content(config, paths)&.b&.include?("<%")
        end
        return if configs.empty?

        warn 'Skipped without checking, as their files contain "<%" (ERB): ' \
             "#{configs.join(', ')}"
      end

      # The projects among +configs+ whose tmux commands reach another server
      # than plain "tmux" does, each with the process ID of that server and the
      # project's session there, or nil if it is not running. A file with ERB,
      # or with another command than tmux as its "tmux_command", is not run to
      # find out, and counts as one that uses plain "tmux".
      def on_own_server(configs, paths = Config.project_paths)
        projects = configs.uniq.to_h do |config|
          [config, plain_project(config, paths)]
        end
        projects.select! { |_, project| project && project.tmux != "tmux" }
        return {} if projects.empty?

        default_server, = Config.server_sessions("tmux")
        servers = Hash.new do |known, tmux|
          known[tmux] = Config.server_sessions(tmux)
        end
        # Options such as "-f" do not lead to another server
        projects.reject! do |_, project|
          server, = servers[project.tmux]
          server && server == default_server
        end
        projects.transform_values do |project|
          server, sessions = servers[project.tmux]
          session = project.stored_session_name if server
          [server, session] if session && sessions.include?(session)
        end
      end

      # Returns true if any project was skipped because it could not load.
      def stop_all(configs = active.map(&:first))
        paths = Config.project_paths
        projects = configs.map do |config|
          loaded_project(config, paths[config])
        end
        skipped = projects.any?(&:nil?)
        projects.
          compact.
          sort_by { |project| current?(project) ? 1 : 0 }.
          each { |project| Kernel.system(project.kill) }
        skipped
      end

      private

      def loaded_project(config, file)
        Config.validate(name: config, listed_file: file)
      rescue StandardError => e
        warn "Skipping #{config}: #{e.message}"
      end

      def current?(project)
        # Compare bytes, as the locale may not be able to hold the name
        project.stored_session_name.b == current_session_name.b &&
          on_current_server?(project)
      end

      # Whether the project uses the tmux server that plain "tmux" reaches. Also
      # true if that is unknown: for another command than tmux, which is not run
      # to find out, and before tmux 2.1, which gives no process ID.
      def on_current_server?(project)
        return true if project.tmux == "tmux" || !plain_tmux?(project)

        servers = [project.tmux, "tmux"].map do |tmux|
          Config.server_sessions(tmux).first.to_s
        end
        servers.include?("") || servers.uniq.one?
      end

      def plain_tmux?(project)
        "#{project.tmux_command}#{project.tmux_options}".match?(PLAIN_TMUX)
      end

      # The running session that a file named like one belongs to
      def listed_session(config, sessions)
        stored = SessionName.stored(SessionName.rewrite(config)) do
          Config.server_version
        end
        sessions.detect { |session| [config, stored].include?(session) }
      end

      # The session that a project file names itself, read from the file
      # alone. A file with ERB is not rendered here, as that would run its
      # code; a project whose name differs from its file name and that uses
      # ERB is left to `tmuxinator stop <project>`.
      def plain_session_name(config, paths)
        yaml = plain_yaml(config, paths)
        return unless yaml

        name = yaml["project_name"] || yaml["name"]
        return if name.nil? || name.to_s.strip.empty?

        SessionName.stored(SessionName.rewrite(name.to_s)) do
          Config.server_version
        end
      rescue SyntaxError, StandardError
        nil
      end

      # A project whose tmux can be asked for its sessions, or nil if finding
      # out would run its ERB or another command than tmux
      def plain_project(config, paths)
        yaml = plain_yaml(config, paths)
        return unless yaml

        project = new(yaml)
        project if plain_tmux?(project)
      rescue SyntaxError, StandardError
        nil
      end

      # The text of a project file, or nil if it cannot be read
      def config_content(config, paths)
        path = paths.fetch(config) { Config.project(config) }
        File.read(path) if path && File.file?(path)
      rescue StandardError
        nil
      end

      # The YAML map in a project file without ERB, if there is one
      def plain_yaml(config, paths)
        content = config_content(config, paths)
        return if !content || content.include?("<%")

        yaml = YAML.safe_load(content, aliases: true)
        yaml if yaml.is_a?(Hash)
      end
    end

    def validate!(path = "Your project file")
      validate_windows(path)
      raise "Your project file should include some windows." \
        unless windows?
      raise "Your project file didn't specify a 'project_name'" \
        unless name?

      self
    end

    def initialize(yaml, options = {})
      options[:force_attach] = false if options[:force_attach].nil?
      options[:force_detach] = false if options[:force_detach].nil?

      @yaml = yaml

      set_instance_variables_from_options(options)

      validate_options

      extend Tmuxinator::WemuxSupport if wemux?
    end

    def set_instance_variables_from_options(options)
      @custom_name = options[:custom_name]
      @force_attach = options[:force_attach]
      @force_detach = options[:force_detach]
      @append = options[:append]
      @no_pre_window = options[:no_pre_window]
    end

    def validate_options
      if @force_attach && @force_detach
        raise "Cannot force_attach and force_detach at the same time"
      end

      # A session with an ID exists. Without one, look for it by name.
      if append? && !(append_by_id? || tmux_has_session?(name))
        raise "Cannot append to a session that does not exist"
      end
    end

    def render
      self.class.render_template(Tmuxinator::Config.template, binding)
    end

    def kill
      self.class.render_template(Tmuxinator::Config.stop_template, binding)
    end

    def self.render_template(template, bndg)
      content = read_template(template)
      bndg.eval(Erubi::Engine.new(content).src)
    end

    # Templates and project files are read as UTF-8 whatever the locale. A file
    # that is not valid UTF-8 is read in the locale's encoding.
    def self.read_template(path)
      # Check the raw bytes first: reading as UTF-8 can raise while transcoding
      # to Encoding.default_internal.
      content = File.binread(path).dup.force_encoding(Encoding::UTF_8)
      content.valid_encoding? ? content : File.read(path)
    end

    def windows
      windows_yml = yaml["tabs"] || yaml["windows"]

      @windows ||= (windows_yml || {}).map.with_index do |window_yml, index|
        Tmuxinator::Window.new(window_yml, index, self)
      end
    end

    def root
      root = yaml["project_root"] || yaml["root"]
      blank?(root) ? nil : File.expand_path(root).shellescape
    end

    # In append mode, name identifies the target session, not the project.
    def root_error_name
      return name unless append?

      configured = yaml["project_name"] || yaml["name"]
      blank?(configured) ? name : configured.to_s.shellescape
    end

    def name
      name =
        if append?
          current_session_name
        else
          custom_name || yaml["project_name"] || yaml["name"]
        end
      return if blank?(name)

      name = name.to_s
      # In append mode the name is that of an existing session
      name = append? ? name.tr(".:", "__") : SessionName.rewrite(name)
      name.shellescape
    end

    # Read once, as append mode needs it more than once. tmux gives the bytes of
    # the name even where the locale, such as "C", cannot hold them.
    def current_session_name
      @current_session_name ||=
        super.dup.force_encoding(Encoding::UTF_8).scrub
    end

    # The session name as `tmux ls` and `display-message` show it
    def stored_session_name
      stored_form(name.shellsplit.join) if name?
    end

    # The session part of a target such as "session:1", escaped for the shell
    def tmux_session_target
      return current_session_id.shellescape if append_by_id?

      exact_target? ? "=#{target_session_name}".shellescape : name
    end

    # The session as a whole target, escaped for the shell
    def tmux_session_argument
      return current_session_id.shellescape if append_by_id?
      return tmux_session_name unless exact_target?

      "=#{target_session_name}:".shellescape
    end

    # The session name as an argument to tmux
    def tmux_session_name
      TmuxArgument.escape_shellescaped(name) if name?
    end

    # The name for "new-session -s", which tmux 2.7 and later read as a format
    def tmux_new_session_name
      session = name.shellsplit.join
      return tmux_session_name unless session.include?("#") &&
                                      server_version >= 2.7

      TmuxArgument.escape_format(session, server_version).shellescape
    end

    # The project root as an argument to tmux
    def tmux_root
      tmux_start_directory(root) if root?
    end

    # A root, escaped for the shell, as the argument to "-c", which tmux 1.9
    # and later read as a format. Before 1.8 it is the value of "default-path".
    def tmux_start_directory(path)
      return TmuxArgument.escape_shellescaped(path) unless
        path.include?("#") && server_version >= 1.9

      path = path.shellsplit.join
      TmuxArgument.escape_format(path, server_version).shellescape
    end

    # A window name, escaped for the shell, as the argument to "-n", which
    # tmux 2.7 to 2.9 and 3.1 and later read as a format
    def tmux_window_name(name)
      version = server_version
      expanded = version >= 3.1 || (version >= 2.7 && version < 3.0)

      tmux_label(name, expanded)
    end

    # A pane title, escaped for the shell, as the argument to "select-pane -T",
    # which tmux 2.7 and later read as a format
    def tmux_pane_title(title)
      tmux_label(title, server_version >= 2.7)
    end

    def append?
      @append
    end

    def pre
      Tmuxinator::Hooks.commands_from self, "pre"
    end

    def attach?
      yaml_attach = yaml["attach"].nil? || yaml["attach"]
      force_attach || !force_detach && yaml_attach
    end

    def pre_window
      return if no_pre_window

      params = if rbenv?
                 "rbenv shell #{yaml['rbenv']}"
               elsif rvm?
                 "rvm use #{yaml['rvm']}"
               elsif pre_tab?
                 yaml["pre_tab"]
               else
                 yaml["pre_window"]
               end
      commands = params.is_a?(Array) ? params.flatten : [params]
      if commands.any?(Hash)
        raise "#{pre_tab? ? 'pre_tab' : 'pre_window'}: expected a command, " \
              "not a YAML mapping. Quote the command."
      end

      params && parsed_parameters(params).to_s
    end

    def post
      Tmuxinator::Hooks.commands_from self, "post"
    end

    def tmux
      "#{tmux_command}#{tmux_options}#{socket}"
    end

    def tmux_command
      yaml["tmux_command"] || "tmux"
    end

    # The version of the tmux that this project runs, which decides what the
    # script may ask of tmux. Asked once, as asking runs a command or two. If
    # neither "tmux_command" nor "tmux" tells, write for the newest.
    def tmux_version
      @tmux_version ||=
        Tmuxinator::Config.version(tmux_command) ||
        (Tmuxinator::Config::TMUX_MASTER_VERSION if yaml["tmux_command"])
    end

    def default_path_option
      Tmuxinator::Config.default_path_option(tmux_version)
    end

    # Pane titles need tmux 2.6 both in the client, which has to know the
    # option, and in the server, which has to take it. Without a tmux_command,
    # the client is "tmux", and it alone decides.
    def pane_titles_supported?
      tmux_version >= 2.6 &&
        (!yaml["tmux_command"] || server_version >= 2.6)
    end

    def environment?
      environment = yaml["environment"]
      environment.is_a?(Hash) && !environment.empty?
    end

    def environment_supported?
      tmux_version.to_f >= 3.2 && server_version >= 3.2
    end

    def tmux_startup_pane_command
      "#{tmux} select-pane -t #{startup_pane}"
    end

    def tmux_has_session?(name)
      return false unless name

      # Stderr is dropped in order to prevent "failed to connect to server:
      # Connection refused" error message and non-zero exit status if no tmux
      # sessions exist.
      # Please see issues #402 and #414.
      sessions = Util.read_tmux("#{tmux} ls", tmux: tmux, quiet: true).first
      # Bytes that the locale cannot hold become NUL, which no name contains
      sessions = sessions.scrub("\0")

      # Remove any escape sequences added by `shellescape` in Project#name.
      # Escapes can result in: "ArgumentError: invalid multibyte character"
      # when attempting to match `name` against `sessions`.
      # Please see issue #564.
      unescaped_name = stored_form(name.shellsplit.join(""))

      !(sessions !~ /^#{Regexp.escape(unescaped_name)}:/) ||
        utf8_session?(unescaped_name)
    end

    def socket
      if socket_path
        " -S #{TmuxArgument.escape_expandable(socket_path.to_s)}"
      elsif socket_name
        " -L #{TmuxArgument.escape_expandable(socket_name.to_s)}"
      end
    end

    def socket_name
      yaml["socket_name"]
    end

    def socket_path
      yaml["socket_path"]
    end

    def tmux_options
      if cli_args?
        " #{yaml['cli_args'].to_s.strip}"
      elsif tmux_options?
        " #{yaml['tmux_options'].to_s.strip}"
      else
        ""
      end
    end

    def last_window_index
      target = " -t #{current_session_id.shellescape}" if append_by_id?
      command = "tmux list-windows#{target} -F '#I'"
      Util.read_tmux(command).first.split.last.to_i
    end

    def base_index
      return last_window_index + 1 if append?

      get_base_index.to_i
    end

    def pane_base_index
      get_pane_base_index.to_i
    end

    def startup_window
      selector_argument(startup_window_selector)
    end

    def startup_pane
      pane =
        if blank?(yaml["startup_pane"])
          pane_base_index
        else
          yaml["startup_pane"]
        end

      word = selector_word(pane, configured_pane_titles)
      selector_argument("#{startup_window_selector}.#{word}")
    end

    def tmux_options?
      yaml["tmux_options"]
    end

    def windows?
      windows.any?
    end

    def root?
      !root.nil?
    end

    # False when no window starts in the project root, which may then be missing
    def root_required?
      root? && !(windows? && windows.all?(&:own_root?))
    end

    def name?
      !name.nil?
    end

    def window(index)
      append? ? ":#{index}" : "#{name}:#{index}"
    end

    def send_pane_command(cmd, window_index, _pane_index)
      send_keys(cmd, window_index)
    end

    def send_keys(cmd, window_index)
      if cmd.empty?
        ""
      else
        keys = TmuxArgument.escape(cmd).shellescape
        "#{tmux} send-keys -t #{window(window_index)} #{keys} C-m"
      end
    end

    def deprecations
      deprecation_checks.zip(deprecation_messages).
        inject([]) do |deps, (chk, msg)|
        deps << msg if chk
        deps
      end
    end

    def deprecation_checks
      [
        rvm_or_rbenv?,
        tabs?,
        cli_args?,
        legacy_synchronize?,
        pre?,
        post?,
        wemux?
      ]
    end

    def deprecation_messages
      [
        RBENVRVM_DEP_MSG,
        TABS_DEP_MSG,
        CLIARGS_DEP_MSG,
        SYNC_DEP_MSG,
        PRE_DEP_MSG,
        POST_DEP_MSG,
        WEMUX_DEP_MSG
      ]
    end

    def rvm_or_rbenv?
      rvm? || rbenv?
    end

    def tabs?
      yaml["tabs"]
    end

    def get_pane_base_index
      tmux_config["pane-base-index"]
    end

    def get_base_index
      tmux_config["base-index"]
    end

    def show_tmux_options
      command = show_options_command
      # All global options come first, for tmux_new_session_size: before 2.9,
      # asking for "default-size" by name is an error. The indexes are asked
      # for last, so that they win.
      "#{command} start-server\\; " \
        "show-option -g\\; " \
        "show-window-option -g\\; " \
        "show-option -g base-index\\; " \
        "show-window-option -g pane-base-index\\;"
    end

    def tmux_new_session_command
      return if append?

      window = windows.first.tmux_window_name_option
      "#{tmux} new-session -d -s #{tmux_new_session_name}" \
        "#{tmux_environment_options} #{window}"
    end

    # A second try of "new-session", which the script runs when the first one
    # fails. Reading the options starts a tmux server when none is running. It
    # has no session, so it exits at once, and "new-session" can connect to it
    # just before it is gone ("server exited unexpectedly"). Once that try has
    # failed, the server is gone and the second try starts a new one. The braces
    # keep a compound tmux_command, such as "true && tmux", in the second try.
    def tmux_new_session_retry
      return if append?

      " || { #{tmux_new_session_command}#{tmux_new_session_size}; }"
    end

    # What follows "new-session" in the script. The session may have appeared
    # since it was looked for, as the hooks can take a while, and the commands
    # after this one would replace its windows.
    def tmux_new_session_check
      return if append?

      " || { echo #{NEW_SESSION_FAILED.shellescape} >&2; exit 1; }"
    end

    # The size arguments for "new-session", or nil to leave the size to tmux.
    # A detached session is 80x24, and tmux 2.6 and later stretch a layout
    # applied at that size on attach, so use the size of the terminal. Inside
    # tmux, the terminal is a pane, which may be smaller than the client.
    def tmux_new_session_size
      return if append? || !ENV["TMUX"].to_s.empty?
      return if tmux_version.to_f < 2.6

      rows, cols = terminal_size
      return unless rows.to_i.positive? && cols.to_i.positive?
      return unless (status_rows = status_line_rows)

      rows -= status_rows
      return unless rows > 24 || cols > 80

      " -x #{[cols, 80].max} -y #{[rows, 24].max}"
    end

    # A script line that stops --append unless the project's tmux command
    # reaches the current session, by looking there for the pane that was the
    # current one. The script asks, as the project root, the hooks and "pre"
    # can all change which server that command talks to.
    def tmux_append_check
      target = "#{current_session_id}:".shellescape
      query = "#{tmux} list-panes -s -t #{target} -F '#{PANE_IDENTITY}'"
      "printf '%s\\n' \"$(#{read_in_script(query)})\" | " \
        "grep -qxF #{current_pane.shellescape} || " \
        "{ echo #{APPEND_REFUSED.shellescape} >&2; exit 1; }"
    end

    # A script line for attaching from inside tmux. It switches the current
    # client to the project session when the project's tmux command reaches
    # the client's server, and otherwise says how to attach to the session on
    # its own server. The first field of $TMUX is the socket of the client's
    # server, and a tmux server reports its socket as socket_path (tmux 2.2
    # and later). Where tmux cannot report it, switch-client runs as before.
    def tmux_attach_inside_command
      query = "#{tmux} display-message -p '\#{socket_path}'"
      socket = "$(#{read_in_script(query)})"
      hint = "The session was started on another tmux server. Attach to it " \
             "with: TMUX= #{tmux} attach-session -t #{tmux_session_argument}"
      switch = "#{tmux} -u switch-client -t #{tmux_session_argument}"
      "tmux_socket=#{socket}; " \
        'if [ -n "$tmux_socket" ] && ' \
        '[ "$tmux_socket" != "${TMUX%,*,*}" ]; ' \
        "then printf '%s\\n' #{hint.shellescape} >&2; " \
        "else #{switch}; fi"
    end

    def tmux_kill_session_command
      "#{tmux} kill-session -t #{tmux_session_argument}"
    end

    def enable_pane_titles?
      yaml["enable_pane_titles"]
    end

    def tmux_set_pane_title_position(tmux_window_target)
      command = set_window_option(tmux_window_target)
      if pane_title_position? && pane_title_position_valid?
        "#{command} pane-border-status #{yaml['pane_title_position']}"
      else
        "#{command} pane-border-status top"
      end
    end

    def tmux_set_pane_title_format(tmux_window_target)
      command = set_window_option(tmux_window_target)
      if pane_title_format?
        "#{command} pane-border-format #{pane_title_format_argument}"
      else
        "#{command} pane-border-format \"\#{pane_index}: \#{pane_title}\""
      end
    end

    def pane_title_position_not_valid_warning
      print_warning(
        "The specified pane title position '#{printable_position}' " \
        "is not valid. Please choose one of: top, bottom, or off."
      )
    end

    def pane_titles_not_supported_warning
      print_warning(
        "You have enabled pane titles in your configuration, but the " \
        "feature is not supported by your version of tmux.\nPlease consider " \
        "upgrading to a version that supports it (tmux >=2.6)."
      )
    end

    def environment_not_supported_warning
      print_warning(
        "Session environment variables require tmux 3.2 or newer " \
        "on both the client and server."
      )
    end

    private

    def validate_windows(path)
      key = yaml["tabs"] ? "tabs" : "windows"
      windows = yaml[key]
      return unless windows
      raise "#{path}: `#{key}` must be a list" unless windows.is_a?(Array)

      windows.each_with_index do |window, index|
        next if window.is_a?(Hash)

        raise "#{path}: entry #{index + 1} of `#{key}` must be a mapping, " \
              "such as `- editor: vim`"
      end
    end

    def tmux_environment_options
      environment = yaml["environment"]
      raise "Your project file's 'environment' must be a mapping." \
        unless environment.nil? || environment.is_a?(Hash)

      return unless environment?

      environment.each_key do |key|
        name = key.to_s
        if name.empty? || name.include?("=")
          raise "Your project file's 'environment' has an invalid name: " \
                "#{name.inspect}"
        end
      end

      environment.each do |key, value|
        if value.is_a?(Array) || value.is_a?(Hash)
          raise "Your project file's 'environment' has an invalid value for " \
                "#{key.to_s.inspect}: expected a scalar."
        end
      end

      return unless environment_supported?

      environment.map do |key, value|
        # tmux consumes one backslash before a trailing semicolon.
        assignment = "#{key}=#{value}".sub(/;\z/) { "\\;" }
        " -e #{assignment.shellescape}"
      end.join
    end

    # --append uses the options of the current session's server, and leaves
    # the project's server alone until the script has checked it
    def show_options_command
      append_by_id? ? "tmux" : tmux
    end

    # Shell that runs +query+, a tmux command, prints what it prints and exits
    # with its status. A server older than 3.2 keeps the pipe from tmux open,
    # so this reads only as far as an end line that it adds itself
    # (tmux/tmux#2659). The shell reads it, as "read" takes nothing past a
    # line, while a command such as BusyBox's "sed" reads ahead.
    def read_in_script(query)
      "{ tmux_status=0; #{query} 2>/dev/null || tmux_status=$?; " \
        'echo; echo "end:$tmux_status"; } | ' \
        "while IFS= read -r line; do " \
        'case $line in (end:*) exit "${line#end:}" ;; esac; ' \
        "printf '%s\\n' \"$line\"; done"
    end

    # A window name or pane title stays a format while it only looks things up.
    # Anything else, which may come from a folder's name through ERB, is shown
    # as written.
    def tmux_label(label, expanded)
      text = label.shellsplit.join
      return TmuxArgument.escape_shellescaped(label) unless
        expanded && !TmuxArgument.simple_format?(text)

      TmuxArgument.escape_format(text, server_version).shellescape
    end

    # The rows and columns of the controlling terminal, if there is one
    def terminal_size
      IO.console&.winsize
    rescue IOError, SystemCallError
      nil
    end

    # The rows of the status line, or nil to leave the size to tmux: when its
    # options are unknown, or the user has chosen how windows are sized
    def status_line_rows
      status, default_size, window_size =
        tmux_config.values_at("status", "default-size", "window-size")
      return if status.nil? || window_size == "manual"
      # tmux 2.9 quotes the value
      return if default_size && default_size.delete('"') != "80x24"

      status == "off" ? 0 : [status.to_i, 1].max
    end

    # In append mode the name comes from tmux, so it is already as tmux has it
    def stored_form(session, listed: true)
      return session if append?

      SessionName.stored(session, listed: listed) { server_version }
    end

    # The session name as a target has to give it
    def target_session_name
      stored_form(name.shellsplit.join, listed: false)
    end

    # Whether tmux would read the name as something other than a session name,
    # or not match it, unless told to match it exactly with "=" (tmux 2.1+)
    def exact_target?
      return false unless name?

      session = name.shellsplit.join
      special = session.start_with?("=", "@", "%", "{exact}") ||
                %w[~ {marked} {mouse} {active} {current}].include?(session) ||
                session.include?("\\") || stored_form(session).include?("\\")
      special && server_version >= 2.1
    end

    # Whether to target the current session by its ID, which finds it whatever
    # its name. tmux before 1.8 has no IDs, so the name has to do there.
    def append_by_id?
      append? && !current_pane.nil?
    end

    # The identity of the current pane; nil outside tmux and before 1.8
    def current_pane
      return @current_pane if defined?(@current_pane)

      if ENV.key?("TMUX")
        command = "tmux display-message -p \"#{PANE_IDENTITY}\""
        identity = Util.read_tmux(command).first.chomp
      end
      @current_pane = (identity if identity.to_s.start_with?("$"))
    end

    def current_session_id
      current_pane.split.first
    end

    # How names and formats are read and stored is up to the running server,
    # which may not be of the version of tmux_command. --append asks the current
    # session's server.
    def server_version
      @server_version ||= Tmuxinator::Config.server_version(
        show_options_command, client: tmux_version
      )
    end

    # When the locale is not UTF-8, `tmux ls` replaces non-ASCII characters
    # unless given -u. This is only a fallback, as wrappers set through
    # tmux_command may not accept -u.
    def utf8_session?(name)
      return false if name.ascii_only? || name.encoding != Encoding::UTF_8

      output, = Util.read_tmux("#{tmux} -u ls", tmux: tmux, quiet: true)
      sessions = output.dup.force_encoding(Encoding::UTF_8).scrub
      !(sessions !~ /^#{Regexp.escape(name)}:/)
    end

    def blank?(object)
      (object.respond_to?(:empty?) && object.empty?) || !object
    end

    def tmux_config
      @tmux_config ||= extract_tmux_config
    end

    def extract_tmux_config
      options_hash = {}

      Util.read_tmux(show_tmux_options, tmux: show_options_command).first.
        encode("UTF-8", invalid: :replace).
        split("\n").
        map do |entry|
        key, value = entry.split("\s")
        options_hash[key] = value
        options_hash
      end

      options_hash
    end

    def legacy_synchronize?
      (synchronize_options & [true, "before"]).any?
    end

    def synchronize_options
      window_options.map do |option|
        option["synchronize"] if option.is_a?(Hash)
      end
    end

    def window_options
      window_definitions.map(&:values).flatten
    end

    def parsed_parameters(parameters)
      parameters.is_a?(Array) ? parameters.join("; ") : parameters
    end

    def wemux?
      yaml["tmux_command"] == "wemux"
    end

    # pane_title_format for the shell. tmux reads it as a format, so one that
    # could run a command, which may come from a folder's name through ERB, is
    # shown as written.
    def pane_title_format_argument
      format = yaml["pane_title_format"].to_s
      format = if TmuxArgument.border_format?(format)
                 TmuxArgument.escape(format)
               else
                 TmuxArgument.escape_format(format, server_version)
               end
      # Double quotes keep the script readable where the shell changes nothing
      format =~ /["`$\\]/ ? format.shellescape : "\"#{format}\""
    end

    # pane_title_position for a warning that the script prints with printf
    def printable_position
      yaml["pane_title_position"].to_s.gsub(/[^\w .-]/, "?")
    end

    def pane_title_position?
      yaml["pane_title_position"]
    end

    def pane_title_position_valid?
      ["top", "bottom", "off"].include? yaml["pane_title_position"]
    end

    def pane_title_format?
      yaml["pane_title_format"]
    end

    # Thor decides on the color, as it does for tmuxinator's other colored
    # messages. The script takes over this process and its output.
    def print_warning(message)
      format = Thor::Shell::Color.new.set_color("%s", :yellow, true)
      "printf '#{format.gsub("\e", '\\\\033')}\\n' " +
        "WARNING: #{message}".shellescape
    end

    def set_window_option(tmux_window_target)
      "#{tmux} set-window-option -t #{tmux_window_target}"
    end

    def startup_window_selector
      value = (yaml["startup_window"] || base_index).to_s
      window = startup_window_index(value) ||
               selector_word(value, configured_window_names)
      "#{tmux_session_target.shellsplit.join}:#{window}"
    end

    # The index of the configured window that +value+ names, if tmux would not
    # find it by that name, or if another window may have the same name: tmux
    # then finds neither. Digits are left to tmux, which reads them as an index
    # first.
    def startup_window_index(value)
      names = configured_window_names.map { |other| tmux_reading(other) }
      name = tmux_reading(value)
      name = tmux_reading(shell_word(value)) unless names.include?(name)
      return if name.match?(/\A\d*\z/)
      return unless append? || names.count(name) > 1 ||
                    name.match?(MISREAD_WINDOW_NAME)

      position = names.index(name)
      base_index + position if position
    end

    # A value naming a configured window or pane means that name. Otherwise,
    # as these selectors used to reach the shell unquoted, keep the meaning of a
    # value that the shell read as one word, such as one that was quoted by hand
    # in the project file, and take any other value as written.
    def selector_word(value, configured)
      name = tmux_reading(value.to_s)
      return name if configured.any? { |other| tmux_reading(other) == name }

      shell_word(value.to_s)
    end

    def shell_word(value)
      words = value.shellsplit
      words.size == 1 ? words.first : value
    rescue ArgumentError # unmatched quote
      value
    end

    # The name tmux stores for a configured value
    def tmux_reading(value)
      SessionName.tmux_reading(value)
    end

    def window_definitions
      yaml["tabs"] || yaml["windows"] || []
    end

    def configured_window_names
      window_definitions.map { |window| window.keys.first.to_s }
    end

    def configured_pane_titles
      window_definitions.map { |window| window.values.first }.grep(Hash).
        flat_map { |window| Array(window["panes"]).grep(Hash) }.
        map { |pane| pane.keys.first.to_s }
    end

    def selector_argument(selector)
      TmuxArgument.escape(selector).shellescape
    end
  end
end
