# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

describe "a new-session that loses its server" do
  let(:dir) { Dir.mktmpdir }
  let(:log) { File.join(dir, "log") }
  let(:lost) { "server exited unexpectedly" }
  # A tmux that logs what it is asked. Its first new-session fails as it does
  # when it connects to a server that is about to exit.
  let(:tmux) do
    File.join(dir, "tmux").tap do |path|
      File.write(path, <<~SH)
        #!/bin/sh
        echo "$*" >> '#{log}'
        if [ "$1" = new-session ] && [ ! -e '#{dir}/tried' ]; then
          : > '#{dir}/tried'
          echo '#{lost}' >&2
          exit 1
        fi
      SH
      File.chmod(0o755, path)
    end
  end
  let(:tmux_command) { tmux.shellescape }
  let(:winsize) { nil }
  let(:options) { {} }
  let(:project) do
    Tmuxinator::Project.new(
      {
        "name" => "first",
        "tmux_command" => tmux_command,
        "attach" => false,
        "on_project_exit" => "echo exit hook",
        "windows" => [{ "editor" => "vim" }, { "server" => "rails s" }]
      },
      **options
    )
  end

  before do
    allow(Tmuxinator::Config).to receive(:version).and_return(3.5)
    allow_any_instance_of(Tmuxinator::Project).
      to receive(:tmux_has_session?).and_return(!!options[:append])
    allow(IO).to receive(:console).
      and_return(winsize && instance_double(IO, winsize: winsize))
  end

  after { FileUtils.remove_entry(dir) }

  def run_script
    script = project.render
    File.write(log, "")
    Open3.capture3("/bin/sh", "-c", script)
  end

  def logged
    File.readlines(log, chomp: true)
  end

  it "creates the session on the second try and goes on" do
    stdout, stderr, status = run_script

    expect(status.exitstatus).to eq 0
    expect(stderr).to eq "#{lost}\n"
    expect(stdout).to include "exit hook"
    expect(logged.map { |line| line.split.first }.first(3)).
      to eq %w[new-session new-session new-window]
  end

  it "asks the same of tmux both times" do
    run_script

    expect(logged[1]).to eq logged[0]
    expect(logged[0]).to eq "new-session -d -s first -n editor"
  end

  it "does not start a server before new-session" do
    run_script

    expect(logged.join("\n")).not_to include "start-server"
  end

  context "in a large terminal" do
    let(:winsize) { [50, 200] }

    before do
      allow(project).to receive(:tmux_config).and_return(
        "base-index" => "0", "pane-base-index" => "0", "status" => "on"
      )
    end

    it "gives both tries the size" do
      run_script

      expect(logged.first(2)).
        to eq ["new-session -d -s first -n editor -x 200 -y 49"] * 2
    end
  end

  ["true && ", "umask 077; "].each do |prefix|
    context "with a tmux_command that starts with #{prefix.inspect}" do
      let(:tmux_command) { "#{prefix}#{tmux.shellescape}" }

      it "tries again after a failure" do
        _, _, status = run_script

        expect(status.exitstatus).to eq 0
        expect(logged.map { |line| line.split.first }.first(3)).
          to eq %w[new-session new-session new-window]
      end

      it "creates the session once when the first try works" do
        FileUtils.touch(File.join(dir, "tried"))
        _, stderr, status = run_script

        expect(status.exitstatus).to eq 0
        expect(stderr).to be_empty
        expect(logged.map { |line| line.split.first }.first(2)).
          to eq %w[new-session new-window]
      end
    end
  end

  context "when appending" do
    let(:options) { { append: true } }

    it "has nothing to try again" do
      expect(project.tmux_new_session_retry).to be_nil
    end
  end
end
