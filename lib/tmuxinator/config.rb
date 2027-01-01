# frozen_string_literal: true

module Tmuxinator
  class Config
    LOCAL_DEFAULTS = ["./.tmuxinator.yml", "./.tmuxinator.yaml"].freeze
    NO_LOCAL_FILE_MSG = "Project file at ./.tmuxinator.yml doesn't exist."
    # Not raised by tmuxinator; kept, as it is public
    NO_PROJECT_FOUND_MSG = "Project could not be found."
    TMUX_MASTER_VERSION = Float::INFINITY
    # A version as tmux reports it, such as "3.4", "next-3.9" or "master"
    REPORTED_VERSION = /(?:[a-z]+-|v)?\d\S*|master/.freeze
    # What tmux says instead of a version where a server is running but is too
    # old to tell. 2.7 to 3.1c say the first when they have no sessions. Where
    # no server is running, it says "no server running" or "error connecting".
    OLD_SERVER_ERRORS = [
      "no current target",
      Tmuxinator::Util::TOO_OLD_SERVER,
    ].freeze

    NO_SERVER = Regexp.union(
      /\Ano server running on .+\n?\z/,
      /\Aerror connecting to .+ \(No such file or directory\)\n?\z/
    )

    class << self
      # The directory (created if needed) in which to store new projects
      def directory(create: true)
        return environment if environment?
        return xdg if xdg?
        return home if home?

        # No project directory specified or existent, default to XDG:
        FileUtils::mkdir_p(xdg) if create
        xdg
      end

      def home
        "#{ENV['HOME']}/.tmuxinator"
      end

      def home?
        File.directory?(home)
      end

      # ~/.config/tmuxinator unless $XDG_CONFIG_HOME has been configured to use
      # a custom value. (e.g. if $XDG_CONFIG_HOME is set to ~/my-config, the
      # return value will be ~/my-config/tmuxinator)
      # An empty or relative value is ignored, as the XDG Base Directory
      # Specification asks, so that it does not name a folder in the current one
      def xdg
        xdg_config_directory = ENV.fetch("XDG_CONFIG_HOME", "~/.config")
        unless xdg_config_directory.start_with?("/", "~")
          xdg_config_directory = "~/.config"
        end
        config_home = File.expand_path(xdg_config_directory)
        File.join(config_home, "tmuxinator")
      end

      def xdg?
        File.directory?(xdg)
      end

      # $TMUXINATOR_CONFIG (and create directory) or "".
      def environment
        environment = ENV["TMUXINATOR_CONFIG"]
        return "" if environment.to_s.empty? # variable is unset (nil) or blank

        # A leading "~" is expanded, as it is for $XDG_CONFIG_HOME: a value
        # such as "~/tmuxinator" set where no shell expands it (a systemd
        # unit, a dotenv file) would otherwise create and use a literal
        # "~" directory under the current one, and the projects in the
        # real folder would not be found. Other relative values are kept
        # as they are.
        if environment.start_with?("~")
          begin
            environment = File.expand_path(environment)
          rescue ArgumentError
            raise Thor::Error, "Can't expand #{environment}: no such user"
          end
        end

        FileUtils::mkdir_p(environment) unless File.directory?(environment)
        environment
      rescue SystemCallError => e
        reason = SystemCallError.new(e.errno).message
        raise Thor::Error, "Can't create #{environment}: #{reason}"
      end

      def environment?
        File.directory?(environment)
      end

      def default_or_sample
        default? ? default : sample
      end

      def sample
        asset_path "sample.yml"
      end

      def default
        "#{directory}/default.yml"
      end

      def default?
        exist?(path: default)
      end

      # The version of the tmux that +command+, a project's "tmux_command",
      # runs. Without one, or if it does not tell, as a wrapper may not, the
      # version of "tmux"; nil if that is not installed either.
      def version(command = nil)
        reported = reported_version(command)
        return number(reported) if reported

        number(`tmux -V`.split(" ")[1]) if Tmuxinator::Doctor.installed?
      end

      def default_path_option(tmux_version = version)
        tmux_version && tmux_version < 1.8 ? "default-path" : "-c"
      end

      # The version of the running server that +tmux+, a command with its
      # options, talks to. That server, not the client, decides how it reads
      # and stores names. Without a server, +client+, the version of the tmux
      # that would start one, or else that of "tmux". An old server that cannot
      # tell its version counts as that of "tmux", which is the one most likely
      # to have started it.
      def server_version(tmux = "tmux", client: nil)
        query = "#{tmux} display-message -p '\#{version}'"
        output, status, errors = Util.query_tmux(query)
        reported = output.b[/\A(#{REPORTED_VERSION})\s*\z/, 1]
        return number(reported) if reported

        client ||= version
        return client unless old_server?(output, status, errors)

        version || client
      end

      def exist?(name: nil, path: nil)
        return File.exist?(path) if path
        return false unless name

        project_path = default_project(name, create: false)
        !global_project(name).nil? ||
          (File.exist?(project_path) && !File.directory?(project_path))
      end

      def local?
        local_project
      end

      # With exact: true, look only in the folders that 'list' shows.
      # Otherwise, a short name in TMUXINATOR_CONFIG takes precedence over
      # even an exact name in a folder that 'list' does not show.
      def global_project(name, exact: false)
        listed = directories
        return project_in(listed, name, exact: true) if exact

        project_in(listed, name) || project_in([xdg, home] - listed, name)
      end

      def local_project
        LOCAL_DEFAULTS.detect { |f| File.exist?(f) }
      end

      def default_project(name, create: true)
        "#{directory(create: create)}/#{name}.yml"
      end

      # Pathname of the given project. Never the local project file, which only
      # validate may choose for a name
      def project(name, exact: false)
        global_project(name, exact: exact) || default_project(name)
      end

      def template
        asset_path "template.erb"
      end

      def stop_template
        asset_path "template-stop.erb"
      end

      def wemux_template
        asset_path "wemux_template.erb"
      end

      # List of all active tmux sessions
      def active_sessions
        output, = Util.read_tmux('tmux list-sessions -F "#S"', quiet: NO_SERVER)
        session_lines(output)
      end

      # The process ID of the server that +tmux+, a command with its options,
      # talks to, and the names of its sessions. The ID is nil without a server
      # or session, and empty if tmux is too old to tell.
      def server_sessions(tmux)
        query = "#{tmux} list-sessions -F '\#{pid} #S'"
        output, _, errors = Util.query_tmux(query)
        if tmux != "tmux" && errors.include?(Util::TOO_OLD_SERVER)
          warn format(Util::OLD_SERVER_MSG, tmux)
        end
        sessions = session_lines(output).map { |line| line.partition(" ") }
        [sessions.first&.first, sessions.map(&:last)]
      end

      # Sorted list of all project file basenames, including duplicates.
      #
      # @param active filter configs by active project sessions
      # @param stored_names also count a config as active if a session has the
      #   name that tmux stores for it, such as "a_b" for "a.b"
      # @param own_server results of Project.on_own_server, if already queried
      # @return [Array<String>] list of project names
      def configs(active: nil, stored_names: false, own_server: nil)
        configs = config_file_basenames
        return configs if active.nil?

        own_server ||= Project.on_own_server(configs)
        running = running_names(configs, stored_names) - own_server.keys +
                  own_server.compact.keys
        active ? configs & running : configs - running
      end

      # List the names of all config files relative to the config directory.
      #
      # If sub-folders are used, those are part of the name too.
      #
      # Example:
      #   $CONFIG_DIR/project.yml -> project
      #   $CONFIG_DIR/other.yaml -> other
      #   $CONFIG_DIR/sub/project.yml -> sub/project
      #   $HOME_CONFIG_DIR/project.yml -> project
      #
      # @return [Array<String] a list of config file names
      def config_file_basenames
        directories.flat_map do |directory|
          project_files(directory).map do |path|
            relative_name(path, directory)
          end
        end.sort
      end

      # The file that Config.project gives for each name in
      # config_file_basenames, from one look at the folders, so that a caller
      # with many names does not look through them once for each
      def project_paths
        directories.each_with_object({}) do |directory, paths|
          project_files(directory).each do |path|
            paths[relative_name(path, directory)] ||= path
          end
        end
      end

      # Existent directories which may contain project files
      # Listed in search order
      # Used by `implode` and `list` commands
      def directories
        if environment?
          [environment]
        else
          [xdg, home].select { |d| File.directory? d }
        end
      end

      # Sorted pathnames of all project files in 'directory' and its sub-folders
      def project_files(directory)
        escaped = directory.b.gsub(/[\\*?\[\]{}]/) { |char| "\\#{char}" }
        escaped.force_encoding(directory.encoding)
        Dir.glob("#{escaped}/**/*.{yml,yaml}").sort.
          reject { |path| File.directory?(path) }
      end

      def valid_project_config?(project_config)
        return false unless project_config
        unless exist?(path: project_config)
          raise "Project config (#{project_config}) doesn't exist."
        end

        true
      end

      def valid_local_project?(name)
        return false if name
        raise NO_LOCAL_FILE_MSG unless local?

        true
      end

      def valid_standard_project?(name)
        return false unless name
        raise "Project #{name} doesn't exist." unless exist?(name: name)

        true
      end

      def validate(options = {})
        name = options[:name]
        options[:force_attach] ||= false
        options[:force_detach] ||= false
        project_config = options.fetch(:project_config, false)
        # The file of the name, if the caller has it from project_paths
        listed_file = options[:listed_file]
        # A name without a project file of its own may be that of the local
        # project, which only reading that file can tell. A word that begins
        # with "-" is an unknown option, never the name of the local project
        ask_local = name && !name.start_with?("-") && !project_config &&
                    !listed_file && local? && !exist?(name: name)
        project_file = if valid_project_config?(project_config)
                         project_config
                       elsif ask_local || valid_local_project?(name)
                         local_project
                       elsif listed_file
                         listed_file
                       else
                         # There is a name here, so this raises unless it has
                         # a project
                         valid_standard_project?(name)
                         project(name)
                       end

        project = Tmuxinator::Project.load(project_file, options)
        if ask_local && !means_local_project?(name, project)
          raise "Project #{name} doesn't exist."
        end

        project.validate!(project_file)
      end

      # Deprecated methods: ignore the 1st, use the 2nd
      alias :root             :directory
      alias :project_in_root  :global_project
      alias :project_in_local :local_project

      private

      # The lines of a session list. In the C locale, tmux before 2.6 lists
      # UTF-8 names that Ruby reads as invalid US-ASCII. Bytes that are not
      # UTF-8 either become NUL, which no name contains.
      def session_lines(list)
        unless list.valid_encoding?
          list = list.dup.force_encoding(Encoding::UTF_8).scrub("\0")
        end
        list.split("\n")
      end

      # What +command+ says its version is, such as "3.4" or "master"
      def reported_version(command)
        return if command.nil? || command == "tmux"

        Util.version_output(command).b[
          /^tmux[ \t]+(#{REPORTED_VERSION})\s*$/, 1
        ]
      end

      # Whether the answer to the version query shows an old server: it has no
      # "version" format, or a newer client cannot read it, or it has no session
      def old_server?(output, status, errors)
        (status&.success? && output.b.strip.empty?) ||
          OLD_SERVER_ERRORS.any? { |error| errors.to_s.include?(error) }
      end

      def number(tmux_version)
        return TMUX_MASTER_VERSION if tmux_version == "master"

        tmux_version.to_s[/\d+(?:\.\d+)?/, 0].to_f
      end

      # "." or the name that the local project file gives itself
      def means_local_project?(name, project)
        own_name = project.yaml["project_name"] || project.yaml["name"]

        # Compare bytes, as an argument need not be marked as UTF-8
        name == "." || name.b == own_name.to_s.b
      end

      # The names of the running sessions and, with stored_names, of the
      # configs that they are stored forms of
      def running_names(configs, stored_names)
        sessions = active_sessions
        return sessions unless stored_names

        # A session that a config is named as is that config's alone. Every
        # config, with its own session or not, may make another one ambiguous.
        sessions + stored_configs(configs, sessions - configs)
      end

      # The configs that tmux would store under the name of one of the sessions.
      # A session that two configs would be stored as is left to neither, as
      # only their files could tell them apart. Those are not read, so a project
      # whose "name" differs from its file name is not found.
      def stored_configs(configs, sessions)
        return [] if sessions.empty?

        tmux_version = nil
        # A file name that is not valid text cannot be rewritten
        stored = configs.uniq.select(&:valid_encoding?).group_by do |config|
          SessionName.stored(SessionName.rewrite(config)) do
            tmux_version ||= server_version
          end
        end

        stored.values_at(*sessions).compact.select(&:one?).flatten
      end

      def asset_path(asset)
        "#{File.dirname(__FILE__)}/assets/#{asset}"
      end

      # Prefer an exact match across these folders. For a lookup, keep the
      # first matching file name as a fallback. New and copy need exact names.
      def project_in(folders, name, exact: false)
        fallback = nil
        folders.each do |directory|
          next if String(directory).empty?

          project_files(directory).each do |path|
            return path if relative_name(path, directory) == name
            next if exact || fallback

            fallback = path if File.basename(path, ".*") == name
          end
        end
        fallback
      end

      def relative_name(path, directory)
        path.delete_prefix("#{directory}/").delete_suffix(File.extname(path))
      end
    end
  end
end
