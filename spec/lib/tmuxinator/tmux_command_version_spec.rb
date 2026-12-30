# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"

describe "the tmux version of a project with a tmux_command" do
  let(:dir) { Dir.mktmpdir }
  let(:asked) { File.join(dir, "asked") }
  let(:calls) { File.join(dir, "calls") }

  around do |example|
    env = ENV.to_h
    begin
      example.run
    ensure
      ENV.replace(env)
    end
  end

  before do
    ENV["HOME"] = dir
    ENV["PATH"] = dir
    ENV["TMUXINATOR_CONFIG"] = dir
  end

  after { FileUtils.remove_entry(dir) }

  # An executable that answers "-V" with +says+ and notes that it was asked.
  # +server+ is the version that the running server gives, nil where there is
  # no server, and +sessions+ what it prints when asked for the sessions.
  # +error+ is what it says instead of giving a version.
  def fake_tmux(name, says, server: nil, sessions: "", error: nil)
    error ||= "no server running on /tmp/s" unless server
    answer = if error
               "echo #{error.shellescape} >&2; exit 1"
             else
               "printf '%s\\n' #{server.shellescape}; exit"
             end
    File.join(dir, name).tap do |path|
      File.write(path, <<~SH)
        #!/bin/sh
        echo "#{name} $*" >> '#{calls}'
        case " $* " in
          *'\#{version}'*) #{answer} ;;
          *" -V "*)
            echo #{name} >> '#{asked}'
            printf '%s\\n' #{says.shellescape}
            exit ;;
          *" ls "*|*" list-sessions "*) printf '%s' #{sessions.shellescape} ;;
        esac
      SH
      File.chmod(0o755, path)
    end.shellescape
  end

  def times_asked
    File.exist?(asked) ? File.readlines(asked, chomp: true).tally : {}
  end

  # The commands that asked a server for its version
  def server_queries
    return [] unless File.exist?(calls)

    File.readlines(calls, chomp: true).grep(/\#\{version\}/)
  end

  def yaml(settings = {})
    {
      "name" => "sample",
      "root" => "/tmp",
      "enable_pane_titles" => true,
      "windows" => [{ "w" => { "panes" => [{ "editor" => "ls" }, "ls"] } }],
    }.merge(settings)
  end

  def project(settings = {})
    Tmuxinator::Project.new(yaml(settings))
  end

  # The warning may reach the script as it is or escaped for the shell
  let(:unsupported) { /not\\? supported\\? by\\? your\\? version/ }

  def expect_script_for_new_tmux(script)
    expect(script).to include("-T editor")
    expect(script).to include("new-window -c /tmp")
    expect(script).to include("splitw -c /tmp")
    expect(script).not_to include("default-path")
    expect(script).not_to match(unsupported)
  end

  def expect_script_for_old_tmux(script)
    expect(script).not_to include("-T editor")
    expect(script).to include("new-window default-path /tmp")
    expect(script).to include("splitw default-path /tmp")
    expect(script).to include("set-option -t sample default-path /tmp")
    expect(script).to match(unsupported)
  end

  it "asks a tmux_command with a space in the executable path" do
    fake_tmux("tmux", "tmux 1.6")
    other = fake_tmux("other tmux", "tmux 3.8")

    expect(project("tmux_command" => other).tmux_version).to eq(3.8)
  end

  it "writes for the newer tmux_command, not the older tmux" do
    fake_tmux("tmux", "tmux 1.6")
    other = fake_tmux("other", "tmux 3.8")

    expect_script_for_new_tmux(project("tmux_command" => other).render)
  end

  it "writes for the older tmux_command, not the newer tmux" do
    fake_tmux("tmux", "tmux 3.8")
    other = fake_tmux("other", "tmux 1.6")

    expect_script_for_old_tmux(project("tmux_command" => other).render)
  end

  it "asks a tmux_command once for a script" do
    fake_tmux("tmux", "tmux 1.6")
    other = fake_tmux("other", "tmux 3.8")

    project("tmux_command" => other).render

    expect(times_asked).to eq("other" => 1)
  end

  it "keeps the versions of different projects apart" do
    fake_tmux("tmux", "tmux 2.5")
    fake_tmux("older", "tmux 1.6")
    fake_tmux("newer", "tmux 3.8")
    older = project("tmux_command" => "older")
    newer = project("tmux_command" => "newer")

    expect_script_for_old_tmux(older.render)
    expect_script_for_new_tmux(newer.render)
    expect(project.tmux_version).to eq(2.5)
  end

  {
    "a path" => "%<dir>s/other",
    "a name on the PATH" => "other",
    "arguments" => "other -f /dev/null -L socket",
    "a path under ~" => "~/other",
    "env" => "/usr/bin/env FOO=1 %<dir>s/other",
    "an assignment" => "FOO=1 other",
    "command" => "command other",
  }.each do |form, command|
    it "asks a tmux_command given as #{form}" do
      fake_tmux("tmux", "tmux 1.6")
      fake_tmux("other", "tmux 3.8")

      asking = project("tmux_command" => format(command, dir: dir.shellescape))

      expect(asking.tmux_version).to eq(3.8)
    end
  end

  {
    "tmux 3.1c" => 3.1,
    "tmux next-3.9" => 3.9,
    "tmux 3.9-rc" => 3.9,
    "tmux openbsd-7.8" => 7.8,
    "tmux v3.5\r" => 3.5,
    "tmux master" => Float::INFINITY,
    "wrapper 5.1\ntmux 3.8a" => 3.8,
  }.each do |says, version|
    it "reads #{says.inspect}" do
      fake_tmux("tmux", "tmux 1.6")
      fake_tmux("other", says)

      expect(project("tmux_command" => "other").tmux_version).to eq(version)
    end
  end

  {
    "usage" => "usage: tmux [-2CDlNuVv] [-c shell-command]",
    "another program's version" => "Screen version 4.09.01",
    "a line that only begins like a version" => "tmux 3 sessions",
    "nothing" => "",
    "bytes that are not text" => "\xff\xfe".b,
  }.each do |output, says|
    it "asks tmux where the tmux_command prints #{output}" do
      fake_tmux("tmux", "tmux 2.5")
      fake_tmux("other", says)

      expect(project("tmux_command" => "other").tmux_version).to eq(2.5)
    end
  end

  it "asks tmux where the tmux_command is missing" do
    fake_tmux("tmux", "tmux 2.5")

    expect(project("tmux_command" => "missing").tmux_version).to eq(2.5)
  end

  it "gives a tmux_command that reads its input none" do
    fake_tmux("tmux", "tmux 2.5")
    File.write(File.join(dir, "other"), "#!/bin/sh\nread -r line\n")
    File.chmod(0o755, File.join(dir, "other"))
    reader, writer = IO.pipe
    stdin = $stdin.dup
    begin
      $stdin.reopen(reader)
      version = Thread.new { Tmuxinator::Config.version("other") }

      expect(version.join(10)&.value).to eq(2.5)
    ensure
      writer.close
      version&.join
      $stdin.reopen(stdin)
      [reader, stdin].each(&:close)
    end
  end

  it "needs no tmux where the tmux_command tells its version" do
    other = fake_tmux("other", "tmux 1.6")

    expect_script_for_old_tmux(project("tmux_command" => other).render)
  end

  it "writes for the newest tmux where nothing tells a version" do
    other = fake_tmux("other", "usage")

    expect(Tmuxinator::Config.version(other)).to be_nil
    expect_script_for_new_tmux(project("tmux_command" => other).render)
  end

  it "has a wemux project ask wemux" do
    fake_tmux("tmux", "tmux 3.8")
    fake_tmux("wemux", "tmux 1.6")

    script = project("tmux_command" => "wemux").render

    expect(script).to include("set-option -t wemux default-path /tmp")
    expect(script).to include("splitw default-path /tmp")
    expect(times_asked).to eq("wemux" => 1)
  end

  describe "where the running server is of another version" do
    def dollar_project(settings = {})
      project({ "name" => "a$b", "tmux_command" => "other" }.merge(settings))
    end

    # The server's version, that of tmux_command, and the session part of a
    # target that the server finds
    [
      ["3.4", "3.8a", "=a\\$b"],
      ["3.3a", "3.8a", "=a\\$b"],
      ["3.1c", "3.4", "a$b"],
      ["3.4", "3.5a", "=a\\$b"],
      ["3.8a", "3.4", "a$b"],
    ].each do |server, client, target|
      it "targets a session as a #{server} server stores it, from #{client}" do
        fake_tmux("tmux", "tmux #{server}")
        fake_tmux("other", "tmux #{client}", server: server)

        script = dollar_project.render

        expect(script).to include(
          "splitw -c /tmp -t #{target.shellescape}:0"
        )
      end
    end

    it "finds the session that the server lists" do
      fake_tmux("tmux", "tmux 3.4")
      fake_tmux(
        "other", "tmux 3.8a", server: "3.4", sessions: "a\\\\$b: 1 windows"
      )

      expect(dollar_project.tmux_has_session?("a\\$b")).to be true
    end

    it "reads names as the server does" do
      fake_tmux("tmux", "tmux 2.6")
      fake_tmux("other", "tmux 3.8a", server: "2.6")

      script = project(
        "name" => "a#S",
        "tmux_command" => "other",
        "windows" => [{ "#W" => { "panes" => [{ "#H" => "ls" }] } }]
      ).render

      expect(script).to include("new-session -d -s #{'a#S'.shellescape} ")
      expect(script).to include("-n #{'#W'.shellescape}")
      expect(script).to include("-T #{'#H'.shellescape}")
    end

    it "reads paths as the server does" do
      fake_tmux("tmux", "tmux 3.1c")
      fake_tmux("other", "tmux 3.8a", server: "3.1c")

      asking = project("tmux_command" => "other", "root" => "/a/#[x]")

      expect(asking.tmux_root.shellsplit).to eq(["/a/##[x]"])
    end

    it "takes the path options from tmux_command" do
      fake_tmux("tmux", "tmux 1.6")
      fake_tmux("other", "tmux 3.8a", server: "1.6")

      script = project("tmux_command" => "other").render

      expect(script).to include("splitw -c /tmp")
      expect(script).not_to include("default-path")
    end

    # What a server without sessions says: 2.7 to 3.1c to their own and newer
    # clients, and 2.x to a 3.x client
    [
      "no current target",
      "server version is too old for client",
    ].each do |error|
      it "goes by tmux where the server says #{error.inspect}" do
        fake_tmux("tmux", "tmux 3.1c")
        fake_tmux("other", "tmux 3.4", error: error)

        asking = project("name" => "a$b", "tmux_command" => "other")
        target = nil

        # An abort would end the whole run of specs, so catch it here
        expect { target = asking.tmux_session_target }.not_to raise_error
        expect(target).to eq("a$b".shellescape)
      end
    end

    # A version query must not be what stops tmuxinator: stop, for one, does
    # nothing where the session is not there
    it "carries on where only the version query finds the server too old" do
      fake_tmux("tmux", "tmux 3.1c")
      fake_tmux(
        "other", "tmux 3.4", error: "server version is too old for client"
      )

      stopping = project("name" => "a$b", "tmux_command" => "other")
      script = nil

      # An abort would end the whole run of specs, so catch it here
      expect { script = stopping.kill }.not_to raise_error
      expect(script).not_to include("kill-session")
    end

    [
      "no server running on /tmp/s",
      "error connecting to /tmp/s (No such file or directory)",
      "server exited unexpectedly",
    ].each do |error|
      it "goes by tmux_command where it says #{error.inspect}" do
        fake_tmux("tmux", "tmux 3.1c")
        fake_tmux("other", "tmux 3.4", error: error)

        asking = project("name" => "a$b", "tmux_command" => "other")

        expect(asking.tmux_session_target).to eq("=a\\$b".shellescape)
      end
    end

    it "goes by tmux_command where the server says something else" do
      fake_tmux("tmux", "tmux 3.8a")
      fake_tmux("other", "tmux 3.4", server: "no version here")

      expect(dollar_project.tmux_session_target).
        to eq("=a\\$b".shellescape)
    end

    # A 3.6 or later client gets nothing from a 2.x server, which does not
    # double a backslash
    it "goes by tmux where the server says nothing" do
      fake_tmux("tmux", "tmux 2.9a")
      fake_tmux("other", "tmux 3.8a", server: "")

      asking = project("tmux_command" => "other")

      expect(asking.send(:server_version)).to eq(2.9)
    end

    it "goes by a newer tmux where an old server cannot tell its version" do
      fake_tmux("tmux", "tmux 3.0a")
      fake_tmux("other", "tmux 2.6", error: "no current target")

      asking = project("tmux_command" => "other")

      expect(asking.send(:server_version)).to eq(3.0)
    end

    it "goes by the client where no server is running" do
      fake_tmux("tmux", "tmux 2.9a")
      fake_tmux("other", "tmux 3.8a")

      asking = project("tmux_command" => "other")

      expect(asking.send(:server_version)).to eq(3.8)
    end

    it "asks the project's server once, with its command and socket" do
      fake_tmux("tmux", "tmux 3.4")
      fake_tmux("other", "tmux 3.8a", server: "3.4")

      dollar_project("socket_name" => "s", "tmux_options" => "-2").render

      expect(server_queries).
        to eq(["other -2 -L s display-message -p \#{version}"])
    end

    it "asks no server where nothing depends on it" do
      fake_tmux("tmux", "tmux 3.4")
      fake_tmux("other", "tmux 3.8a", server: "3.4")

      project("tmux_command" => "other", "enable_pane_titles" => false,
              "windows" => [{ "w" => "ls" }]).render

      expect(server_queries).to be_empty
    end

    it "asks the current session's server when appending" do
      ENV["TMUX"] = "/tmp/socket,1,0"
      fake_tmux("tmux", "tmux 3.8a", server: "2.6")
      fake_tmux("other", "tmux 3.8a", server: "3.8a")
      allow_any_instance_of(Tmuxinator::Project).to receive_messages(
        current_pane: "$1 2 3 4", current_session_name: "here"
      )
      appending = Tmuxinator::Project.new(
        yaml("tmux_command" => "other", "windows" => [{ "#W" => "ls" }]),
        append: true
      )

      expect(appending.windows.first.tmux_window_name_option).
        to eq("-n #{'#W'.shellescape}")
      expect(server_queries).to eq(["tmux display-message -p \#{version}"])
    end
  end

  describe "pane titles" do
    def expect_no_titles(script)
      expect(script).not_to include("select-pane -t sample:0.0 -T")
      expect(script).not_to include("pane-border-status")
      expect(script).to match(unsupported)
    end

    it "are left out where the server is too old for them" do
      fake_tmux("tmux", "tmux 2.5")
      fake_tmux("other", "tmux 3.8a", server: "2.5")

      expect_no_titles(project("tmux_command" => "other").render)
    end

    it "are left out where a server too old to tell may be" do
      fake_tmux("tmux", "tmux 2.1")
      fake_tmux("other", "tmux 2.7", server: "")

      expect_no_titles(project("tmux_command" => "other").render)
    end

    it "are left out where the client is too old for them" do
      fake_tmux("tmux", "tmux 3.8a")
      fake_tmux("other", "tmux 2.5", server: "3.8a")

      expect_no_titles(project("tmux_command" => "other").render)
    end

    it "are set where client and server are 2.6 or later" do
      fake_tmux("tmux", "tmux 2.5")
      fake_tmux("other", "tmux 2.6", server: "2.6")

      expect_script_for_new_tmux(project("tmux_command" => "other").render)
    end

    it "are left out for named panes without enable_pane_titles too" do
      fake_tmux("tmux", "tmux 2.5")
      fake_tmux("other", "tmux 3.8a", server: "2.5")

      script = project(
        "enable_pane_titles" => false, "tmux_command" => "other"
      ).render

      expect(script).not_to include("-T editor")
      expect(script).not_to match(unsupported)
    end

    it "asks no server where there are none to set" do
      fake_tmux("tmux", "tmux 3.8a")
      fake_tmux("other", "tmux 3.8a", server: "3.8a")

      project(
        "enable_pane_titles" => false,
        "tmux_command" => "other",
        "windows" => [{ "w" => { "panes" => ["ls", "ls"] } }]
      ).render

      expect(server_queries).to be_empty
    end

    it "asks no server for a client too old for them" do
      fake_tmux("tmux", "tmux 3.8a")
      fake_tmux("other", "tmux 2.5", server: "3.8a")

      project("tmux_command" => "other").render

      expect(server_queries).to be_empty
    end

    it "asks no server without a tmux_command" do
      fake_tmux("tmux", "tmux 3.8a", server: "2.5")

      script = project.render

      expect(script).to include("-T editor")
      expect(server_queries).to be_empty
    end
  end

  describe "listing running projects" do
    # 3.2 and later double the backslash
    let(:name) { "a\\b" }
    let(:stored) { "a\\\\b" }
    let(:marker) { File.join(dir, "ran") }
    let(:command) { "echo >> '#{marker}'; other" }

    def project_file(file, settings = {})
      content = YAML.dump(
        yaml("name" => name, "tmux_command" => command).merge(settings)
      )
      File.write(File.join(dir, "#{file}.yml"), content)
    end

    # The version of tmux, and what its server answers
    [["3.1c", "3.8a"], ["3.8a", ""], ["3.8a", nil]].each do |client, server|
      context "with a #{client} tmux and a server saying #{server.inspect}" do
        before do
          fake_tmux(
            "tmux", "tmux #{client}", server: server, sessions: "#{stored}\n"
          )
        end

        it "lists a project by its file name, running no tmux_command" do
          project_file(name)
          project_file("idle", "name" => "c$d")

          configs = Tmuxinator::Config.configs(
            active: true, stored_names: true
          )

          expect(configs).to eq([name])
          expect(File).not_to exist(marker)
        end

        it "finds the session a file names, running no tmux_command" do
          project_file("file")
          project_file("idle", "name" => "c$d")

          expect(Tmuxinator::Project.active).to eq([["file", stored]])
          expect(File).not_to exist(marker)
        end
      end
    end
  end

  describe "the warning about an unsupported version" do
    def tmuxinator(*args)
      env = { "PATH" => "#{dir}:#{@path}", "TMUX" => nil }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)
      Open3.capture3(env, RbConfig.ruby, bin, *args, chdir: dir, stdin_data: "")
    end

    before do
      @path = "/usr/bin:/bin"
      File.write(
        File.join(dir, "sample.yml"),
        YAML.dump(yaml("tmux_command" => "other"))
      )
      FileUtils.cp(
        File.join(dir, "sample.yml"), File.join(dir, ".tmuxinator.yml")
      )
    end

    %w[1.8 3.8b 3.9 3.10 master].each do |version|
      it "accepts tmux #{version} without a warning" do
        fake_tmux("other", "tmux #{version}")

        stdout, _stderr, status = tmuxinator("stop", "sample")

        expect(stdout).not_to include("WARNING")
        expect(status).to be_success
      end
    end

    [["start", "sample"], ["stop", "sample"], ["local"]].each do |args|
      context "of `#{args.first}`" do
        it "is not shown for a supported tmux_command" do
          fake_tmux("tmux", "tmux 1.0")
          fake_tmux("other", "tmux 3.8")

          stdout, _stderr, status = tmuxinator(*args)

          expect(stdout).not_to include("WARNING")
          expect(status).to be_success
          expect(times_asked).to eq("other" => 1)
        end

        it "is shown for an unsupported tmux_command" do
          fake_tmux("tmux", "tmux 3.8")
          fake_tmux("other", "tmux 1.0")

          stdout, = tmuxinator(*args)

          expect(stdout).to include("WARNING")
        end
      end
    end

    it "is shown for tmux when the project fails" do
      fake_tmux("tmux", "tmux 1.0")

      stdout, stderr, status = tmuxinator("start", "missing")

      expect(stdout).to include("WARNING")
      expect(stderr).to eq "Project missing doesn't exist.\n"
      expect(status.exitstatus).to eq 1
    end

    it "is shown ahead of the error when the streams are merged" do
      fake_tmux("tmux", "tmux 1.0")
      env = { "PATH" => "#{dir}:#{@path}", "TMUX" => nil }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)

      output, = Open3.capture2e(
        env, RbConfig.ruby, bin, "start", "missing", chdir: dir, stdin_data: ""
      )

      expect(output).to match(/WARNING.*Project missing doesn't exist/m)
    end
  end
end
