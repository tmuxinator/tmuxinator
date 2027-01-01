# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::Cli do
  shared_context :local_project_setup do
    let(:content_fixture) { "../../fixtures/sample.yml" }
    let(:content_relpath) { File.join(File.dirname(__FILE__), content_fixture) }
    let(:content_path) { File.expand_path(content_relpath) }
    let(:content) { File.read(content_path) }
    let(:local_project_path) { File.join(Dir.tmpdir, ".tmuxinator.yml") }

    before do
      File.new(local_project_path, "w").tap do |f|
        f.write content
      end.close
      expect(File.exist?(local_project_path)).to be_truthy
      expect(File.read(local_project_path)).to eq content
    end

    after do
      File.delete(local_project_path)
    end
  end

  subject(:cli) { described_class }

  let(:fixtures_dir) { File.expand_path("../../fixtures", __dir__) }
  let(:project) { FactoryBot.build(:project) }
  let(:project_config) do
    File.join(fixtures_dir, "sample_with_project_config.yml")
  end

  around do |example|
    editor = ENV["EDITOR"]
    ENV["EDITOR"] = "vim"
    example.run
  ensure
    ENV["EDITOR"] = editor
  end

  before do
    ARGV.clear
    allow(Kernel).to receive(:system)
    allow(Tmuxinator::Doctor).to receive(:installed?).and_return(true)
    allow(FileUtils).to receive(:copy_file)
    allow(FileUtils).to receive(:rm)
    allow(FileUtils).to receive(:remove_dir)
  end

  def exit_message(args = ARGV)
    capture_io do
      expect { cli.start(args) }.to raise_error(SystemExit) do |error|
        expect(error.status).to eq(1)
      end
    end.join
  end

  context "no arguments" do
    it "runs without error" do
      _, err = capture_io { cli.start }
      expect(err).to be_empty
    end
  end

  context "base thor functionality" do
    shared_examples_for :base_thor_functionality do
      ["-v", "--version"].each do |option|
        it "supports #{option}" do
          out, err = capture_io do
            expect { cli.bootstrap([option]) }.not_to raise_error
          end
          expect(err).to eq ""
          expect(out).to eq "tmuxinator #{Tmuxinator::VERSION}\n"
        end
      end

      it "supports help" do
        out, err = capture_io { cli.bootstrap(["help"]) }
        expect(err).to eq ""
        expect(out).to include("tmuxinator commands:")
      end
    end

    it_should_behave_like :base_thor_functionality

    context "with a local project config", :in_tmpdir do
      include_context :local_project_setup

      it "keeps local and global projects in the specs' temporary directory" do
        expect(File.identical?(".", Dir.tmpdir)).to be true
        expect(Tmuxinator::Config.directory(create: false)).
          to eq File.join(Dir.tmpdir, ".config", "tmuxinator")
      end

      it_should_behave_like :base_thor_functionality
    end
  end

  describe "::bootstrap", :in_tmpdir do
    subject { cli.bootstrap(args) }
    let(:args) { [] }

    shared_examples_for :bootstrap_with_arguments do
      let(:args) { [arg1] }

      context "and the first arg is a tmuxinator command" do
        let(:arg1) { "list" }

        it "should call ::start" do
          expect(cli).to receive(:start).with(args)
          subject
        end
      end

      context "and the first arg is" do
        let(:arg1) { "sample" }

        context "a tmuxinator project name" do
          before do
            expect(Tmuxinator::Config).to \
              receive(:exist?).with(name: arg1) { true }
          end

          it "should call #start" do
            expect(cli).to receive(:start).with([:start, *args])
            subject
          end

          context "and the append option is passed" do
            let(:args) { ["sample", "--append"] }

            it "should call #start" do
              expect(cli).to receive(:start).with([:start, *args])
              subject
            end
          end
        end

        context "a thor command" do
          context "(-v)" do
            let(:arg1) { "-v" }

            it "should call ::start" do
              expect(cli).to receive(:start).with(args)
              subject
            end
          end

          context "(help)" do
            let(:arg1) { "help" }

            it "should call ::start" do
              expect(cli).to receive(:start).with(args)
              subject
            end
          end
        end

        context "something else" do
          before do
            expect(Tmuxinator::Config).to \
              receive(:exist?).with(name: arg1) { false }
          end

          it "should call ::start, adding :start with a local project" do
            expected = local ? [:start, *args] : args
            expect(cli).to receive(:start).with(expected)
            subject
          end
        end
      end
    end

    context "and there is a local project config" do
      include_context :local_project_setup

      context "when no args are supplied" do
        it "should call #local" do
          instance = instance_double(cli)
          expect(cli).to receive(:new).and_return(instance)
          expect(instance).to receive(:local)
          subject
        end
      end

      context "when one or more args are supplied" do
        let(:local) { true }

        it_should_behave_like :bootstrap_with_arguments
      end
    end

    context "and there is no local project config" do
      context "when no args are supplied" do
        it "should call ::start" do
          expect(cli).to receive(:start).with([])
          subject
        end
      end

      context "when one or more args are supplied" do
        let(:local) { false }

        it_should_behave_like :bootstrap_with_arguments
      end
    end
  end

  describe "arguments in a directory with a local project file" do
    let(:tmpdir) { Dir.mktmpdir }
    let(:configs) { File.join(tmpdir, "configs") }
    let(:local_file) { File.join(tmpdir, ".tmuxinator.yml") }
    let(:scripts) { [] }

    around do |example|
      Dir.chdir(tmpdir) { example.run }
    ensure
      FileUtils.remove_entry(tmpdir)
    end

    before do
      FileUtils.mkdir_p("#{tmpdir}/configs")
      File.write(local_file, <<~YAML)
        name: localp<%= @settings["env"] %>
        windows:
          - one:
      YAML
      File.write("#{tmpdir}/configs/other.yml", <<~YAML)
        name: otherp
        windows:
          - one:
      YAML

      allow(Tmuxinator::Config).to receive_messages(environment: configs,
                                                    xdg: "#{tmpdir}/xdg",
                                                    home: "#{tmpdir}/home",
                                                    version: 3.5)
      allow(Tmuxinator::TmuxVersion).to receive_messages(supported?: true)
      allow(Kernel).to receive(:exec) { |script| scripts << script }
      session_running(false)
    end

    # Keeps the scripts from depending on the sessions of a real tmux server
    def session_running(running)
      allow_any_instance_of(Tmuxinator::Project).
        to receive_messages(tmux_has_session?: running)
    end

    def run(*argv)
      output = nil
      # Left alone, an exit would end rspec early and report no failure
      expect { output = capture_io { cli.bootstrap(argv) } }.not_to raise_error
      output
    end

    # The error that the command exits with, having run nothing
    def error(*argv)
      expect(Kernel).not_to receive(:exec)
      out, err = capture_io do
        expect { cli.bootstrap(argv) }.
          to raise_error(SystemExit) { |e| expect(e.status).to eq 1 }
      end
      expect(out).to be_empty
      err
    end

    # The session that the generated script creates or kills
    def session(script, action)
      pattern = {
        start: /new-session -d -s (\S+)/,
        stop: /kill-session -t (\S+)/,
      }.fetch(action)
      script[pattern, 1]
    end

    def acted_on(action, *argv)
      session_running(action == :stop)
      out, = run(*argv)
      session(argv.first.start_with?("deb") ? out : scripts.fetch(0), action)
    end

    {
      "start" => :start,
      "s" => :start,
      "star" => :start,
      "debug" => :start,
      "debu" => :start,
      "stop" => :stop,
      "st" => :stop,
    }.each do |command, action|
      describe "'#{command}'" do
        it "acts on the named project" do
          expect(acted_on(action, command, "other")).to eq "otherp"
        end

        it "acts on the local project without a name" do
          expect(acted_on(action, command)).to eq "localp"
        end

        it "does nothing for a project that does not exist" do
          expect(error(command, "nosuch")).
            to eq "Project nosuch doesn't exist.\n"
        end
      end
    end

    [[], ["local"], ["."], ["-n", "custom"]].each do |argv|
      it "starts the local project for #{argv}" do
        run(*argv)
        expect(session(scripts.fetch(0), :start)).
          to eq(argv.include?("-n") ? "custom" : "localp")
      end
    end

    it "starts a project named without a command" do
      expect(acted_on(:start, "other")).to eq "otherp"
    end

    it "does not start anything for an unknown name without a command" do
      expect(error("nosuch")).to eq "Project nosuch doesn't exist.\n"
    end

    [["--nosuch"], ["start", "--nosuch"], ["stop", "--nosuch"]].each do |argv|
      it "does not read the local file for #{argv}" do
        File.write(local_file, "<% File.write('erb-ran', '') %>name: localp\n")
        expect(error(*argv)).to eq "Project --nosuch doesn't exist.\n"
        expect(File).not_to exist("erb-ran")
      end
    end

    it "starts the project config file given with -p" do
      File.write("file.yml", File.read("#{configs}/other.yml"))
      run("-p", "file.yml")
      expect(session(scripts.fetch(0), :start)).to eq "otherp"
    end

    [["env=1"], ["start", "env=1"], ["s", "env=1"]].each do |argv|
      it "passes a setting to the local project for #{argv}" do
        run(*argv)
        expect(session(scripts.fetch(0), :start)).to eq "localp1"
      end
    end

    it "passes a setting to the local project for 'debug'" do
      expect(acted_on(:start, "debug", "env=1")).to eq "localp1"
    end

    let(:stop_project) do
      <<~YAML
        name: s<%= @settings["env"] %>
        on_project_stop: echo <%= @settings["env"] %> [<%= @args.join(" ") %>]
        windows:
          - one:
      YAML
    end

    ["stop", "st"].each do |command|
      it "passes arguments and settings for '#{command} s'" do
        File.write("#{configs}/s.yml", stop_project)
        expect(acted_on(:stop, command, "s", "first", "env=dev", "second")).
          to eq "sdev"
        expect(scripts.fetch(0)).to include "echo dev [first second]"
      end

      it "stops the local project for '#{command} env=1'" do
        expect(acted_on(:stop, command, "env=1")).to eq "localp1"
      end
    end

    it "prefers a project named env=1 over a local setting" do
      File.write("#{configs}/env=1.yml", stop_project)
      expect(acted_on(:stop, "stop", "env=1")).to eq "s"
    end

    it "treats env=1 as a project name without a local file" do
      File.delete(local_file)
      expect(error("stop", "env=1")).to eq "Project env=1 doesn't exist.\n"
    end

    [["-n", "OTHER"], ["--name", "OTHER"], ["--name=OTHER"]].each do |argv|
      it "stops the custom session for #{argv}" do
        expect(acted_on(:stop, "stop", *argv)).to eq "OTHER"
      end
    end

    it "overrides the session name while passing settings to ERB" do
      File.write("#{configs}/s.yml", stop_project)
      expect(acted_on(:stop, "stop", "s", "env=dev", "-n", "OTHER")).
        to eq "OTHER"
      expect(scripts.fetch(0)).to include "echo dev []"
    end

    it "passes the first argument and settings to the config given with -p" do
      File.write("file.yml", stop_project)
      expect(acted_on(:stop, "stop", "-p", "file.yml", "first", "env=dev")).
        to eq "sdev"
      expect(scripts.fetch(0)).to include "echo dev [first]"
    end

    it "stops a project with an invalid pane command" do
      File.write(local_file, <<~YAML)
        name: localp
        windows:
          - w:
              panes:
                - run:
                    - echo a: b
      YAML

      expect(acted_on(:stop, "stop", ".")).to eq "localp"
    end

    [["."], [".", "env=1"], [".", "foo"], ["start", "."], ["s", "."]].
      each do |argv|
        it "starts the local project for #{argv}" do
          run(*argv)
          expect(session(scripts.fetch(0), :start)).
            to eq(argv.include?("env=1") ? "localp1" : "localp")
        end
      end

    it "passes an argument after '.' to the local project" do
      File.write(local_file, "name: <%= @args.first %>\nwindows:\n  - one:\n")
      run(".", "foo")
      expect(session(scripts.fetch(0), :start)).to eq "foo"
    end

    it "shows start help for '.' through bootstrap" do
      expect(Tmuxinator::Config).not_to receive(:validate)
      out, err = run(".", "--help")
      expect(out).to include("start [PROJECT] [ARGS]")
      expect(err).to eq ""
    end

    it "stops and debugs the local project for '.'" do
      expect(acted_on(:stop, "stop", ".")).to eq "localp"
      expect(acted_on(:start, "debug", ".")).to eq "localp"
    end

    describe "the name that the local file gives itself" do
      {
        "'name'" => "name: localp",
        "'project_name'" => "project_name: localp",
        "an ERB 'name'" => "name: <%= 'local' + 'p' %>",
      }.each do |description, line|
        it "is read from #{description}" do
          File.write(local_file, "#{line}\nwindows:\n  - one:\n")
          expect(acted_on(:stop, "stop", "localp")).to eq "localp"
        end
      end

      it "may be a number" do
        File.write(local_file, "name: 222\nwindows:\n  - one:\n")
        expect(acted_on(:start, "start", "222")).to eq "222"
      end

      [["localp"], ["start", "localp"], ["s", "localp"]].each do |argv|
        it "starts the local project for #{argv}" do
          run(*argv)
          expect(session(scripts.fetch(0), :start)).to eq "localp"
        end
      end

      it "means the local project for 'debug'" do
        expect(acted_on(:start, "debug", "localp")).to eq "localp"
      end

      it "comes after a project of that name" do
        File.write(local_file, "name: other\nwindows:\n  - one:\n")
        expect(acted_on(:stop, "stop", "other")).to eq "otherp"
      end

      it "is read by evaluating the file once" do
        File.write(local_file, "<% File.write('seen', 'x', mode: 'a') %>\n" \
                               "name: localp\nwindows:\n  - one:\n")
        run("start", "localp")
        expect(File.read("seen")).to eq "x"
      end

      it "leaves the file unread for commands and other projects" do
        File.write(local_file, "<% raise 'read' %>")
        run("ls")
        run("start", "other")
        expect(session(scripts.fetch(0), :start)).to eq "otherp"
      end

      it "reports a file that cannot be read, and runs nothing" do
        File.write(local_file, "name: [")
        expect(error("stop", "localp")).to start_with "Failed to parse"
      end

      it "reports a file whose windows are not a list, and runs nothing" do
        File.write(local_file, "name: localp\nwindows: vim\n")
        expect(error("stop", "localp")).
          to eq "./.tmuxinator.yml: `windows` must be a list\n"
      end

      it "reports an unknown project when the local windows are not a list" do
        File.write(local_file, "name: localp\nwindows: vim\n")
        expect(error("stop", "nosuch")).
          to eq "Project nosuch doesn't exist.\n"
      end
    end

    it "leaves the destination alone when the project to copy is a directory" do
      FileUtils.rm_rf("#{tmpdir}/configs")
      FileUtils.mkdir_p("#{configs}/a.yml")
      contents = "name: b\nwindows:\n  - one:\n"
      File.write("#{configs}/b.yml", contents)
      allow(FileUtils).to receive(:copy_file).and_call_original
      allow($stdin).to receive_messages(gets: "y")

      expect(error("copy", "a", "b")).to eq "Project a doesn't exist!\n"
      expect(File.read("#{configs}/b.yml")).to eq contents
    end

    describe "without a directory for projects" do
      let(:configs) { "" }

      before { allow(FileUtils).to receive(:mkdir_p).and_raise(Errno::EACCES) }

      [["."], ["s"], ["env=1"], ["-n", "custom"]].each do |argv|
        it "creates none for #{argv}" do
          FileUtils.rm_rf("#{tmpdir}/configs")
          run(*argv)
          expect(scripts.size).to eq 1
        end
      end

      it "creates none when the project to copy does not exist" do
        FileUtils.rm_rf("#{tmpdir}/configs")
        expect(error("copy", "nosuch", "new")).
          to eq "Project nosuch doesn't exist!\n"
      end

      it "creates none for 'st'" do
        session_running(true)
        run("st")
        expect(scripts.size).to eq 1
      end
    end

    [["local"], ["."]].each do |command|
      describe "options of '#{command.first}'" do
        before do
          File.write(local_file, <<~YAML)
            name: localp<%= @settings["env"] %><%= @args.join %>
            pre_window: echo before
            windows:
              - one: vim
          YAML
        end

        def script(*argv)
          run(*argv)
          scripts.last
        end

        it "attaches unless told not to" do
          expect(script(*command)).to include("attach-session")
        end

        it "honors --no-attach" do
          expect(script(*command, "--no-attach")).
            not_to include("attach-session")
        end

        it "honors --name, with arguments and settings" do
          result = script(*command, "a", "--name", "custom", "env=1")
          expect(session(result, :start)).to eq "custom"
        end

        it "passes arguments and settings between options" do
          result = script(*command, "--no-attach", "a", "env=1", "-a")
          expect(session(result, :start)).to eq "localp1a"
        end

        it "honors --no-pre-window" do
          expect(script(*command)).to include("echo\\ before")
          expect(script(*command, "--no-pre-window")).
            not_to include("echo\\ before")
        end

        it "honors --append" do
          session_running(true)
          allow_any_instance_of(Tmuxinator::Project).
            to receive_messages(current_session_name: "current",
                                current_session_id: nil,
                                last_window_index: 0)
          result = script(*command, "--append")
          expect(result).to include("send-keys")
          expect(result).not_to include("new-session")
        end
      end
    end

    %w[start stop].each do |command|
      it "keeps the name after the warning option of '#{command}'" do
        session_running(command == "stop")
        run(command, "--suppress-tmux-version-warning", "other")
        expect(session(scripts.fetch(0), command.to_sym)).to eq "otherp"
      end
    end

    it "does not take an option that stop lacks for a setting" do
      expect(error("stop", "--append=otherp")).
        to eq "Project --append=otherp doesn't exist.\n"
    end

    it "does nothing for an ambiguous shortened command" do
      expect(Kernel).not_to receive(:exec)
      expect { capture_io { cli.bootstrap(["sto", "other"]) } }.
        to raise_error(SystemExit)
    end

    it "lists projects for 'ls'" do
      expect(Kernel).not_to receive(:exec)
      expect(run("ls").first).to include("other")
    end

    ["d", "rm", "delete"].each do |command|
      it "keeps the local file for '#{command} nosuch'" do
        expect(error(command, "nosuch")).to eq "nosuch does not exist!\n"
        expect(File).to exist(local_file)
      end
    end

    ["c", "cp", "copy"].each do |command|
      it "does not copy the local file for '#{command} nosuch new'" do
        expect(error(command, "nosuch", "new")).
          to eq "Project nosuch doesn't exist!\n"
        expect(File).not_to exist("#{configs}/new.yml")
      end
    end
  end

  describe "words of the \"tree\" command that thor 1.5 adds" do
    ["tree", "t", "tre", "-t", "--tree"].each do |word|
      it "gives #{word.inspect} to the local project" do
        allow(Tmuxinator::Config).to receive_messages(
          exist?: false,
          local_project: "./.tmuxinator.yml"
        )
        expect(subject).to receive(:start).with([:start, word])

        subject.bootstrap([word])
      end
    end
  end

  describe "#completions" do
    before do
      allow(Tmuxinator::Config).to receive_messages(configs: ["test.yml",
                                                              "foo.yml"])
    end

    %w(start debug s st e o c cp d rm).each do |command|
      it "gets completions for #{command}" do
        out, _err = capture_io { cli.start(["completions", command]) }
        expect(out).to eq("test.yml\nfoo.yml\n")
      end
    end

    %w(list ls new unknown).each do |command|
      it "prints nothing for #{command}" do
        out, _err = capture_io { cli.start(["completions", command]) }
        expect(out).to be_empty
      end
    end
  end

  describe "#commands" do
    before do
      ARGV.replace(["commands"])
    end

    it "lists the commands" do
      out, _err = capture_io { cli.start }
      expected = %w(
        commands
        completions
        copy
        debug
        delete
        doctor
        edit
        help
        implode
        local
        list
        new
        open
        start
        stop
        stop_all
        version
      )
      expect(out).to eq "#{expected.join("\n")}\n"
    end
  end

  shared_examples_for :unsupported_version_message do |*args|
    before do
      ARGV.replace([*args])
    end

    context "unsupported version" do
      before do
        allow($stdin).to receive_messages(getc: "y")
        allow(Tmuxinator::TmuxVersion).to receive(:supported?).and_return(false)
      end

      it "prints the warning without waiting for input" do
        expect($stdin).not_to receive(:getc)
        out, _err = capture_io { cli.start }
        expect(out).to include "WARNING"
      end

      context "with --suppress-tmux-version-warning flag" do
        before do
          ARGV.replace([*args, "--suppress-tmux-version-warning"])
        end

        it "does not print the warning" do
          out, _err = capture_io { cli.start }
          expect(out).not_to include "WARNING"
        end
      end
    end

    context "supported version" do
      before do
        allow($stdin).to receive_messages(getc: "y")
        allow(Tmuxinator::TmuxVersion).to receive(:supported?).and_return(true)
      end

      it "does not print the warning" do
        out, _err = capture_io { cli.start }
        expect(out).not_to include "WARNING"
      end
    end
  end

  describe "#start" do
    before do
      ARGV.replace(["start", "foo"])
      allow(Tmuxinator::Config).to receive_messages(validate: project)
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
      allow(Kernel).to receive(:exec)
    end

    context "no deprecations" do
      it "starts the project" do
        expect(Kernel).to receive(:exec)
        capture_io { cli.start }
      end

      it "accepts a flag for alternate name" do
        ARGV.replace(["start", "foo", "--name=bar"])

        expect(Kernel).to receive(:exec)
        capture_io { cli.start }
      end

      it "accepts a project config file flag" do
        ARGV.replace(["start", "foo", "--project-config=sample.yml"])

        expect(Kernel).to receive(:exec)
        capture_io { cli.start }
      end

      it "accepts additional arguments" do
        ARGV.replace(["start", "foo", "bar", "three=four"])

        expect(Kernel).to receive(:exec)
        capture_io { cli.start }
      end
    end

    context "with an invalid window command" do
      it "prints the error and exits" do
        project.yaml["windows"] = [{ "w" => [{ "echo a" => "b" }] }]
        message = "Window w: expected a command, not a YAML mapping or list. " \
                  "Quote the command.\n"

        expect(Kernel).not_to receive(:exec)
        expect { cli.start }.to raise_error(SystemExit).
          and output(message).to_stderr
      end
    end

    context "with --help flag" do
      it "shows help instead of starting project" do
        ARGV.replace(["start", "--help"])
        expect(Kernel).not_to receive(:exec)
        out, _err = capture_io { cli.start }
        expect(out).to include("start [PROJECT] [ARGS]")
        expect(out).to include("Options:")
      end

      it "shows help with -h flag" do
        ARGV.replace(["start", "-h"])
        expect(Kernel).not_to receive(:exec)
        out, _err = capture_io { cli.start }
        expect(out).to include("start [PROJECT] [ARGS]")
        expect(out).to include("Options:")
      end
    end

    context "deprecations" do
      before do
        allow($stdin).to receive_messages(getc: "y")
      end

      let(:project) { FactoryBot.build(:project_with_deprecations) }

      it "prints the deprecations" do
        out, _err = capture_io { cli.start }
        expect(out).to include "DEPRECATION"
      end

      context "with a wemux project" do
        let(:project) { FactoryBot.build(:wemux_project) }

        it "prints the wemux deprecation" do
          out, _err = capture_io { cli.start }
          expect(out).to include "wemux support will be removed"
        end
      end
    end

    include_examples :unsupported_version_message, :start, :foo
  end

  describe "#stop" do
    before do
      allow(Tmuxinator::Config).to receive_messages(validate: project)
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
      allow(Kernel).to receive(:exec)
    end

    context "with project name" do
      it "stops the project" do
        ARGV.replace(["stop", "foo"])
        expect(Kernel).to receive(:exec)
        out, err = capture_io { cli.start }
        expect(err).to eq ""
        expect(out).to eq ""
      end
    end

    context "without project name" do
      it "stops the project using .tmuxinator.yml" do
        ARGV.replace(["stop"])
        expect(Kernel).to receive(:exec)
        out, err = capture_io { cli.start }
        expect(err).to eq ""
        expect(out).to eq ""
      end
    end

    context "with --help flag" do
      it "shows help instead of stopping project" do
        ARGV.replace(["stop", "--help"])
        expect(Kernel).not_to receive(:exec)
        out, _err = capture_io { cli.start }
        expect(out).to include("stop [PROJECT]")
        expect(out).to include("Options:")
      end
    end

    include_examples :unsupported_version_message, :stop, :foo
  end

  describe "#stop(with project config file)" do
    before do
      allow(Tmuxinator::Config).to receive(:validate).and_call_original
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
      allow(Kernel).to receive(:exec)
    end

    it "stops the project" do
      ARGV.replace(["stop", "--project-config=#{project_config}"])
      expect(Tmuxinator::Config).to receive_messages(validate: project)
      expect(Kernel).to receive(:exec)
      out, err = capture_io { cli.start }
      expect(err).to eq ""
      expect(out).to eq ""
    end

    it "does not stop the project if given a bogus project config file" do
      ARGV.replace(["stop", "--project-config=bogus.yml"])
      expect(Kernel).not_to receive(:exec)
      expect { capture_io { cli.start } }.to raise_error(SystemExit)
    end

    it "does not set the project name" do
      ARGV.replace(["stop", "--project-config=#{project_config}"])
      expect(Tmuxinator::Config).
        to(receive(:validate).
           with(hash_including(name: nil)))
      capture_io { cli.start }
    end

    it "does not set the project name even when set" do
      ARGV.replace(["stop", "bar", "--project-config=#{project_config}"])
      expect(Tmuxinator::Config).
        to(receive(:validate).
           with(hash_including(name: nil)))
      capture_io { cli.start }
    end
  end

  context "help flags for commands without arguments" do
    commands = %w[stop-all implode doctor version]
    cases = commands.product(%w[--help -h])
    cases.concat([%w[stop-all --noconfirm --help], %w[stop-all -y -h]])
    cases.each do |command, *flags|
      it "shows #{command} help for #{flags.join(' ')} without running it" do
        expect($stdin).not_to receive(:gets)
        expect(Tmuxinator::Project).not_to receive(:active)
        expect(Tmuxinator::Project).not_to receive(:stop_all)
        expect(FileUtils).not_to receive(:remove_dir)
        expect(Tmuxinator::Doctor).not_to receive(:installed?)
        expect(Tmuxinator::Doctor).not_to receive(:editor?)
        expect(Tmuxinator::Doctor).not_to receive(:shell?)

        expected, help_err = capture_io { cli.bootstrap(["help", command]) }
        expect(help_err).to be_empty
        out, err = capture_io do
          expect { cli.bootstrap([command, *flags]) }.not_to raise_error
        end

        expect(err).to be_empty
        expect(out).to eq expected
      end
    end
  end

  describe "#stop_all" do
    before do
      allow(Tmuxinator::Config).to receive_messages(validate: project)
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
    end

    it "stops active projects without prompting with --noconfirm" do
      allow(Tmuxinator::Project).to receive(:active).
        and_return([["renamed", "api"], ["web", "web"]])
      expect(Tmuxinator::Project).to receive(:stop_all).with(%w[renamed web])
      ARGV.replace(["stop-all", "--noconfirm"])
      out, err = capture_io { cli.start }
      expect(err).to eq ""
      expect(out).to eq ""
    end

    it "reports an empty list without asking for confirmation" do
      allow(Tmuxinator::Project).to receive(:active).and_return([])
      expect(Tmuxinator::Project).not_to receive(:stop_all)
      expect_any_instance_of(described_class).not_to receive(:yes?)
      ARGV.replace(["stop-all"])

      out, err = capture_io { cli.start }

      expect(out).to eq "No active projects.\n"
      expect(err).to be_empty
    end

    it "stays silent with --noconfirm when no projects are active" do
      allow(Tmuxinator::Project).to receive(:active).and_return([])
      expect(Tmuxinator::Project).not_to receive(:stop_all)
      expect_any_instance_of(described_class).not_to receive(:yes?)
      ARGV.replace(["stop-all", "--noconfirm"])

      out, err = capture_io { cli.start }

      expect(out).to be_empty
      expect(err).to be_empty
    end

    it "lists the running sessions at the confirmation prompt" do
      allow(Tmuxinator::Project).to receive(:active).
        and_return([["renamed", "api"], ["web", "web"]])
      # cli.start creates its own instance, so stubbing cli is not enough
      allow_any_instance_of(described_class).to receive(:yes?).and_return(false)
      expect(Tmuxinator::Project).not_to receive(:stop_all)
      ARGV.replace(["stop-all"])

      out, _err = capture_io { cli.start }

      expect(out).to include("api")
      expect(out.scan("web").size).to eq 1
    end
  end

  describe "#local" do
    before do
      allow(Tmuxinator::Config).to receive_messages(validate: project)
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
      allow(Kernel).to receive(:exec)
    end

    shared_examples_for :local_project do
      it "starts the project" do
        expect(Kernel).to receive(:exec)
        out, err = capture_io { cli.start }
        expect(err).to eq ""
        expect(out).to eq ""
      end

      %w[--help -h].each do |flag|
        it "shows help without loading the local project for #{flag}" do
          ARGV << flag
          expect(Tmuxinator::Config).not_to receive(:validate)
          expect(Kernel).not_to receive(:exec)
          out, _err = capture_io { cli.start }
          expect(out).to include("local [ARGS]")
        end
      end

      it "keeps the first argument after the version warning flag" do
        ARGV.push("--suppress-tmux-version-warning", "demo", "env=dev")
        expect(Tmuxinator::Config).to receive(:validate).
          with(hash_including(args: ["demo", "env=dev"]))
        capture_io { cli.start }
      end

      it "passes positional arguments and settings to the local project" do
        ARGV.push("demo", "env=dev")
        expect(Tmuxinator::Config).to receive(:validate).
          with(hash_including(name: nil, args: ["demo", "env=dev"]))
        expect { capture_io { cli.start } }.not_to raise_error
      end
    end

    context "when the command used is 'local'" do
      before do
        ARGV.replace ["local"]
      end
      it_should_behave_like :local_project
    end

    context "when Thor dispatches '.' directly" do
      before do
        ARGV.replace ["."]
      end
      it_should_behave_like :local_project
    end

    [["demo", "--unknown", "word", "--help"], ["--help", "--unknown"]].
      each do |args|
        it "shows local help without loading the template for #{args}" do
          expect(Tmuxinator::Config).not_to receive(:validate)
          expect(Kernel).not_to receive(:exec)
          out, err = capture_io do
            expect { cli.bootstrap(["local", *args]) }.not_to raise_error
          end
          expect(out).to include("local [ARGS]")
          expect(err).to eq ""
        end
      end

    include_examples :unsupported_version_message, :local
  end

  describe "#start(custom_name)" do
    before do
      ARGV.replace(["start", "foo", "bar"])
      allow(Tmuxinator::Config).to receive_messages(validate: project)
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
      allow(Kernel).to receive(:exec)
    end

    context "no deprecations" do
      it "starts the project" do
        expect(Kernel).to receive(:exec)
        capture_io { cli.start }
      end
    end
  end

  describe "#start(with project config file)" do
    before do
      allow(Tmuxinator::Config).to receive(:validate).and_call_original
      allow(Tmuxinator::Config).to receive_messages(version: 1.9)
      allow(Kernel).to receive(:exec)
    end

    context "no deprecations" do
      it "starts the project if given a valid project config file" do
        ARGV.replace(["start", "--project-config=#{project_config}"])
        expect(Kernel).to receive(:exec)
        capture_io { cli.start }
      end

      it "does not start the project if given a bogus project config file" do
        ARGV.replace(["start", "--project-config=bogus.yml"])
        expect(Kernel).not_to receive(:exec)
        expect { capture_io { cli.start } }.to raise_error(SystemExit)
      end

      it "passes additional arguments through" do
        ARGV.replace(["start", "--project-config=#{project_config}", "extra"])
        expect(Tmuxinator::Config).
          to(receive(:validate).
             with(hash_including(args: array_including("extra"))))
        capture_io { cli.start }
      end

      it "does not set the project name" do
        ARGV.replace(["start", "--project-config=#{project_config}"])
        expect(Tmuxinator::Config).
          to(receive(:validate).
             with(hash_including(name: nil)))
        capture_io { cli.start }
      end
    end
  end

  describe "#edit" do
    let(:file) { StringIO.new }
    let(:name) { "test" }
    let(:path) { Tmuxinator::Config.default_project(name) }

    context "with --help flag" do
      it "shows help instead of editing a project" do
        ARGV.replace(["edit", "--help"])
        out, _err = capture_io { cli.start }
        expect(out).to include("edit [PROJECT]")
        expect(out).to include("Use local project file at ./.tmuxinator.yml")
        expect(out).to include("Options:")
      end
    end

    context "when the project file _does_ already exist" do
      let(:extra) { "  - extra: echo 'foobar'" }

      before do
        # make sure that no project file exists initially
        FileUtils.remove_file(path) if File.exist?(path)
        expect(File).not_to exist(path)

        # now generate a project file
        expect(described_class.new.generate_project_file(name, path)).to eq path
        expect(File).to exist path

        # add some content to the project file
        File.open(path, "w") do |f|
          f.write(extra)
          f.flush
        end
        expect(File.read(path)).to match %r{#{extra}}

        # get ready to run `tmuxinator edit #{name}`
        ARGV.replace ["edit", name]
      end

      it "should _not_ generate a new project file" do
        capture_io { cli.start }
        expect(File.read(path)).to match %r{#{extra}}
      end
    end

    context "when the project file does not already exist" do
      let(:path) { File.join(Dir.tmpdir, "#{name}.yml") }

      before do
        allow(Tmuxinator::Config).to receive(:project).with(name).
          and_return(path)
        ARGV.replace(["edit", name])
        allow(File).to receive(:exist?).with(anything).and_call_original
        allow(File).to receive(:exist?).with(path).and_return(false)
      end

      it "exits instead of generating a project file" do
        expect { cli.start }.to raise_error(SystemExit)
        expect(File).not_to exist(path)
      end
    end
  end

  describe "#open" do
    let(:file) { StringIO.new }
    let(:name) { "test" }
    let(:path) { Tmuxinator::Config.default_project(name) }

    context "with --help flag" do
      it "shows help instead of opening a project" do
        ARGV.replace(["open", "--help"])
        out, _err = capture_io { cli.start }
        expect(out).to include("open [PROJECT]")
        expect(out).to include("Use local project file at ./.tmuxinator.yml")
        expect(out).to include("Options:")
      end
    end

    context "when the project file does not already exist" do
      before do
        ARGV.replace(["open", name])
        allow(File).to receive(:open) { |&block| block.yield file }
        allow(File).to receive(:exist?).with(anything).and_return(false)
      end

      it "creates and opens a tmuxinator project file" do
        expect(Kernel).to receive(:system).
          with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path)

        capture_io { cli.start }

        expect(file.string).to_not be_empty
      end
    end

    context "when the project file already exists" do
      let(:extra) { "  - extra: echo 'foobar'" }
      let(:path) { File.join(Dir.tmpdir, "#{name}.yml") }

      before do
        allow(Tmuxinator::Config).to receive(:project).with(name).
          and_return(path)
        FileUtils.remove_file(path) if File.exist?(path)
        expect(described_class.new.generate_project_file(name, path)).to eq path

        File.open(path, "w") do |f|
          f.write(extra)
          f.flush
        end

        ARGV.replace(["open", name])
      end

      it "opens the existing project file without replacing it" do
        expect(Kernel).to receive(:system).
          with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path)

        capture_io { cli.start }

        expect(File.read(path)).to match %r{#{extra}}
      end
    end
  end

  describe "choosing the project file" do
    around do |example|
      Dir.mktmpdir do |dir|
        @xdg = "#{dir}/xdg"
        @home = "#{dir}/home"
        FileUtils.mkdir_p(["#{@xdg}/archive", @home])
        example.run
      end
    end

    before do
      allow(Tmuxinator::Config).to receive_messages(
        environment?: false, environment: "", xdg: @xdg, home: @home
      )
    end

    ["edit", "open", "new"].each do |command|
      {
        "in the older folder" => "home/old.yml",
        "in a sub-folder" => "xdg/archive/old.yml",
        "with the .yaml extension" => "xdg/old.yaml"
      }.each do |place, file|
        it "makes `#{command}` use a file #{place}, as `start` does" do
          path = "#{File.dirname(@xdg)}/#{file}"
          File.write(path, "name: old\n")
          expect(Kernel).to receive(:system).
            with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path).and_return(true)

          name = file.include?("/archive/") ? "archive/old" : "old"
          ARGV.replace([command, name])
          capture_io { cli.start }

          expect(Dir["#{File.dirname(@xdg)}/**/*.{yml,yaml}"]).to eq([path])
          expect(File.read(path)).to eq("name: old\n")
        end
      end
    end

    ["edit", "open"].each do |command|
      it "makes `#{command}` accept the short name of a nested file" do
        path = "#{@xdg}/archive/old.yml"
        File.write(path, "name: old\n")
        expect(Kernel).to receive(:system).
          with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path).and_return(true)

        ARGV.replace([command, "old"])
        capture_io { cli.start }
      end
    end

    [%w[new api], %w[copy source api]].each do |args|
      it "makes `#{args.first}` create api without touching archive/api" do
        path = "#{@xdg}/api.yml"
        nested = "#{@xdg}/archive/api.yml"
        File.write(nested, "name: nested\n")
        File.write("#{@xdg}/source.yml", "name: source\n")
        allow(FileUtils).to receive(:copy_file).and_call_original
        expect(Kernel).to receive(:system).
          with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path).and_return(true)

        ARGV.replace(args)
        capture_io { cli.start }

        expect(File).to exist(path)
        expect(File.read(nested)).to eq("name: nested\n")
      end
    end

    it "reports an ERB syntax error before writing a project file" do
      template = "#{@xdg}/default.yml"
      File.write(template, "<% if %>\n")

      expect(exit_message(%w[new q])).
        to eq("Failed to parse config file: #{template}: ERB syntax error\n")
      expect(File).not_to exist("#{@xdg}/q.yml")
    end

    it "reports a file in place of the configured directory" do
      path = "#{@xdg}/config"
      File.write(path, "")
      allow(Tmuxinator::Config).to receive(:environment).and_call_original
      allow(Tmuxinator::Config).to receive(:environment?).and_call_original
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").and_return(path)

      message = "Can't create #{path}: File exists\n"
      expect(exit_message(%w[new q])).to eq(message)
      # "stop-all" is looked up as a project before Thor starts
      expect do
        expect { cli.bootstrap(%w[stop-all -y]) }.to raise_error(SystemExit)
      end.to output(message).to_stderr
    end

    it "reports a missing destination folder", :aggregate_failures do
      allow(FileUtils).to receive(:copy_file).and_call_original
      File.write("#{@xdg}/g.yml", "name: g\n")
      status = instance_double(Process::Status, success?: true)
      allow(Tmuxinator::Config).to receive(:version).and_return(3.5)
      allow(Tmuxinator::Util).to receive(:read_tmux).and_return(["", status])

      expect(exit_message(%w[copy g work/g])).
        to eq("Can't copy g to work/g: No such file or directory\n")
      [%w[new work/h], %w[new work/h somesession]].each do |args|
        expect(exit_message(args)).
          to eq("Can't write #{@xdg}/work/h.yml: No such file or directory\n")
      end
      expect(File).not_to exist("#{@xdg}/work")
    end

    it "reports a directory at the copy destination" do
      allow(FileUtils).to receive(:copy_file).and_call_original
      File.write("#{@xdg}/g.yml", "name: g\n")
      Dir.mkdir("#{@xdg}/probe.yml")
      allow($stdin).to receive_messages(gets: "y")

      expected = [
        "probe already exists, would you like to overwrite it?",
        "Overwriting probe",
        "Can't copy g to probe: Is a directory"
      ]
      expect(exit_message(%w[copy g probe]).lines.map(&:rstrip)).to eq(expected)
    end

    it "preserves the source mode when copying a project to a new file" do
      allow(FileUtils).to receive(:copy_file).and_call_original
      source = "#{@xdg}/g.yml"
      File.write(source, "name: g\n")
      File.chmod(0o600, source)

      capture_io { cli.start(%w[copy g h]) }

      expect(File.stat("#{@xdg}/h.yml").mode & 0o777).to eq(0o600)
    end

    context "with TMUXINATOR_CONFIG set" do
      let(:custom) { "#{File.dirname(@xdg)}/custom" }

      before do
        FileUtils.mkdir_p("#{custom}/team")
        allow(Tmuxinator::Config).to receive_messages(
          environment?: true, environment: custom
        )
      end

      [%w[new web], %w[copy x web]].each do |args|
        it "makes `#{args.first}` create web, leaving unlisted web.yml" do
          path = "#{custom}/web.yml"
          unlisted = "#{@xdg}/web.yml"
          File.write(unlisted, "name: unlisted\n")
          File.write("#{custom}/team/web.yml", "name: nested\n")
          File.write("#{custom}/x.yml", "name: x\n")
          allow(FileUtils).to receive(:copy_file).and_call_original
          expect($stdin).not_to receive(:gets)
          expect(Kernel).to receive(:system).
            with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path).and_return(true)

          ARGV.replace(args)
          capture_io { cli.start }

          expect(File).to exist(path)
          expect(File.read(unlisted)).to eq("name: unlisted\n")
          expect(Tmuxinator::Config.project("web")).to eq(path)
        end
      end
    end
  end

  describe "opening a project file with $EDITOR" do
    let(:tmpdir) { Dir.mktmpdir }
    let(:ran) { File.join(tmpdir, "ran") }
    let(:source) { File.join(tmpdir, "mine.yml") }

    around do |example|
      Dir.chdir(tmpdir) { example.run }
    ensure
      FileUtils.remove_entry(tmpdir)
    end

    before do
      allow(Tmuxinator::Config).to receive_messages(environment: tmpdir)
      allow(Kernel).to receive(:system).and_call_original
      allow(FileUtils).to receive(:copy_file).and_call_original
      # A project file that leaves a trace if anything runs it
      File.write(source, "#!/bin/sh\ntouch '#{ran}'\n")
      File.chmod(0o755, source)
    end

    [nil, "", " \t"].each do |value|
      [%w[edit mine], %w[open mine], %w[new mine], %w[copy mine other]].
        each do |argv|
          it "fails '#{argv.first}' when $EDITOR is #{value.inspect}" do
            ENV["EDITOR"] = value
            out, err = capture_io do
              expect { cli.bootstrap(argv.dup) }.
                to raise_error(SystemExit) { |e| expect(e.status).to eq 1 }
            end

            expect(out).to be_empty
            expect(err).to start_with "$EDITOR is not set."
            expect(err).to include("#{argv.last}.yml")
            expect(File).not_to exist(ran)
          end
        end
    end

    it "keeps the file that 'new' creates" do
      ENV["EDITOR"] = nil
      capture_io do
        expect { cli.bootstrap(%w[new fresh]) }.to raise_error(SystemExit)
      end
      expect(File).to exist(File.join(tmpdir, "fresh.yml"))
    end

    it "runs an editor given with arguments" do
      editor = File.join(tmpdir, "editor")
      File.write(editor, "#!/bin/sh\nprintf '%s\\n' \"$@\" > args\n")
      File.chmod(0o755, editor)
      ENV["EDITOR"] = "./editor --wait"

      capture_io { cli.bootstrap(%w[edit mine]) }

      expect(File.read("args")).to eq "--wait\n#{source}\n"
      expect(File).not_to exist(ran)
    end
  end

  describe "#new" do
    let(:file) { StringIO.new }
    let(:name) { "test" }

    before do
      allow(File).to receive(:open) { |&block| block.yield file }
    end

    context "with --help flag" do
      it "shows help instead of creating project" do
        ARGV.replace(["new", "--help"])
        out, _err = capture_io { cli.start }
        expect(out).to include("new [PROJECT]")
        expect(out).to include("Use local project file at ./.tmuxinator.yml")
        expect(out).to include("Options:")
      end
    end

    context "without the --local option" do
      before do
        ARGV.replace(["new", name])
      end

      context "existing project doesn't exist" do
        before do
          expect(File).to receive_messages(exist?: false)
        end

        it "creates a new tmuxinator project file" do
          capture_io { cli.start }
          expect(file.string).to_not be_empty
        end
      end

      context "file exists" do
        let(:project_path) { Tmuxinator::Config.project(name).to_s }

        before do
          allow(File).to receive(:exist?).with(anything).and_return(false)
          expect(File).to receive(:exist?).with(project_path).and_return(true)
        end

        it "just opens the file" do
          expect(Kernel).to receive(:system).
            with("/bin/sh", "-c", '$EDITOR "$1"', "sh", project_path)
          capture_io { cli.start }
        end
      end
    end

    context "with the --local option" do
      before do
        ARGV.replace ["new", name, "--local"]
      end

      context "existing project doesn't exist" do
        before do
          allow(File).to receive(:exist?).at_least(:once) do
            false
          end
        end

        it "creates a new tmuxinator project file" do
          capture_io { cli.start }
          expect(file.string).to_not be_empty
        end

        it "sets the project root to the current directory" do
          capture_io { cli.start }
          expect(file.string).to include("\nroot: .\n")
          expect(file.string).to_not include("root: ~/")
        end
      end

      context "file exists" do
        let(:path) { Tmuxinator::Config::LOCAL_DEFAULTS[0] }
        before do
          expect(File).to receive(:exist?).with(path) { true }
        end

        it "just opens the file" do
          expect(Kernel).to receive(:system).
            with("/bin/sh", "-c", '$EDITOR "$1"', "sh", path)
          capture_io { cli.start }
        end
      end
    end

    # this command variant only works for tmux version 1.6 and up.
    context "from a session" do
      context "with tmux >= 1.6" do
        let(:success_status) { instance_double(Process::Status, success?: true) }
        let(:failure_status) { instance_double(Process::Status, success?: false) }

        let(:project_path) { Tmuxinator::Config.default_project(name) }

        before do
          allow(Tmuxinator::Config).to receive(:version).and_return(1.6)
          allow(SecureRandom).to receive(:hex).and_return("SEP", "END")
          # other examples can leave a project file with this name
          allow(File).to receive(:exist?).and_call_original
          allow(File).to receive(:exist?).with(project_path).and_return(false)
        end

        def tmux_output(*records)
          records.map { |fields| "#{fields.join('SEP')}END\n" }.join
        end

        def window_record(name, path, index: 0, active: 1)
          [index, name, "tiled", active, path]
        end

        def pane_record(path, window: 0)
          [window, path]
        end

        context "session exists" do
          before do
            ARGV.replace ["new", name, "existing-session"]
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(window_record("editor", "/workspace/app")),
                success_status,
              ],
              [
                tmux_output(pane_record("/workspace/app")),
                success_status,
              ],
              [
                "default-path \"/workspace/app\"\n",
                success_status,
              ]
            )
          end

          it "creates a project file" do
            capture_io { cli.start }
            expect(file.string).to_not be_empty
            # make sure the output is valid YAML
            expect { YAML.parse file.string }.to_not raise_error
          end
        end

        context "project file already exists" do
          before do
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(window_record("editor", "/workspace/app")),
                success_status,
              ],
              [
                tmux_output(pane_record("/workspace/app")),
                success_status,
              ],
              ["", success_status]
            )
            allow(File).to receive(:exist?).with(project_path).and_return(true)
          end

          it "overwrites the file after confirmation" do
            ARGV.replace ["new", name, "existing-session"]
            expect($stdin).to receive(:gets).and_return("y")
            out, _err = capture_io { cli.start }
            expect(out).to include "#{project_path} already exists"
            expect(YAML.safe_load(file.string)["name"]).to eq name
          end

          ["n", nil].each do |answer|
            it "keeps the file when the answer is #{answer.inspect}" do
              ARGV.replace ["new", name, "existing-session"]
              allow($stdin).to receive_messages(gets: answer)
              expect(File).not_to receive(:open).with(project_path, "w")
              expect { capture_io { cli.start } }.
                to raise_error(an_instance_of(SystemExit).
                  and(having_attributes(status: 1)))
            end
          end

          it "asks before overwriting the local project file" do
            local_path = Tmuxinator::Config::LOCAL_DEFAULTS[0]
            allow(File).to receive(:exist?).with(local_path).and_return(true)
            ARGV.replace ["new", name, "existing-session", "--local"]
            allow($stdin).to receive_messages(gets: "n")
            expect(File).not_to receive(:open).with(local_path, "w")
            expect { capture_io { cli.start } }.to raise_error SystemExit
          end

          it "overwrites the file without asking with --force" do
            ARGV.replace ["new", name, "existing-session", "--force"]
            expect($stdin).not_to receive(:gets)
            expect { capture_io { cli.start } }.not_to raise_error
            expect(YAML.safe_load(file.string)["name"]).to eq name
          end
        end

        context "pane path contains shell metacharacters" do
          let(:pane_path) { "/workspace/app&(1);$dir" }

          before do
            ARGV.replace ["new", name, "existing-session"]
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(window_record("editor", pane_path)),
                success_status,
              ],
              [tmux_output(pane_record(pane_path)), success_status],
              ["", success_status]
            )
          end

          it "quotes the path in the pane command" do
            capture_io { cli.start }
            config = YAML.safe_load(file.string)
            command = config["windows"][0]["editor"]["panes"][0]
            expect(command).to eq 'cd /workspace/app\&\(1\)\;\$dir'
          end
        end

        context "captured values contain ERB tags" do
          let(:window_name) { "<%=1%>" }
          let(:root) { "/workspace/<%=2%>" }
          let(:pane_path) { "/workspace/<%3" }

          before do
            ARGV.replace ["new", name, "existing-session"]
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(window_record(window_name, root)),
                success_status,
              ],
              [
                tmux_output(pane_record(pane_path)),
                success_status,
              ],
              ["", success_status]
            )
          end

          it "keeps the values literal when the project is loaded" do
            capture_io { cli.start }
            allow(File).to receive(:binread).with("project").
              and_return(file.string)
            rendered = Tmuxinator::Project.render_template("project", binding)

            expect(YAML.safe_load(rendered)).to eq(
              "name" => name,
              "project_root" => root,
              "windows" => [
                {
                  window_name => {
                    "layout" => "tiled",
                    "panes" => ["cd #{pane_path.shellescape}"]
                  }
                }
              ]
            )
          end
        end

        context "paths contain whitespace" do
          before do
            ARGV.replace ["new", name, "existing-session"]
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(
                  window_record("editor", "/workspace/my  app "),
                  window_record("server", "/workspace/other dir",
                                index: 1, active: 0)
                ),
                success_status,
              ],
              [
                tmux_output(
                  pane_record("/workspace/my  app "),
                  pane_record("/workspace/my app/lib"),
                  pane_record("/workspace/other dir", window: 1)
                ),
                success_status,
              ],
              ["", success_status]
            )
          end

          it "preserves the paths and groups panes by window" do
            capture_io { cli.start }
            config = YAML.safe_load(file.string)
            panes = config["windows"].map do |window|
              window.values.first["panes"].map(&:shellsplit)
            end

            expect(config["project_root"]).to eq "/workspace/my  app "
            expect(panes).to eq(
              [
                [
                  ["cd", "/workspace/my  app "],
                  ["cd", "/workspace/my app/lib"],
                ],
                [["cd", "/workspace/other dir"]],
              ]
            )
          end
        end

        context "window names contain spaces or repeat" do
          before do
            ARGV.replace ["new", name, "existing-session"]
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(
                  window_record("my editor", "/a"),
                  window_record("logs", "/b", index: 1, active: 0),
                  window_record("logs", "/c", index: 2, active: 0)
                ),
                success_status,
              ],
              [
                tmux_output(
                  pane_record("/a"),
                  pane_record("/b", window: 1),
                  pane_record("/c", window: 2)
                ),
                success_status,
              ],
              ["", success_status]
            )
          end

          it "keeps each window's name and panes" do
            capture_io { cli.start }
            windows = YAML.safe_load(file.string)["windows"]

            expect(windows.map { |w| [w.keys.first, w.values.first["panes"]] }).
              to eq(
                [
                  ["my editor", ["cd /a"]],
                  ["logs", ["cd /b"]],
                  ["logs", ["cd /c"]],
                ]
              )
          end
        end

        context "tmux only expands the formats available in 1.6" do
          # A window linked into the session twice has one entry per index.
          let(:windows) do
            [["0", "editor"], ["1", "logs"], ["2", "editor"]]
          end

          before do
            ARGV.replace ["new", name, "existing-session"]
            allow(Tmuxinator::Util).to receive(:read_tmux) do |*args, **|
              rows = windows.map do |index, window_name|
                {
                  "W" => window_name,
                  "window_index" => index,
                  "window_layout" => "tiled",
                  "window_active" => "0",
                  "pane_id" => window_name == "editor" ? "%1" : "%2",
                }
              end
              [expand_formats(args, rows), success_status]
            end
          end

          def expand_formats(args, rows)
            return "" unless args.include?("-F")

            rows.map do |row|
              line = args.last.gsub("#W", row["W"]).
                     gsub(/\#\{(\w+)\}/) { row.fetch(Regexp.last_match(1), "") }
              "#{line}\n"
            end.join
          end

          it "gives each window only its own panes" do
            capture_io { cli.start }
            windows = YAML.safe_load(file.string)["windows"]

            expect(windows.map { |w| [w.keys.first, w.values.first["panes"]] }).
              to eq(
                [["editor", ["cd"]], ["logs", ["cd"]], ["editor", ["cd"]]]
              )
          end
        end

        context "session name contains shell and tmux syntax" do
          before do
            ARGV.replace ["new", name, "a b $(c);"]
          end

          it "targets the session even when a window has the same name" do
            {
              "list-windows" => "a b $(c)\\;",
              "list-panes" => "a b $(c);:",
              "show-options" => "a b $(c);:",
            }.each do |command, target|
              expect(Tmuxinator::Util).to receive(:read_tmux) do |*args|
                expect(args.first(3)).to eq ["tmux", "-u", command]
                expect(args[args.index("-t") + 1]).to eq target
                ["", success_status]
              end.ordered
            end
            capture_io { cli.start }
          end
        end

        {
          "src:0" => "src:0",
          "src:one;" => "src:one\\;",
          "@0" => "@0",
          "%0" => "%0",
        }.each do |session, target|
          it "preserves the explicit tmux target #{session}" do
            ARGV.replace ["new", name, session]
            expect(Tmuxinator::Util).to receive(:read_tmux).thrice do |*args|
              expect(args[args.index("-t") + 1]).to eq target
              ["", success_status]
            end
            capture_io { cli.start }
          end
        end

        context "captured values cannot be used literally" do
          before do
            ARGV.replace ["new", name, "existing-session"]
          end

          def capture_session(window: "editor", root: "/workspace/app",
                              path: "/workspace/app", options: "")
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              [
                tmux_output(window_record(window, root)),
                success_status,
              ],
              [tmux_output(pane_record(path)), success_status],
              [options, success_status]
            )
          end

          def expect_refusal
            expect(File).not_to receive(:open)
            out, err = capture_io do
              expect { cli.start }.to raise_error SystemExit
            end
            expect(out).to be_empty
            expect(err).to include("Cannot create a project")
          end

          {
            "a window name with a tmux command format" => { window: "a#(b)" },
            "a window name with a tmux variable format" => { window: "a\#{b}" },
            "a root with a tmux command format" => { root: "/a/#(b)" },
            "a default-path with a tmux format" => {
              options: "default-path \"/a/\#{b}\"\n",
            },
            "a default-path with a newline" => {
              options: "default-path \"/a\nb\"\n",
            },
            "a pane path with a control character" => { path: "/a\u0015b" },
            "a pane path with a newline" => { path: "/a\nb" },
            "a pane path that continues like a record" => {
              path: "/a\neditor /b",
            },
            "a root with a newline" => { root: "/a\nb" },
            "a pane path that is not valid UTF-8" => { path: "/a\xffb" },
          }.each do |description, values|
            it "writes no file for #{description}" do
              capture_session(**values)
              expect_refusal
            end
          end

          it "writes a bare cd for an empty pane path" do
            capture_session(path: "")
            capture_io { cli.start }
            config = YAML.safe_load(file.string)
            expect(config["windows"][0]["editor"]["panes"]).to eq ["cd"]
          end
        end

        context "session doesn't exist" do
          before do
            ARGV.replace ["new", name, "sessiondoesnotexist"]
            allow(Tmuxinator::Util).to receive(:read_tmux).and_return(
              ["", failure_status],
              ["", failure_status],
              ["", failure_status]
            )
          end

          it "reports the missing session" do
            expect(exit_message).
              to eq("Session 'sessiondoesnotexist' doesn't exist.\n")
          end
        end
      end

      context "with tmux < 1.6" do
        before do
          ARGV.replace ["new", name, "sessionname"]
          allow(Tmuxinator::Config).to receive(:version).and_return(1.5)
        end

        it "is unsupported" do
          expect(exit_message).
            to eq("Creating projects from sessions is unsupported " \
                  "for tmux version 1.5 or lower.\n")
        end
      end
    end
  end

  describe "#copy" do
    before do
      ARGV.replace(["copy", "foo", "bar"])
      allow(Tmuxinator::Config).to receive(:exist?) { true }
    end

    context "with --help flag" do
      it "shows help instead of copying project" do
        ARGV.replace(["copy", "--help"])
        expect(FileUtils).not_to receive(:copy_file)
        out, _err = capture_io { cli.start }
        expect(out).to include("copy [EXISTING] [NEW]")
        expect(out).to include("Options:")
      end

      it "shows help with -h flag" do
        ARGV.replace(["copy", "-h"])
        expect(FileUtils).not_to receive(:copy_file)
        out, _err = capture_io { cli.start }
        expect(out).to include("copy [EXISTING] [NEW]")
        expect(out).to include("Options:")
      end

      it "shows help when only one argument provided" do
        ARGV.replace(["copy", "foo"])
        expect(FileUtils).not_to receive(:copy_file)
        out, _err = capture_io { cli.start }
        expect(out).to include("copy [EXISTING] [NEW]")
      end
    end

    context "new project already exists" do
      before do
        allow($stdin).to receive_messages(gets: "y")
      end

      it "prompts user to confirm overwrite" do
        expect(FileUtils).to receive(:copy_file)
        capture_io { cli.start }
      end
    end

    context "existing project doesn't exist" do
      before do
        allow(Tmuxinator::Config).to receive(:exist?) { false }
      end

      it "exit with error code" do
        expect { capture_io { cli.start } }.to raise_error SystemExit
      end
    end

    context "both names refer to the same file" do
      let(:contents) { "name: foo\nwindows:\n  - editor: vim\n" }

      around do |example|
        Dir.mktmpdir do |dir|
          @foo = File.join(dir, "foo.yml")
          @bar = File.join(dir, "bar.yml")
          File.write(@foo, contents)
          File.symlink(@foo, @bar)
          example.run
        end
      end

      before do
        allow(Tmuxinator::Config).to receive(:environment).
          and_return(File.dirname(@foo))
        allow($stdin).to receive_messages(gets: "y")
        allow(Kernel).to receive(:system)
      end

      ["foo", "bar"].each do |new|
        it "keeps the contents when copying foo to #{new}" do
          ARGV.replace(["copy", "foo", new])
          expect { capture_io { cli.start } }.to raise_error SystemExit
          expect(File.read(@foo)).to eq contents
        end
      end
    end
  end

  describe "#debug" do
    context "named project" do
      before do
        allow(Tmuxinator::Config).to receive_messages(validate: project)
        expect(project).to receive(:render)
      end

      it "renders the project" do
        ARGV.replace(["debug", "foo"])
        capture_io { cli.start }
      end

      it "force attach renders the project with attach code" do
        ARGV.replace(["debug", "--attach=true", "sample"])
        capture_io { cli.start }
        # Currently no project is rendered at all,
        #   because the project file is not found
        # expect(out).to include "attach-session"
      end

      it "force detach renders the project without attach code" do
        ARGV.replace(["debug", "--attach=false", "sample"])
        capture_io { cli.start }
        # Currently no project is rendered at all
        # expect(out).to_not include "attach-session"
      end

      it "renders the project with custom session" do
        ARGV.replace(["debug", "sample", "bar"])
        capture_io { cli.start }
      end
    end

    context "project config file" do
      before do
        allow(Tmuxinator::Config).to receive_messages(version: 1.9)
        expect(Tmuxinator::Config).to receive(:validate).and_call_original
      end

      it "renders the project if given a valid project config file" do
        ARGV.replace(["debug", "--project-config=#{project_config}"])
        expect { cli.start }.to output(/sample_with_project_config/).to_stdout
      end

      it "does not render the project if given a bogus project config file" do
        ARGV.replace(["debug", "--project-config=bogus.yml"])
        expect { capture_io { cli.start } }.to raise_error(SystemExit)
      end
    end
  end

  describe "#delete" do
    def delete_failure_output
      capture_io do
        expect { cli.start }.to raise_error(SystemExit) do |error|
          expect(error.status).to eq(1)
        end
      end
    end

    context "with --help flag" do
      it "shows help instead of deleting project" do
        ARGV.replace(["delete", "--help"])
        expect(FileUtils).not_to receive(:rm)
        out, _err = capture_io { cli.start }
        expect(out).to include("delete [PROJECT1] [PROJECT2]")
        expect(out).to include("Options:")
      end

      it "shows help with -h flag" do
        ARGV.replace(["delete", "-h"])
        expect(FileUtils).not_to receive(:rm)
        out, _err = capture_io { cli.start }
        expect(out).to include("delete [PROJECT1] [PROJECT2]")
        expect(out).to include("Options:")
      end

      it "shows help when no arguments provided" do
        ARGV.replace(["delete"])
        expect(FileUtils).not_to receive(:rm)
        out, _err = capture_io { cli.start }
        expect(out).to include("delete [PROJECT1] [PROJECT2]")
      end
    end

    context "with a single argument" do
      before do
        ARGV.replace(["delete", "foo"])
        allow($stdin).to receive_messages(gets: "y")
      end

      context "project exists" do
        before do
          allow(Tmuxinator::Config).to receive(:exist?) { true }
        end

        it "deletes the project" do
          expect(FileUtils).to receive(:rm)
          capture_io { cli.start }
        end
      end

      context "local project exists" do
        before do
          allow(Tmuxinator::Config).to receive(:exist?) { true }
          expect(Tmuxinator::Config).to receive(:project) { "local" }
        end

        it "deletes the local project" do
          expect(FileUtils).to receive(:rm).with("local")
          capture_io { cli.start }
        end
      end

      context "project doesn't exist" do
        before do
          allow(Tmuxinator::Config).to receive(:exist?) { false }
        end

        it "reports the missing project on stderr and exits with status 1" do
          verbose = $VERBOSE
          $VERBOSE = nil # as with RUBYOPT=-W0
          out, err = delete_failure_output
          expect(out).to be_empty
          expect(err).to eq("foo does not exist!\n")
        ensure
          $VERBOSE = verbose
        end
      end
    end

    it "asks once and deletes once when a project name is repeated",
       :in_tmpdir do
      ARGV.replace(%w[delete foo foo])
      config = Tmuxinator::Config.default_project("foo")
      File.write(config, "name: foo\n")
      expect($stdin).to receive(:gets).once.and_return("y")
      expect(FileUtils).to receive(:rm).with(config).once.and_call_original

      out, err = capture_io { expect { cli.start }.not_to raise_error }
      expect(out.scan("Are you sure you want to delete foo?").size).to eq(1)
      expect(err).to be_empty
      expect(File.exist?(config)).to be false
    end

    context "with multiple arguments" do
      before do
        ARGV.replace(["delete", "foo", "bar"])
        allow($stdin).to receive_messages(gets: "y")
      end

      context "all projects exist" do
        before do
          allow(Tmuxinator::Config).to receive(:exist?).and_return(true)
        end

        it "deletes the projects" do
          expect(FileUtils).to receive(:rm).exactly(2).times
          capture_io { cli.start }
        end
      end

      context "only one project exists" do
        before do
          allow(Tmuxinator::Config).to receive(:exist?).with(name: "foo") {
            true
          }
          allow(Tmuxinator::Config).to receive(:exist?).with(name: "bar") {
            false
          }
        end

        it "deletes one project" do
          expect(FileUtils).to receive(:rm)
          _, err = delete_failure_output
          expect(err).to eq("bar does not exist!\n")
        end
      end

      context "with missing projects before and between existing projects" do
        before do
          ARGV.replace(%w[delete missing-first foo missing-between bar])
          allow(Tmuxinator::Config).to receive(:exist?) do |name:|
            %w[foo bar].include?(name)
          end
          allow(Tmuxinator::Config).to receive(:project) do |name|
            "#{name}.yml"
          end
        end

        it "deletes both existing projects and exits with status 1" do
          expect(FileUtils).to receive(:rm).with("foo.yml").ordered
          expect(FileUtils).to receive(:rm).with("bar.yml").ordered

          _, err = delete_failure_output
          expect(err).to eq("missing-first does not exist!\n" \
                            "missing-between does not exist!\n")
        end

        [Errno::EPIPE, Errno::ENOSPC].each do |write_error|
          it "does the same when writing to stderr raises #{write_error}" do
            allow(cli).to receive(:new).and_wrap_original do |original, *args|
              original.call(*args).tap do |instance|
                allow(instance).to receive(:say_error).and_raise(write_error)
              end
            end
            expect(FileUtils).to receive(:rm).with("foo.yml")
            expect(FileUtils).to receive(:rm).with("bar.yml")

            delete_failure_output
          end
        end
      end

      context "all projects do not exist" do
        before do
          allow(Tmuxinator::Config).to receive(:exist?).and_return(false)
        end

        it "outputs multiple error messages" do
          out, err = delete_failure_output
          expect(out).to be_empty
          expect(err).to eq("foo does not exist!\nbar does not exist!\n")
        end
      end
    end
  end

  describe "yes/no questions" do
    let(:question) { "Are you sure you want to delete foo?(y/n) " }

    before do
      ARGV.replace(["delete", "foo"])
      allow(Tmuxinator::Config).to receive_messages(exist?: true)
    end

    def answer(input, tty:)
      stdin = StringIO.new(input)
      allow(stdin).to receive_messages(tty?: tty)
      original = $stdin
      $stdin = stdin
      capture_io { cli.start }.first
    ensure
      $stdin = original
    end

    ["y\n", "yes\n", " YES \n", "y"].each do |input|
      it "takes #{input.inspect} as yes" do
        expect(FileUtils).to receive(:rm)
        expect(answer(input, tty: false)).to eq "#{question}\nDeleted foo\n"
      end
    end

    ["n\n", "\n", "yep\n", "any\n", ""].each do |input|
      it "takes #{input.inspect} as no" do
        expect(FileUtils).not_to receive(:rm)
        expect(answer(input, tty: false)).to eq "#{question}\n"
      end
    end

    it "leaves the line break to the terminal" do
      expect(answer("n\n", tty: true)).to eq question
      expect(answer("", tty: true)).to eq "#{question}\n"
    end

    it "shows the question before it reads the answer" do
      output = StringIO.new
      shown = nil
      allow($stdin).to receive(:gets) do
        shown = output.string.dup
        "n\n"
      end
      original = $stdout
      $stdout = output
      cli.start
      expect(shown).to eq question
    ensure
      $stdout = original
    end
  end

  describe "#implode" do
    around do |example|
      Dir.mktmpdir do |dir|
        @xdg = "#{dir}/xdg"
        @home = "#{dir}/home"
        @custom = "#{dir}/custom[config]"
        FileUtils.mkdir_p(["#{@xdg}/nested", @home, @custom])
        example.run
      end
    end

    before do
      ARGV.replace(["implode"])
      allow($stdin).to receive_messages(gets: "y")
      allow(FileUtils).to receive(:rm).and_call_original
      allow(Tmuxinator::Config).to receive_messages(
        environment?: false, environment: "", xdg: @xdg, home: @home
      )
      File.write("#{@xdg}/project.yml", "name: project")
      File.write("#{@xdg}/nested/other.yaml", "name: other")
      File.write("#{@xdg}/nested/notes.txt", "keep me")
      File.write("#{@home}/old.yaml", "name: old")
      File.write("#{@custom}/custom.yml", "name: custom")
    end

    it "names the configuration directories when asking for confirmation" do
      out, = capture_io { cli.start }

      expect(out).to include(@xdg, @home)
    end

    it "removes project files but preserves unrelated files" do
      capture_io { cli.start }

      expect(File).not_to exist("#{@xdg}/project.yml")
      expect(File).not_to exist("#{@xdg}/nested/other.yaml")
      expect(File.read("#{@xdg}/nested/notes.txt")).to eq("keep me")
      expect(File).not_to exist(@home)
    end

    it "continues when an empty configuration directory cannot be read" do
      FileUtils.rm(["#{@xdg}/project.yml", "#{@xdg}/nested/other.yaml",
                    "#{@xdg}/nested/notes.txt"])
      Dir.rmdir("#{@xdg}/nested")
      allow(Dir).to receive(:empty?).and_wrap_original do |original, directory|
        raise Errno::EACCES if File.identical?(directory, @xdg)

        original.call(directory)
      end

      capture_io { cli.start }

      expect(File).to be_directory(@xdg)
      expect(File).not_to exist("#{@home}/old.yaml")
      expect(File).not_to exist(@home)
    end

    it "unlinks a symlinked configuration root without touching its target" do
      target = "#{@home}-target"
      File.rename(@home, target)
      File.symlink(target, @home)
      File.write("#{target}/notes.txt", "keep me")

      capture_io { cli.start }

      expect(File).not_to be_symlink(@home)
      expect(File).not_to exist(@home)
      expect(File.read("#{target}/old.yaml")).to eq("name: old")
      expect(File.read("#{target}/notes.txt")).to eq("keep me")
    end

    it "does not follow symlinked subdirectories" do
      target = "#{@home}-target"
      FileUtils.mkdir_p(target)
      File.write("#{target}/outside.yml", "name: outside")
      link = "#{@xdg}/linked"
      File.symlink(target, link)

      capture_io { cli.start }

      expect(File).to be_symlink(link)
      expect(File.read("#{target}/outside.yml")).to eq("name: outside")
    end

    it "removes empty subdirectories and their empty configuration root" do
      FileUtils.mkdir_p("#{@home}/a/b")
      File.write("#{@home}/a/b/web.yml", "name: web")
      FileUtils.mkdir_p("#{@xdg}/emptying")
      File.write("#{@xdg}/emptying/project.yml", "name: another")

      capture_io { cli.start }

      expect(File).not_to exist(@home)
      expect(File).not_to exist("#{@xdg}/emptying")
      expect(File.read("#{@xdg}/nested/notes.txt")).to eq("keep me")
    end

    it "preserves hidden YAML and other hidden files not listed as projects" do
      File.write("#{@xdg}/.foo.yml", "name: foo")
      File.write("#{@xdg}/.notes", "keep me")
      FileUtils.mkdir_p("#{@xdg}/.github/workflows")
      File.write("#{@xdg}/.github/workflows/ci.yml", "name: CI")
      File.write("#{@xdg}/.pre-commit-config.yaml", "repos: []")

      capture_io { cli.start }

      expect(File).not_to exist("#{@xdg}/project.yml")
      expect(File.read("#{@xdg}/.foo.yml")).to eq("name: foo")
      expect(File.read("#{@xdg}/.notes")).to eq("keep me")
      expect(File.read("#{@xdg}/.github/workflows/ci.yml")).to eq("name: CI")
      expect(File.read("#{@xdg}/.pre-commit-config.yaml")).to eq("repos: []")
    end

    it "preserves unrelated empty directories, including git refs" do
      FileUtils.mkdir_p("#{@xdg}/.git/refs/heads")
      FileUtils.mkdir_p("#{@xdg}/.git/refs/tags")
      FileUtils.mkdir_p("#{@xdg}/unrelated/empty")
      FileUtils.mkdir_p("#{@home}/unrelated")
      FileUtils.mkdir_p("#{@xdg}/parent/empty")
      File.write("#{@xdg}/parent/project.yml", "name: project")
      FileUtils.mkdir_p("#{@xdg}/parents/child/grandchild")
      File.write("#{@xdg}/parents/child/grandchild/web.yml", "name: web")

      capture_io { cli.start }

      expect(File).not_to exist("#{@xdg}/parent/project.yml")
      expect(File).not_to exist("#{@xdg}/parents")
      expect(File).to be_directory("#{@xdg}/.git/refs/heads")
      expect(File).to be_directory("#{@xdg}/.git/refs/tags")
      expect(File).to be_directory("#{@xdg}/unrelated/empty")
      expect(File).to be_directory("#{@xdg}/parent/empty")
      expect(File).not_to exist("#{@home}/old.yaml")
      expect(File).to be_directory("#{@home}/unrelated")
    end

    it "keeps projects when confirmation is declined" do
      allow($stdin).to receive(:gets).and_return("n")
      capture_io { cli.start }

      expect(File).to exist("#{@xdg}/project.yml")
      expect(File).to exist("#{@home}/old.yaml")
    end

    context "$TMUXINATOR_CONFIG specified" do
      before do
        allow(ENV).to receive(:[]).and_call_original
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").and_return(@custom)
        allow(Tmuxinator::Config).to receive(:environment?).and_call_original
        allow(Tmuxinator::Config).to receive(:environment).and_call_original
      end

      it "unlinks a configured symlink with a trailing slash" do
        FileUtils.rm("#{@custom}/custom.yml")
        FileUtils.rmdir(@custom)
        File.symlink(@home, @custom)
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return("#{@custom}/")

        capture_io { cli.start }

        expect(File).not_to be_symlink(@custom)
        expect(File.read("#{@home}/old.yaml")).to eq("name: old")
      end

      it "unlinks a configured symlink ending in /." do
        FileUtils.rm("#{@custom}/custom.yml")
        FileUtils.rmdir(@custom)
        File.symlink(@home, @custom)
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return("#{@custom}/.")

        capture_io { cli.start }

        expect(File).not_to be_symlink(@custom)
        expect(File).not_to exist(@custom)
        expect(File.read("#{@home}/old.yaml")).to eq("name: old")
      end

      it "deletes all projects when a configured path ends in /.." do
        FileUtils.mkdir_p("#{@custom}/x")
        File.write("#{@custom}/x/nested.yml", "name: nested")
        File.write("#{@custom}/z.yml", "name: last")
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return("#{@custom}/x/..")

        capture_io { cli.start }

        expect(File).not_to exist(@custom)
        expect(File).to exist("#{@home}/old.yaml")
      end

      it "resolves .. according to the actual symlink target" do
        target = "#{@home}/nested"
        FileUtils.mkdir_p(target)
        File.symlink(target, "#{@custom}/link")
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return("#{@custom}/link/..")

        capture_io { cli.start }

        expect(File).not_to exist("#{@home}/old.yaml")
        expect(File).to be_directory(target)
        expect(File.read("#{@custom}/custom.yml")).to eq("name: custom")
        expect(File).to be_symlink("#{@custom}/link")
      end

      it "deletes projects in a path with invalid encoding" do
        directory = mkdir_with_invalid_encoding("#{@custom}-")
        File.rename(@custom, directory.b)
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return(directory)

        capture_io { cli.start }

        expect(directory.valid_encoding?).to be(false)
        expect(File).not_to exist(directory.b)
        expect(File).to exist("#{@home}/old.yaml")
      end

      it "only deletes projects in that directory" do
        File.write("#{@custom}/notes.txt", "keep me")
        out, = capture_io { cli.start }

        expect(out).to include(@custom)
        expect(out).not_to include(@xdg, @home)
        expect(File).not_to exist("#{@custom}/custom.yml")
        expect(File.read("#{@custom}/notes.txt")).to eq("keep me")
        expect(File).to exist("#{@xdg}/project.yml")
        expect(File).to exist("#{@home}/old.yaml")
      end
    end
  end

  describe "#list" do
    before do
      allow(Dir).to receive_messages(:[] => ["/path/to/project.yml"])
    end

    context "set --newline flag " do
      ARGV.replace(["list --newline"])

      it "force output to be one entry per line" do
        expect { capture_io { cli.start } }.to_not raise_error
      end
    end

    context "set --active flag " do
      ARGV.replace(["list", "--active"])

      it "is a valid option" do
        expect { capture_io { cli.start } }.to_not raise_error
      end

      it "counts sessions that tmux stores under another name" do
        ARGV.replace(["list", "--active"])
        expect(Tmuxinator::Config).to receive(:configs).
          with(active: true, stored_names: true, own_server: {}).and_return([])

        capture_io { cli.start }
      end
    end

    context "no arguments are given" do
      ARGV.replace(["list"])

      it "lists all projects " do
        expect { capture_io { cli.start } }.to_not raise_error
      end
    end
  end

  describe "listing projects by the name in their file" do
    around do |example|
      Dir.mktmpdir do |dir|
        @config_dir = dir
        example.run
      end
    end

    before do
      allow(Tmuxinator::Config).to receive_messages(
        directories: [@config_dir], xdg: @config_dir,
        active_sessions: ["a_b", "api", "plain"], server_version: 3.4
      )
      {
        "a.b" => "name: precious\n",
        "erb" => "<% raise 'ERB was rendered' %>\nname: api\n",
        "myapp" => "name: api\n",
        "plain" => "name: plain\n"
      }.each do |name, content|
        File.write(File.join(@config_dir, "#{name}.yml"), content)
      end
      expect(Tmuxinator::Project).not_to receive(:render_template)
    end

    it "lists as active what stop-all would stop" do
      out, = capture_io { cli.start(%w[list --active --newline]) }

      expect(out).to eq("tmuxinator projects:\nmyapp\nplain\n")
      expect(out.lines(chomp: true).drop(1)).
        to match_array(Tmuxinator::Project.active.map(&:first))
    end

    it "lists the others as not active" do
      out, = capture_io { cli.start(%w[list --no-active --newline]) }

      expect(out).to eq("tmuxinator projects:\na.b\nerb\n")
    end
  end

  describe "reporting projects skipped because of ERB" do
    let(:erb) { "<% raise 'ERB was rendered' %>\n" }
    let(:warning) do
      'Skipped without checking, as their files contain "<%" (ERB): ' \
        "api, blog\n"
    end

    around do |example|
      Dir.mktmpdir do |dir|
        @config_dir = dir
        example.run
      end
    end

    before do
      allow(Tmuxinator::Config).to receive_messages(
        directories: [@config_dir, @config_dir], xdg: @config_dir,
        active_sessions: ["running"]
      )
      %w[api blog default running].each do |name|
        File.write(File.join(@config_dir, "#{name}.yml"), erb)
      end
      expect(Tmuxinator::Project).not_to receive(:render_template)
    end

    it "names only skipped files when listing active projects" do
      unreadable = File.join(@config_dir, "unreadable.yml")
      File.write(unreadable, erb)
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with(unreadable).and_raise(Errno::EACCES)

      out, err = capture_io { cli.start(%w[list --active --newline]) }

      expect(err).to eq(warning)
      expect(out).to eq("tmuxinator projects:\nrunning\n")
    end

    it "names skipped files when stopping without confirmation" do
      file = File.join(@config_dir, "running.yml")
      expect(Tmuxinator::Config).to receive(:validate).
        with(name: "running", listed_file: file).and_return(project)
      allow(project).to receive(:kill).and_return("kill running")

      out, err = capture_io { cli.start(%w[stop-all -y]) }

      expect(err).to eq(warning)
      expect(out).to be_empty
    end

    it "prints no warning when listing all projects" do
      _out, err = capture_io { cli.start(%w[list --newline]) }

      expect(err).to be_empty
    end

    it "prints no warning when there are no files with ERB" do
      %w[api blog default running].each do |name|
        File.write(File.join(@config_dir, "#{name}.yml"), "name: #{name}\n")
      end

      _out, err = capture_io { cli.start(%w[list --active --newline]) }

      expect(err).to be_empty
    end
  end

  describe "#version" do
    before do
      ARGV.replace(["version"])
    end

    it "prints the current version" do
      out, _err = capture_io { cli.start }
      expect(out).to eq "tmuxinator #{Tmuxinator::VERSION}\n"
    end
  end

  describe "#doctor" do
    before do
      ARGV.replace(["doctor"])
    end

    it "checks requirements" do
      expect(Tmuxinator::Doctor).to receive(:installed?)
      expect(Tmuxinator::Doctor).to receive(:editor?)
      expect(Tmuxinator::Doctor).to receive(:shell?)
      capture_io { cli.start }
    end
  end

  describe "#find_project_file" do
    let(:name) { "foobar" }
    let(:path) { Tmuxinator::Config.default_project(name) }

    after(:each) do
      FileUtils.remove_file(path) if File.exist?(path)
    end

    context "when the project file does not already exist" do
      before do
        expect(File).not_to exist(path), "expected file at #{path} not to exist"
      end

      it "should generate a project file" do
        new_path = described_class.new.find_project_file(name, local: false)
        expect(new_path).to eq path
        expect(File).to exist new_path
      end
    end

    context "when the project file _does_ already exist" do
      let(:extra) { "  - extra: echo 'foobar'" }

      before do
        expect(File).not_to exist(path), "expected file at #{path} not to exist"
        expect(described_class.new.generate_project_file(name, path)).to eq path
        expect(File).to exist path

        File.open(path, "w") do |f|
          f.write(extra)
          f.flush
        end
        expect(File.read(path)).to match %r{#{extra}}
      end

      it "should _not_ generate a new project file" do
        new_path = described_class.new.find_project_file(name, local: false)
        expect(new_path).to eq path
        expect(File).to exist new_path
        expect(File.read(new_path)).to match %r{#{extra}}
      end
    end
  end

  describe "#generate_project_file" do
    let(:name) { "foobar-#{Time.now.to_i}" }

    it "should always generate a project file" do
      Dir.mktmpdir do |dir|
        path = "#{dir}/#{name}.yml"
        expect(File).not_to exist(path), "expected file at #{path} not to exist"
        new_path = described_class.new.generate_project_file(name, path)
        expect(new_path).to eq path
        expect(File).to exist new_path
      end
    end

    it "should generate a project file using the correct project file path" do
      # Not from a default.yml of whoever runs the specs
      allow(Tmuxinator::Config).to receive_messages(default?: false)
      file = StringIO.new
      allow(File).to receive(:open) { |&block| block.yield file }
      Dir.mktmpdir do |dir|
        path = "#{dir}/#{name}.yml"
        _ = described_class.new.generate_project_file(name, path)
        expect(file.string).to match %r{\A# #{path}$}
      end
    end
  end

  describe "project names that a shell or YAML reads as something else" do
    let(:directory) { Dir.mktmpdir }

    before do
      allow(Tmuxinator::Config).to receive_messages(
        directory: directory,
        default?: false
      )
    end

    after { FileUtils.remove_entry(directory) }

    [
      "web (dev", "[x]", "{x}", "a: b", "a #b", "- a", "*a", "&a", "!a", "@a",
      "'a", "\"a", "~", "null", "0x1A", "2020-01-01", ":a", "a<%= 1 %>",
      "<% x", "a ", " a", "x;y", "|", ">", "%a", "`a`", "false", "False",
      "[]", "{}", "[a]", "[1, 2]", "<% x %>", "a\nb", "a\r\nb: [", "a\rb",
      "a\u007Fb", "a\u0085b", "a\u009Fb", "a\u2028b", "a\u2029b", "a\uFFFEb"
    ].each do |name|
      it "creates a project named #{name.inspect}" do
        allow(Kernel).to receive(:system).and_return(true)
        # macOS rejects U+FFFE in file names. Keep it in the project name.
        filename = name.tr("\uFFFE", "_")
        path = "#{directory}/#{filename}.yml"

        described_class.new.generate_project_file(name, path)

        expect(Tmuxinator::Project.load(path).yaml["name"]).to eq(name)
      end
    end

    ["sample", "my project", "web (dev)", "a-b_c.d", "a<b", "caf\u00e9",
     "it's", "a#b", "123", "1.5", "true"].each do |name|
      it "writes #{name} without quotes" do
        path = "#{directory}/p.yml"

        described_class.new.generate_project_file(name, path)

        expect(File.read(path, encoding: "UTF-8")).
          to include("\nname: #{name}\n")
      end
    end

    # In a C locale, arguments are not marked as UTF-8
    ["caf\u00e9: x", "a: \u00e9"].each do |name|
      it "creates a project named #{name} from an argument of bytes" do
        path = "#{directory}/#{name}.yml".b

        described_class.new.generate_project_file(name.b, path)

        expect(Tmuxinator::Project.load(path).yaml["name"]).to eq(name)
      end
    end

    # Arguments are marked with the locale's encoding, which need not be UTF-8
    [
      "caf\xE9".b.force_encoding("ISO-8859-1"),
      "a\xA1E".b.force_encoding("Big5-HKSCS"),
      "a\x81\x91".b.force_encoding("Shift_JIS")
    ].each do |name|
      it "writes the #{name.encoding} bytes #{name.b.inspect} as they are" do
        path = "#{directory}/p.yml"

        described_class.new.generate_project_file(name, path)
        content = File.binread(path)

        expect(content).to include("\nname: ".b + name.b + "\n".b)
      end

      it "keeps the #{name.encoding} bytes #{name.b.inspect} in the comment" do
        path = "#{directory}/#{name.b}\x01\r\n\x1B\x7F\t<%".b
        path.force_encoding(name.encoding)

        expect(Tmuxinator::Util.yaml_comment(path).b).
          to eq("#{directory}/".b + name.b + "     \t< %".b)
      end
    end

    it "replaces U+FFFE in a path comment with a space" do
      expect(Tmuxinator::Util.yaml_comment("a\uFFFEb.yml")).to eq("a b.yml")
    end

    it "keeps the path of the file from being read as ERB or YAML" do
      name = "a<%= raise %>\nb: ["
      path = "#{directory}/#{name}.yml"

      described_class.new.generate_project_file(name, path)

      expect(File.foreach(path).first).
        to eq("# #{directory}/a< %= raise %> b: [.yml\n")
    end

    describe "opening the editor" do
      let(:editor) { "#{directory}/editor" }
      let(:received) { "#{directory}/received" }

      around do |example|
        previous = ENV["EDITOR"]
        example.run
      ensure
        ENV["EDITOR"] = previous
      end

      before do
        File.write(editor, "#!/bin/sh\nprintf '%s\\0' \"$@\" >>'#{received}'\n")
        File.chmod(0o755, editor)
        ENV["EDITOR"] = "./editor -x"
        allow(Kernel).to receive(:system).and_call_original
      end

      # Bytes that are not UTF-8, and a two-byte character of Shift_JIS whose
      # second byte a shell escape would separate from the first
      ["web (dev; $HOME '\"", "d\xFF", "a\x81\x91"].each do |name|
        it "passes #{name.b.inspect} as one argument, byte for byte" do
          path = "#{directory}/#{name}.yml".b
          allow(File).to receive(:exist?).and_return(true)
          allow(Tmuxinator::Config).to receive_messages(default_project: path,
                                                        project: path,
                                                        exist?: true)
          allow(FileUtils).to receive(:copy_file)
          cli = described_class.new([], {}, {})
          allow(cli).to receive_messages(yes?: true)

          Dir.chdir(directory) do
            cli.new_project(name)
            cli.edit(name)
            cli.copy(name, "copy")
          end

          expect(File.binread(received)).to eq(("-x\0".b + path + "\0".b) * 3)
        end
      end
    end
  end

  describe "#create_project", :in_tmpdir do
    before do
      allow(Tmuxinator::Config).to receive_messages(directory: path)
    end

    let(:name) { "sample" }
    let(:custom_name) { nil }
    let(:cli_options) { {} }
    let(:path) { File.expand_path("../../fixtures", __dir__) }

    shared_examples_for :a_proper_project do
      it "should create a valid project" do
        expect(subject).to be_a Tmuxinator::Project
        expect(subject.name).to eq name
      end
    end

    context "when creating a traditional named project" do
      let(:params) do
        {
          name: name,
          custom_name: custom_name
        }
      end
      subject { described_class.new.create_project(params) }

      it_should_behave_like :a_proper_project
    end

    context "attach option" do
      describe "detach" do
        it "sets force_detach to false when no attach argument is provided" do
          project = described_class.new.create_project(name: name)
          expect(project.force_detach).to eq(false)
        end

        it "sets force_detach to true when 'attach: false' is provided" do
          project = described_class.new.create_project(attach: false,
                                                       name: name)
          expect(project.force_detach).to eq(true)
        end

        it "sets force_detach to false when 'attach: true' is provided" do
          project = described_class.new.create_project(attach: true,
                                                       name: name)
          expect(project.force_detach).to eq(false)
        end
      end

      describe "attach" do
        it "sets force_attach to false when no attach argument is provided" do
          project = described_class.new.create_project(name: name)
          expect(project.force_attach).to eq(false)
        end

        it "sets force_attach to true when 'attach: true' is provided" do
          project = described_class.new.create_project(attach: true,
                                                       name: name)
          expect(project.force_attach).to eq(true)
        end

        it "sets force_attach to false when 'attach: false' is provided" do
          project = described_class.new.create_project(attach: false,
                                                       name: name)
          expect(project.force_attach).to eq(false)
        end
      end
    end
  end

  context "exit status" do
    before do
      ARGV.replace(["non-existent-command"])
    end

    it "returns a non-zero status when an error occurs" do
      expect { capture_io { cli.start } }.to raise_error(SystemExit) do |e|
        expect(e.status).to eq 1
      end
    end
  end
end
