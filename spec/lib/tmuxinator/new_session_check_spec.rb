# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

describe "a failing new-session" do
  let(:dir) { Dir.mktmpdir }
  let(:log) { File.join(dir, "log") }
  # A tmux that logs what it is asked and, as when the session appeared while
  # the hooks ran, fails to create the session
  let(:tmux) do
    File.join(dir, "tmux").tap do |path|
      File.write(path, <<~SH)
        #!/bin/sh
        echo "$*" >> '#{log}'
        case "$1" in new-session) exit 1 ;; esac
      SH
      File.chmod(0o755, path)
    end
  end
  let(:project) do
    Tmuxinator::Project.new(
      "name" => "twice",
      "tmux_command" => tmux.shellescape,
      "on_project_exit" => "echo exit hook",
      "windows" => [{ "editor" => "vim" }, { "server" => "rails s" }]
    )
  end

  before do
    allow(Tmuxinator::Config).to receive(:version).and_return(3.5)
    allow(project).to receive(:tmux_has_session?).and_return(false)
  end

  after { FileUtils.remove_entry(dir) }

  it "stops the script before it touches a window" do
    script = project.render
    File.write(log, "")

    stdout, stderr, status = Open3.capture3("/bin/sh", "-c", script)

    expect(status.exitstatus).to eq 1
    expect(stderr).to include Tmuxinator::Project::NEW_SESSION_FAILED
    expect(stdout).not_to include "exit hook"
    expect(File.readlines(log).map { |line| line.split.first }).
      to eq ["start-server", "new-session"]
  end
end
