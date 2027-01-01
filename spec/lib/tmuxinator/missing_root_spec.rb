# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

describe "a project root that does not exist" do
  let(:dir) { Dir.mktmpdir }
  let(:root) { File.join(dir, "no such") }
  let(:log) { File.join(dir, "log") }
  let(:tmux) do
    File.join(dir, "tmux").tap do |path|
      File.write(path, "#!/bin/sh\necho \"$1\" >> '#{log}'\n")
      File.chmod(0o755, path)
    end
  end
  let(:hooks) { {} }
  let(:options) { {} }
  let(:project) do
    Tmuxinator::Project.new(
      {
        "name" => "rootless",
        "root" => root,
        "tmux_command" => tmux.shellescape,
        "windows" => [{ "editor" => "vim" }]
      }.merge(hooks),
      options
    )
  end

  before do
    allow(Tmuxinator::Config).to receive(:version).and_return(3.5)
    File.write(log, "")
  end

  after { FileUtils.remove_entry(dir) }

  def run(script)
    Open3.capture3("/bin/sh", "-c", script, chdir: dir)
  end

  def tmux_calls
    File.readlines(log, chomp: true)
  end

  describe "on start" do
    before { allow(project).to receive(:tmux_has_session?).and_return(false) }

    context "and nothing creates it" do
      let(:hooks) do
        { "pre" => "touch ran", "on_project_first_start" => "touch ran" }
      end

      it "stops before the other hooks and the new session" do
        _, stderr, status = run(project.render)

        expect(status.exitstatus).to eq 1
        expect(stderr).to include "Project rootless: cannot enter root #{root}"
        expect(File).not_to exist(File.join(dir, "ran"))
        expect(tmux_calls).not_to include "new-session"
      end
    end

    context "and on_project_start creates it" do
      let(:hooks) do
        {
          "on_project_start" => "mkdir #{root.shellescape}",
          "pre" => "touch ran"
        }
      end

      it "runs the rest inside it" do
        status = run(project.render).last

        expect(status.exitstatus).to eq 0
        expect(File).to exist(File.join(root, "ran"))
        expect(tmux_calls).to include "new-session"
      end
    end
  end

  describe "on start when appending to another session" do
    let(:options) { { append: true } }
    let(:hooks) { { "name" => "my project" } }

    before do
      allow_any_instance_of(Tmuxinator::Project).to receive_messages(
        current_session_name: "other", tmux_has_session?: true
      )
    end

    it "names the project whose root is missing" do
      _, stderr, status = run(project.render)

      expect(status.exitstatus).to eq 1
      expect(stderr).to include "Project my project: cannot enter root #{root}"
      expect(tmux_calls).not_to include "new-window"
    end

    context "without a configured name" do
      let(:hooks) { { "name" => nil } }

      it "falls back to the session name" do
        _, stderr, status = run(project.render)

        expect(status.exitstatus).to eq 1
        expect(stderr).to include "Project other: cannot enter root #{root}"
      end
    end
  end

  describe "on start when the windows set their own root" do
    before { allow(project).to receive(:tmux_has_session?).and_return(false) }

    context "and each one is absolute" do
      let(:hooks) { { "windows" => [{ "a" => { "root" => dir } }] } }

      it "starts the session" do
        status = run(project.render).last

        expect(status.exitstatus).to eq 0
        expect(tmux_calls).to include "new-session"
      end
    end

    context "and one is inside the project root" do
      let(:hooks) { { "windows" => [{ "a" => { "root" => "sub" } }] } }

      it "stops" do
        expect(run(project.render).last.exitstatus).to eq 1
      end
    end
  end

  describe "on start when a window root is not a string" do
    let(:hooks) { { "windows" => [{ "a" => { "root" => false } }] } }

    before { Dir.mkdir(root) }

    it "starts the session" do
      allow(project).to receive(:tmux_has_session?).and_return(false)

      expect(run(project.render).last.exitstatus).to eq 0
      expect(tmux_calls).to include "new-session"
    end
  end

  describe "on start when the hook reads the status of cd" do
    let(:hooks) do
      { "on_project_start" => "[ $? = 0 ] || mkdir #{root.shellescape}" }
    end

    it "lets the hook create the root" do
      allow(project).to receive(:tmux_has_session?).and_return(false)

      expect(run(project.render).last.exitstatus).to eq 0
      expect(File).to exist(root)
    end
  end

  describe "on start when the root's parent exists" do
    let(:root) { File.join(dir, "a", "b") }

    before do
      Dir.mkdir(File.join(dir, "a"))
      allow(project).to receive(:tmux_has_session?).and_return(false)
    end

    context "and on_project_start does not create it" do
      let(:hooks) do
        { "on_project_start" => "pwd > #{log.shellescape}.pwd" }
      end

      it "runs the hook in the nearest existing folder, not the caller's" do
        _, stderr, status = run(project.render)

        expect(status.exitstatus).to eq 1
        expect(stderr).to include "cannot enter root"
        expect(File.read("#{log}.pwd")).to eq "#{File.join(dir, 'a')}\n"
      end
    end

    context "and on_project_start creates it with a relative path" do
      let(:hooks) do
        { "on_project_start" => "mkdir b", "pre" => "touch ran" }
      end

      it "runs the rest inside it" do
        status = run(project.render).last

        expect(status.exitstatus).to eq 0
        expect(File).to exist(File.join(root, "ran"))
        expect(tmux_calls).to include "new-session"
      end
    end
  end

  describe "on start when the hook creates the root and moves" do
    let(:hooks) do
      {
        "on_project_start" => "mkdir #{root.shellescape} && cd /",
        "pre" => "pwd > #{log.shellescape}.pwd"
      }
    end

    it "leaves the rest where the hook ended" do
      allow(project).to receive(:tmux_has_session?).and_return(false)

      expect(run(project.render).last.exitstatus).to eq 0
      expect(File.read("#{log}.pwd")).to eq "/\n"
    end
  end

  describe "on start of a running session" do
    before { allow(project).to receive(:tmux_has_session?).and_return(true) }

    context "with an on_project_restart hook" do
      let(:hooks) { { "on_project_restart" => "touch restarted" } }

      it "skips the hook without losing the existing session" do
        _, stderr, status = run(project.render)

        expect(status.exitstatus).to eq 0
        expect(stderr).to include "on_project_restart did not run"
        expect(File).not_to exist(File.join(dir, "restarted"))
        expect(tmux_calls).to include "-u"
      end

      context "when on_project_start creates the root" do
        let(:hooks) do
          super().merge("on_project_start" => "mkdir #{root.shellescape}")
        end

        it "retries the root before running on_project_restart" do
          _, stderr, status = run(project.render)

          expect(status.exitstatus).to eq 0
          expect(stderr).not_to include "on_project_restart did not run"
          expect(File).to exist(File.join(root, "restarted"))
          expect(File).not_to exist(File.join(dir, "restarted"))
        end
      end
    end

    context "when the root exists and the start hook sets errexit" do
      before { Dir.mkdir(root) }

      let(:hooks) do
        {
          "on_project_start" => "set -e",
          "on_project_restart" => "echo restart",
          "on_project_exit" => "echo exit"
        }
      end

      context "when the start hook ends in a short-circuited AND list" do
        let(:hooks) do
          super().merge("on_project_start" => "set -e\nfalse && echo loaded")
        end

        it "still runs the restart hook, attaches and runs the exit hook" do
          stdout, _, status = run(project.render)

          expect(status.exitstatus).to eq 0
          expect(stdout).to eq "restart\nexit\n"
          expect(tmux_calls).to include "-u"
        end
      end

      context "when the restart hook ends in a short-circuited AND list" do
        let(:hooks) do
          super().merge("on_project_restart" => "false && echo loaded")
        end

        it "still attaches and runs the exit hook" do
          stdout, _, status = run(project.render)

          expect(status.exitstatus).to eq 0
          expect(stdout).to eq "exit\n"
          expect(tmux_calls).to include "-u"
        end
      end
    end

    context "when the root exists and attach is disabled" do
      before { Dir.mkdir(root) }

      let(:hooks) { { "attach" => false, "on_project_restart" => "false" } }

      it "returns the failing restart hook's status" do
        expect(run(project.render).last.exitstatus).to eq 1
      end

      context "with an exit hook" do
        let(:hooks) { super().merge("on_project_exit" => "echo $?") }

        it "passes the restart hook's status to on_project_exit" do
          expect(run(project.render).first).to eq "1\n"
        end
      end

      context "when the start hook fails" do
        let(:hooks) do
          super().merge(
            "on_project_start" => "false", "on_project_restart" => "echo $?"
          )
        end

        it "preserves the status seen by on_project_restart" do
          expect(run(project.render).first).to eq "1\n"
        end
      end
    end

    context "when the start hook creates the root and changes directory" do
      let(:hooks) do
        {
          "on_project_start" => "mkdir #{root.shellescape} && cd /",
          "on_project_restart" => "pwd"
        }
      end

      it "keeps the start hook's working directory" do
        expect(run(project.render).first).to eq "/\n"
      end
    end

    it "still attaches" do
      status = run(project.render).last

      expect(status.exitstatus).to eq 0
      expect(tmux_calls).to include "-u"
    end
  end

  describe "on stop" do
    let(:hooks) { { "on_project_stop" => "touch ran" } }

    before { allow(project).to receive(:tmux_has_session?).and_return(true) }

    it "skips on_project_stop and still kills the session" do
      _, stderr, status = run(project.kill)

      expect(status.exitstatus).to eq 0
      expect(stderr).to include "on_project_stop did not run"
      expect(File).not_to exist(File.join(dir, "ran"))
      expect(tmux_calls).to include "kill-session"
    end

    context "when the root exists" do
      before { Dir.mkdir(root) }

      ["# only a comment", "true &&", "echo |"].each do |hook|
        context "and the hook is #{hook.inspect}" do
          let(:hooks) { { "on_project_stop" => hook } }

          it "still kills the session" do
            status = run(project.kill).last

            expect(status.exitstatus).to eq 0
            expect(tmux_calls).to include "kill-session"
          end
        end
      end

      context "and the hook ends in &&" do
        let(:hooks) { { "on_project_stop" => "false &&" } }

        it "leaves the session, as before" do
          run(project.kill)

          expect(tmux_calls).not_to include "kill-session"
        end
      end

      it "runs on_project_stop inside it" do
        run(project.kill)

        expect(File).to exist(File.join(root, "ran"))
      end
    end
  end
end
