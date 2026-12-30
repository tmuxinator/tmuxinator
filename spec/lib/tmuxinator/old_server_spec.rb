# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"

describe "a tmux server older than the client" do
  let(:dir) { Dir.mktmpdir }
  let(:pids) { File.join(dir, "pids") }

  # A tmux of +version+ that answers as +script+ says to everything but "-V"
  def fake_tmux(script, version: "3.4", name: "tmux")
    File.join(dir, name).tap do |path|
      File.write(path, <<~SH)
        #!/bin/sh
        case " $* " in *" -V "*) echo "tmux #{version}"; exit ;; esac
        #{script}
      SH
      File.chmod(0o755, path)
    end.shellescape
  end

  after do
    if File.exist?(pids)
      File.readlines(pids).each { |pid| Process.kill(:TERM, pid.to_i) }
    end
    FileUtils.remove_entry(dir)
  end

  context "when the client cannot read from it" do
    let(:error) { "server version is too old for client" }
    let(:failure) { "echo '#{error}' >&2; exit 1" }
    let(:version) { "3.4" }

    before { fake_tmux(failure, version: version) }

    def project_file(settings = {})
      yaml = { "name" => "old", "windows" => [{ "editor" => "vim" }] }
      File.write(File.join(dir, "old.yml"), YAML.dump(yaml.merge(settings)))
    end

    def tmuxinator_command(*args)
      env = {
        "PATH" => "#{dir}:#{ENV['PATH']}",
        "HOME" => dir,
        "TMUXINATOR_CONFIG" => dir,
        "TMUX" => nil,
        "EDITOR" => "true",
      }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)
      [env, RbConfig.ruby, bin, *args]
    end

    def tmuxinator(*args)
      Open3.capture3(*tmuxinator_command(*args), chdir: dir)
    end

    def message(command)
      "#{format(Tmuxinator::Util::OLD_SERVER_MSG, command)}\n"
    end

    commands = [
      ["start", "old"],
      ["debug", "old"],
      ["stop", "old"],
      ["stop-all"],
      ["list", "--active"],
      ["new", "copied", "session"],
    ]

    commands.each do |args|
      it "stops `#{args.join(' ')}` with one line" do
        project_file

        _stdout, stderr, status = tmuxinator(*args)

        expect(stderr).to eq(message("tmux"))
        expect(status.exitstatus).to eq(1)
      end
    end

    it "names the project's server in the command that restarts it" do
      project_file("socket_name" => "my sock")

      _stdout, stderr, = tmuxinator("stop", "old")

      expect(stderr).to eq(message("tmux -L my\\ sock"))
    end

    it "names a tmux command that needs a shell" do
      fake_tmux("exit 1")
      other = fake_tmux(failure, name: "other")
      project_file("tmux_command" => "command #{other}")

      _stdout, stderr, status = tmuxinator("stop", "old")

      expect(stderr).to eq(message("command #{other}"))
      expect(status.exitstatus).to eq(1)
    end

    # 3.1c and earlier, and 3.6 and later, can exit with 0 and print nothing,
    # just like a server without the session
    context "with a client that does not hang and exits with 0" do
      let(:failure) { "echo '#{error}' >&2; exit 0" }
      let(:version) { "3.8a" }
      let(:hook_runs) { File.join(dir, "hook-runs") }
      let(:hook) { "echo ran >> #{hook_runs.shellescape}" }

      commands.each do |args|
        it "stops `#{args.join(' ')}` with one line" do
          project_file

          _stdout, stderr, status = tmuxinator(*args)

          expect(stderr).to eq(message("tmux"))
          expect(status.exitstatus).to eq(1)
        end
      end

      [["list", "--active"], ["stop-all", "-y"]].each do |args|
        it "exits with 1 for `#{args.join(' ')}` when stderr is closed" do
          project_file

          _, status = Open3.capture2(
            *tmuxinator_command(*args), chdir: dir, err: :close
          )

          expect(status.exitstatus).to eq(1)
        end
      end

      it "leaves a project file alone with `new --force`" do
        project_file
        path = File.join(dir, "old.yml")

        expect { tmuxinator("new", "old", "session", "--force") }.
          not_to(change { File.binread(path) })
      end

      it "writes no new project file" do
        tmuxinator("new", "copied", "session")

        expect(Dir.children(dir)).not_to include("copied.yml")
      end

      it "does not run the first start hook" do
        project_file("on_project_first_start" => hook)

        tmuxinator("start", "old", "--no-attach")

        expect(File.exist?(hook_runs)).to be false
      end

      it "runs the hook when tmux says nothing, as there is no session" do
        fake_tmux("exit 0", version: version)
        project_file("on_project_first_start" => hook)

        tmuxinator("start", "old", "--no-attach")

        expect(File.read(hook_runs)).to eq("ran\n")
      end
    end
  end

  it "finds a session with a tmux command that only a shell can run" do
    tmux = fake_tmux("echo 'old: 1 windows'")
    project = Tmuxinator::Project.new(
      "name" => "old",
      "tmux_command" => "command #{tmux}",
      "windows" => [{ "editor" => "vim" }]
    )

    expect(project.tmux_has_session?("old")).to be true
  end

  # A 3.2 to 3.5a client leaves a 3.1c or older server holding its stdout
  context "when it keeps the pipe from the client open" do
    let(:identity) { "$1 2 3 4" }
    let(:panes) { [identity, "$1 2 3 5", "$1 2 3 6"] }
    let(:query_status) { 0 }
    let(:tmux) do
      fake_tmux(<<~SH)
        case "$*" in
          *display-message*) echo /other/socket ;;
          *list-panes*) printf '%s\\n' #{panes.map(&:shellescape).join(' ')} ;;
          *) exit ;;
        esac
        sleep 30 &
        echo $! >> '#{pids}'
        exit #{query_status}
      SH
    end
    let(:project) do
      Tmuxinator::Project.new(
        "name" => "old",
        "tmux_command" => tmux,
        "windows" => [{ "editor" => "vim" }]
      )
    end
    let(:attach) { project.tmux_attach_inside_command }
    let(:check) { project.send(:tmux_append_check) }

    before do
      allow(Tmuxinator::Config).to receive(:version).and_return(3.4)
      allow(project).to receive_messages(
        current_pane: identity,
        current_session_id: "$1"
      )
      # BusyBox's sed reads ahead of the line it works on. This one reads to
      # the end, which never comes, so no script line may depend on it
      File.write(File.join(dir, "sed"), "#!/bin/sh\nexec cat\n")
      File.chmod(0o755, File.join(dir, "sed"))
    end

    def run(script, shell: "/bin/sh")
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      env = { "TMUX" => "/tmp/socket,1,0", "PATH" => "#{dir}:#{ENV['PATH']}" }
      result = Open3.capture3(env, shell, "-c", script)
      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).
        to be < 10
      result
    end

    it "finishes the script line that attaches from inside tmux" do
      _stdout, stderr, status = run("set -e\n#{attach}")

      expect(stderr).to include("started on another tmux server")
      expect(status.exitstatus).to eq(0)
    end

    it "lets the script line that checks --append pass" do
      stdout, stderr, = run("set -e\n#{check}\necho reached")

      expect(stdout).to eq("reached\n")
      expect(stderr).to be_empty
    end

    # A check that stopped at the match would break the pipe under pipefail
    it "passes the check under pipefail with panes after the match" do
      panes.concat(Array.new(2000) { |i| "$1 2 3 #{i + 7}" })

      stdout, stderr, = run(
        "set -e -o pipefail\n#{check}\necho reached", shell: "bash"
      )

      expect(stdout).to eq("reached\n")
      expect(stderr).to be_empty
    end

    context "and the current pane is not there" do
      let(:panes) { ["another pane"] }

      it "refuses to append" do
        stdout, stderr, status = run("#{check}\necho reached")

        expect(stdout).to be_empty
        expect(stderr).to include(Tmuxinator::Project::APPEND_REFUSED)
        expect(status.exitstatus).to eq(1)
      end
    end

    context "and tmux fails" do
      let(:query_status) { 3 }
      let(:panes) { ["another pane"] }

      it "refuses to append under set -e" do
        _stdout, stderr, status = run("set -e\n#{check}")

        expect(stderr).to include(Tmuxinator::Project::APPEND_REFUSED)
        expect(status.exitstatus).to eq(1)
      end

      # As with the status of a command substitution of tmux itself
      it "ends a set -e script at the attach line with that status" do
        stdout, _stderr, status = run("set -e\n#{attach}\necho reached")

        expect(stdout).to be_empty
        expect(status.exitstatus).to eq(3)
      end

      it "goes on to attach without set -e" do
        stdout, _stderr, status = run("#{attach}\necho reached")

        expect(stdout).to eq("reached\n")
        expect(status.exitstatus).to eq(0)
      end
    end
  end
end
