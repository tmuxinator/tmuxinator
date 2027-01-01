# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"

describe Tmuxinator::Config, :in_tmpdir do
  let(:fixtures_dir) { File.expand_path("../../fixtures", __dir__) }
  let(:xdg_config_dir) { "#{fixtures_dir}/xdg-tmuxinator" }
  let(:home_config_dir) { "#{fixtures_dir}/dot-tmuxinator" }

  describe "#directory" do
    context "environment variable $TMUXINATOR_CONFIG non-blank" do
      it "is $TMUXINATOR_CONFIG" do
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return "expected"
        allow(File).to receive(:directory?).and_return true
        expect(described_class.directory).to eq "expected"
      end
    end

    context "only ~/.tmuxinator exists" do
      it "is ~/.tmuxinator" do
        allow(described_class).to receive(:environment?).and_return false
        allow(described_class).to receive(:xdg?).and_return false
        allow(described_class).to receive(:home?).and_return true

        expect(described_class.directory).to eq described_class.home
      end
    end

    context "only $XDG_CONFIG_HOME/tmuxinator exists" do
      it "is #xdg" do
        allow(described_class).to receive(:environment?).and_return false
        allow(described_class).to receive(:xdg?).and_return true
        allow(described_class).to receive(:home?).and_return false

        expect(described_class.directory).to eq described_class.xdg
      end
    end

    context "both $XDG_CONFIG_HOME/tmuxinator and ~/.tmuxinator exist" do
      it "is #xdg" do
        allow(described_class).to receive(:environment?).and_return false
        allow(described_class).to receive(:xdg?).and_return true
        allow(described_class).to receive(:home?).and_return true

        expect(described_class.directory).to eq described_class.xdg
      end
    end

    context "defaulting to xdg with parent directory(s) that do not exist" do
      it "creates parent directories if required" do
        allow(described_class).to receive(:environment?).and_return false
        allow(described_class).to receive(:xdg?).and_return false
        allow(described_class).to receive(:home?).and_return false

        Dir.mktmpdir do |dir|
          config_parent = "#{dir}/non_existent_parent/s"
          allow(ENV).to receive(:fetch).with("XDG_CONFIG_HOME", "~/.config").
            and_return config_parent
          expect(described_class.directory).
            to eq "#{config_parent}/tmuxinator"
          expect(File.directory?("#{config_parent}/tmuxinator")).to be true
        end
      end
    end
  end

  describe "#environment" do
    context "environment variable $TMUXINATOR_CONFIG is not empty" do
      it "is $TMUXINATOR_CONFIG" do
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return "expected"
        allow(File).to receive(:directory?).and_return true
        expect(described_class.environment).to eq "expected"
      end
    end

    context "environment variable $TMUXINATOR_CONFIG is nil" do
      it "is an empty string" do
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return nil
        # allow(XDG).to receive(:[]).with("CONFIG").and_return nil
        allow(File).to receive(:directory?).and_return true
        expect(described_class.environment).to eq ""
      end
    end

    context "environment variable $TMUXINATOR_CONFIG is set and empty" do
      it "is an empty string" do
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").and_return ""
        expect(described_class.environment).to eq ""
      end
    end

    context "environment variable $TMUXINATOR_CONFIG starts with ~" do
      it "expands the ~ instead of using a literal ~ directory" do
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return "~/expected"
        allow(File).to receive(:directory?).and_return true
        expect(described_class.environment).
          to eq File.expand_path("~/expected")
      end
    end
  end

  describe "#directories" do
    context "without TMUXINATOR_CONFIG environment" do
      before do
        allow(described_class).to receive(:environment?).and_return false
      end

      it "is empty if no configuration directories exist" do
        allow(File).to receive(:directory?).and_return false
        expect(described_class.directories).to eq []
      end

      it "contains #xdg before #home" do
        allow(described_class).to receive(:xdg).and_return "XDG"
        allow(described_class).to receive(:home).and_return "HOME"
        allow(File).to receive(:directory?).and_return true

        expect(described_class.directories).to eq \
          ["XDG", "HOME"]
      end
    end

    context "with TMUXINATOR_CONFIG environment" do
      before do
        allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
          and_return "TMUXINATOR_CONFIG"
      end
      it "is only [$TMUXINATOR_CONFIG] if set" do
        allow(File).to receive(:directory?).and_return true

        expect(described_class.directories).to eq ["TMUXINATOR_CONFIG"]
      end
    end
  end

  describe "#home" do
    it "is ~/.tmuxinator" do
      expect(described_class.home).to eq "#{ENV['HOME']}/.tmuxinator"
    end
  end

  describe "#xdg" do
    ["", "relative/config"].each do |value|
      it "ignores $XDG_CONFIG_HOME set to #{value.inspect}" do
        allow(ENV).to receive(:fetch).with("XDG_CONFIG_HOME", "~/.config").
          and_return value

        expect(described_class.xdg).
          to eq File.expand_path("~/.config/tmuxinator")
      end
    end

    it "is $XDG_CONFIG_HOME/tmuxinator" do
      expect(described_class.xdg).to eq File.expand_path("~/.config/tmuxinator")
    end
  end

  describe "#sample" do
    it "gets the path of the sample project" do
      expect(described_class.sample).to include("sample.yml")
    end
  end

  describe "#default" do
    it "gets the path of the default config" do
      expect(described_class.default).to include("default.yml")
    end
  end

  describe "#default_or_sample" do
    context "with default? true" do
      before do
        allow(described_class).to receive(:default?).and_return true
        allow(described_class).to receive(:default).and_return("default_path")
      end

      it "gets the default config when it exists" do
        expect(described_class.default_or_sample).to eq "default_path"
      end
    end

    context "with default? false" do
      before do
        allow(described_class).to receive(:default?)
        allow(described_class).to receive(:sample).and_return("sample_path")
      end

      it "falls back to the sample config when the default is missing" do
        expect(described_class.default_or_sample).to eq "sample_path"
      end
    end
  end

  describe "#version" do
    subject { described_class.version }

    before do
      expect(Tmuxinator::Doctor).to receive(:installed?).and_return(true)
      allow_any_instance_of(Kernel).to receive(:`).
        with(/tmux\s-V/).
        and_return("tmux #{version}")
    end

    version_mapping = {
      "0.8" => 0.8,
      "1.0" => 1.0,
      "1.9" => 1.9,
      "1.9a" => 1.9,
      "2.4" => 2.4,
      "2.9a" => 2.9,
      "3.0-rc5" => 3.0,
      "next-3.1" => 3.1,
      "master" => Float::INFINITY,
      # Failsafes
      "foobar" => 0.0,
      "-123-" => 123.0,
      "5935" => 5935.0,
      "" => 0.0,
      "!@#^%" => 0.0,
      "2.9ä" => 2.9,
      "v3.5" => 3.5,
      "v3.6" => 3.6,
      "v3.6a" => 3.6,
      "v3.6b" => 3.6,
      "v3.7" => 3.7,
      "v3.7a" => 3.7,
      "v3.7b" => 3.7,
      "v3.7c" => 3.7,
      "v3.8" => 3.8,
      "v3.8a" => 3.8,
      "v3.12.0" => 3.12,
      "v3.12.5" => 3.12
    }.freeze

    version_mapping.each do |string_version, parsed_numeric_version|
      context "when reported version is '#{string_version}'" do
        let(:version) { string_version }
        it { is_expected.to eq parsed_numeric_version }
      end
    end
  end

  describe "#default_path_option" do
    context ">= 1.8" do
      before do
        allow(described_class).to receive(:version).and_return(1.8)
      end

      it "returns -c" do
        expect(described_class.default_path_option).to eq "-c"
      end
    end

    context "< 1.8" do
      before do
        allow(described_class).to receive(:version).and_return(1.7)
      end

      it "returns default-path" do
        expect(described_class.default_path_option).to eq "default-path"
      end
    end
  end

  describe "#default?" do
    let(:directory) { described_class.directory }
    let(:local_yml_default) { described_class::LOCAL_DEFAULTS[0] }
    let(:local_yaml_default) { described_class::LOCAL_DEFAULTS[1] }
    let(:proj_default) { described_class.default }

    context "when the file exists" do
      before do
        allow(File).to receive(:exist?).with(local_yml_default) { false }
        allow(File).to receive(:exist?).with(local_yaml_default) { false }
        allow(File).to receive(:exist?).with(proj_default) { true }
      end

      it "returns true" do
        expect(described_class.default?).to be_truthy
      end
    end

    context "when the file doesn't exist" do
      before do
        allow(File).to receive(:exist?).with(local_yml_default) { false }
        allow(File).to receive(:exist?).with(local_yaml_default) { false }
        allow(File).to receive(:exist?).with(proj_default) { false }
      end

      it "returns true" do
        expect(described_class.default?).to be_falsey
      end
    end

    context "when there is only a local project file" do
      before do
        allow(File).to receive(:exist?).with(local_yml_default) { true }
        allow(File).to receive(:exist?).with(proj_default) { false }
      end

      it "returns false" do
        expect(described_class.default?).to be_falsey
      end
    end
  end

  describe "#configs" do
    before do
      allow(described_class).to receive_messages(xdg: xdg_config_dir)
      allow(described_class).to receive_messages(home: home_config_dir)
    end

    it "gets a sorted list of all projects" do
      allow(described_class).to receive(:environment?).and_return false

      expect(described_class.configs).
        to eq ["both", "both", "dup/local-dup", "home", "local-dup", "xdg"]
    end

    it "gets a sorted list of all active projects" do
      allow(described_class).to receive(:environment?).and_return false
      allow(described_class).
        to receive(:active_sessions).
        and_return ["both", "home"]

      expect(described_class.configs(active: true)).
        to eq ["both", "home"]
    end

    it "gets a sorted list excluding active projects" do
      allow(described_class).to receive(:environment?).and_return false
      allow(described_class).
        to receive(:active_sessions).
        and_return ["both", "home"]

      expect(described_class.configs(active: false)).
        to eq ["dup/local-dup", "local-dup", "xdg"]
    end

    it "does not ask another server without a project that uses one" do
      allow(described_class).to receive_messages(active_sessions: ["both"])
      expect(described_class).not_to receive(:server_sessions)

      described_class.configs(active: true)
    end

    context "when tmux stores a session under another name" do
      let(:configs) { ["$a", "a$b", "a.b:c", "plain", "a\\b"] }

      before do
        allow(described_class).to receive_messages(
          config_file_basenames: configs,
          active_sessions: ["_a", "a\\\\$b", "a_b_c", "a\\\\b"],
          version: 3.4
        )
      end

      it "counts those projects as active when asked to" do
        expect(described_class.configs(active: true, stored_names: true)).
          to eq(configs - ["plain"])
        expect(described_class.configs(active: false, stored_names: true)).
          to eq(["plain"])
      end

      it "matches names as written otherwise, as stop-all needs" do
        expect(described_class).not_to receive(:version)

        expect(described_class.configs(active: true)).to eq([])
        expect(described_class.configs(active: false)).to eq(configs)
      end
    end

    it "passes over a file name that is not valid text" do
      allow(described_class).to receive_messages(
        config_file_basenames: ["a.b", "bad\xff.name"],
        active_sessions: ["a_b"]
      )

      expect(described_class.configs(active: true, stored_names: true)).
        to eq(["a.b"])
    end

    # Each session is left to at most one project
    {
      "a project named as the session" =>
        [["a.b", "a_b"], ["a_b"], ["a_b"]],
      "a project named as a session with \"$\" as stored" =>
        [["a$b", "a\\$b"], ["a\\$b"], ["a\\$b"]],
      "neither of two projects stored alike" =>
        [["a.b", "a:b"], ["a_b"], []],
      "neither of them when one also has its own" =>
        [["a.b", "a:b"], ["a.b", "a_b"], ["a.b"]],
      "a project listed in two directories" =>
        [["a.b", "a.b"], ["a_b"], ["a.b"]],
    }.each do |case_name, (names, sessions, active)|
      it "gives a session to #{case_name}" do
        allow(described_class).to receive_messages(
          config_file_basenames: names,
          active_sessions: sessions,
          version: 3.3
        )

        expect(described_class.configs(active: true, stored_names: true)).
          to eq(active)
      end
    end

    it "does not ask for the tmux version for ordinary names" do
      allow(described_class).to receive_messages(
        config_file_basenames: ["a.b", "other"],
        active_sessions: ["a_b"]
      )
      expect(described_class).not_to receive(:version)

      expect(described_class.configs(active: true, stored_names: true)).
        to eq(["a.b"])
    end

    it "lists only projects in $TMUXINATOR_CONFIG when set" do
      allow(ENV).to receive(:[]).with("TMUXINATOR_CONFIG").
        and_return "#{fixtures_dir}/TMUXINATOR_CONFIG"
      expect(described_class.configs).to eq ["TMUXINATOR_CONFIG"]
    end
  end

  describe "#project_files" do
    it "finds projects in a path with invalid encoding" do
      Dir.mktmpdir do |dir|
        directory = mkdir_with_invalid_encoding("#{dir}/config-", "[1]")
        path = "#{directory}/project.yml"
        File.write(path.b, "name: project")
        allow(described_class).to receive_messages(
          environment?: true, environment: directory
        )

        expect(directory.valid_encoding?).to be(false)
        expect(described_class.config_file_basenames).to eq(["project"])
        expect(described_class.global_project("project").b).to eq(path.b)
      end
    end

    it "finds non-ASCII projects under a literal path in the C locale" do
      Dir.mktmpdir do |dir|
        directory = "#{dir}/конфиг[1]"
        name = "проект"
        path = "#{directory}/#{name}.yml"
        FileUtils.mkdir_p(directory)
        File.write(path, "name: project")
        lib = File.expand_path("../../../lib", __dir__)
        script = <<~RUBY
          puts Tmuxinator::Config.config_file_basenames
          puts Tmuxinator::Config.global_project(ARGV.fetch(0))
        RUBY
        output, errors, status = Open3.capture3(
          { "LC_ALL" => "C", "TMUXINATOR_CONFIG" => directory },
          RbConfig.ruby, "-I", lib, "-rtmuxinator", "-e", script, name
        )

        expect(status.success?).to be(true), errors
        expect(output.b).to eq("#{name}\n#{path}\n".b)
      end
    end
  end

  describe "#active_sessions" do
    def sessions_with_error(message)
      allow(Tmuxinator::Util).to receive(:run_to_files).
        and_return(["", "#{message}\n", nil])
      described_class.active_sessions
    end

    [
      "no server running on /tmp/tmux-1000/default",
      "error connecting to /tmp/tmux-1000/default (No such file or directory)",
    ].each do |message|
      it "quietly returns no sessions for '#{message}'" do
        expect { expect(sessions_with_error(message)).to eq([]) }.
          not_to output.to_stderr_from_any_process
      end
    end

    it "still reports other connection errors" do
      message = "error connecting to /tmp/tmux-1000/default (Permission denied)"
      expect { sessions_with_error(message) }.
        to output("#{message}\n").to_stderr_from_any_process
    end
  end

  describe "#server_sessions" do
    it "gives the server's process ID and sessions" do
      allow(Tmuxinator::Util).to receive(:run_to_files).
        with("tmux -L a list-sessions -F '\#{pid} #S'").
        and_return(["12 web\n12  a b \n", "", nil])

      expect(described_class.server_sessions("tmux -L a")).
        to eq(["12", ["web", " a b "]])
    end

    it "warns and names the server when it is too old for the client" do
      allow(Tmuxinator::Util).to receive(:run_to_files).
        and_return(["", "server version is too old for client\n", nil])
      message = format(Tmuxinator::Util::OLD_SERVER_MSG, "tmux -L a")

      expect do
        expect(described_class.server_sessions("tmux -L a")).to eq([nil, []])
      end.to output("#{message}\n").to_stderr
    end

    it "gives no ID without a server" do
      allow(Tmuxinator::Util).to receive(:run_to_files).
        and_return(["", "no server running on /tmp/tmux-1000/a", nil])

      expect do
        expect(described_class.server_sessions("tmux -L a")).to eq([nil, []])
      end.not_to output.to_stderr_from_any_process
    end
  end

  describe "#exist?" do
    before do
      allow(File).to receive_messages(exist?: true, directory?: false)
      allow(described_class).to receive_messages(project: "")
    end

    it "checks if the given project exists" do
      expect(described_class.exist?(name: "test")).to be_truthy
    end

    it "is false when the project path is a directory" do
      allow(File).to receive(:directory?).and_return(true)
      allow(described_class).to receive(:project_files).and_call_original
      expect(described_class).not_to receive(:project_files).with("")

      expect(described_class.exist?(name: "test")).to be_falsey
    end
  end

  describe "#global_project" do
    let(:directory) { described_class.directory }
    let(:base) { "#{directory}/sample.yml" }
    let(:first_dup) { "#{home_config_dir}/dup/local-dup.yml" }
    let(:yaml) { "#{directory}/yaml.yaml" }

    before do
      allow(described_class).to receive(:environment?).and_return false
      allow(described_class).to receive(:xdg).and_return fixtures_dir
      allow(described_class).to receive(:home).and_return fixtures_dir
    end

    context "with project yml" do
      it "gets the project as path to the yml file" do
        expect(described_class.global_project("sample")).to eq base
      end
    end

    context "with project yaml" do
      it "gets the project as path to the yaml file" do
        expect(Tmuxinator::Config.global_project("yaml")).to eq yaml
      end
    end

    context "without project yml" do
      it "gets the project as path to the yml file" do
        expect(described_class.global_project("new-project")).to be_nil
      end
    end

    context "with duplicate project files" do
      it "is the first .yml file found when both are nested" do
        expect(described_class.global_project("local-dup")).to eq first_dup
      end

      it "finds both files by their names when one is at the top level" do
        allow(described_class).to receive(:xdg).and_return(home_config_dir)
        expect(described_class.global_project("local-dup")).
          to eq "#{home_config_dir}/local-dup.yml"
        expect(described_class.global_project("dup/local-dup")).to eq first_dup
      end
    end

    context "with a directory named like a project file" do
      around do |example|
        Dir.mktmpdir do |dir|
          FileUtils.mkdir_p("#{dir}/dir.yml")
          FileUtils.mkdir_p("#{dir}/nested/dir.yaml")
          @dir = dir
          example.run
        end
      end

      before do
        allow(described_class).to receive_messages(
          environment?: true, environment: @dir, xdg: @dir, home: @dir
        )
      end

      it "is not taken for a project" do
        expect(described_class.global_project("dir")).to be_nil
      end

      it "is not listed among the configs" do
        expect(described_class.configs).to eq([])
      end

      it "is not an existing project" do
        expect(described_class.exist?(name: "dir")).to be false
      end
    end
  end

  describe "project files in several folders" do
    around do |example|
      Dir.mktmpdir do |dir|
        @xdg = "#{dir}/xdg"
        @home = "#{dir}/home"
        FileUtils.mkdir_p(["#{@xdg}/sub", "#{@home}/sub"])
        FileUtils.touch(["#{@xdg}/api.yaml", "#{@xdg}/sub/web.yaml",
                         "#{@home}/old.yml", "#{@home}/sub/old.yml"])
        example.run
      end
    end

    before do
      allow(described_class).to receive_messages(
        environment?: false, environment: "", xdg: @xdg, home: @home
      )
    end

    it "lists .yaml files too" do
      expect(described_class.configs).
        to eq(["api", "old", "sub/old", "sub/web"])
    end

    it "accepts a short name when there is no exact match" do
      expect(described_class.project("web")).to eq "#{@xdg}/sub/web.yaml"
    end

    it "prefers an exact name to a short name in an earlier folder" do
      FileUtils.touch("#{@home}/web.yml")
      expect(described_class.project("web")).to eq "#{@home}/web.yml"
    end

    context "with TMUXINATOR_CONFIG set" do
      let(:custom) { "#{File.dirname(@xdg)}/custom" }

      before do
        FileUtils.mkdir_p("#{custom}/team")
        allow(described_class).to receive_messages(
          environment?: true, environment: custom
        )
      end

      it "prefers a listed project's short name to an unlisted exact name" do
        FileUtils.touch(["#{custom}/team/web.yml", "#{@xdg}/web.yml"])
        expect(described_class.configs).to eq(["team/web"])
        expect(described_class.project("web")).to eq "#{custom}/team/web.yml"
        expect(described_class.project("web", exact: true)).
          to eq "#{custom}/web.yml"
      end

      it "still prefers exact names within the remaining folders" do
        FileUtils.touch("#{@home}/web.yml")
        expect(described_class.project("web")).to eq "#{@home}/web.yml"
      end
    end

    it "finds every listed project by its name" do
      files = described_class.configs.map do |name|
        described_class.project(name)
      end

      expect(files).to eq(["#{@xdg}/api.yaml", "#{@home}/old.yml",
                           "#{@home}/sub/old.yml", "#{@xdg}/sub/web.yaml"])
    end
  end

  describe "#local?" do
    it "checks if the given project exists" do
      path = described_class::LOCAL_DEFAULTS[0]
      expect(File).to receive(:exist?).with(path) { true }
      expect(described_class.local?).to be_truthy
    end
  end

  describe "#local_project" do
    let(:default) { described_class::LOCAL_DEFAULTS[0] }

    context "with a project yml" do
      it "gets the project as path to the yml file" do
        expect(File).to receive(:exist?).with(default) { true }
        expect(described_class.local_project).to eq default
      end
    end

    context "without project yml" do
      it "gets the project as path to the yml file" do
        expect(described_class.local_project).to be_nil
      end
    end
  end

  describe "#project_paths" do
    around do |example|
      Dir.mktmpdir do |dir|
        @xdg = "#{dir}/xdg"
        @home = "#{dir}/home"
        example.run
      end
    end

    it "gives the file that project gives for every listed name" do
      allow(described_class).to receive_messages(xdg: @xdg, home: @home)
      FileUtils.mkdir_p(["#{@xdg}/sub", "#{@home}/sub"])
      FileUtils.touch(["#{@xdg}/api.yaml", "#{@xdg}/api.yml",
                       "#{@xdg}/sub/web.yml", "#{@home}/web.yml",
                       "#{@home}/api.yml", "#{@home}/sub/web.yml",
                       "#{@home}/only.yaml"])

      paths = described_class.project_paths

      expect(paths.keys).
        to match_array(described_class.config_file_basenames.uniq)
      paths.each do |name, path|
        expect(path).to eq(described_class.project(name))
        expect(path).to eq(described_class.project(name, exact: true))
      end
    end
  end

  describe "#project" do
    let(:directory) { described_class.directory }
    let(:default) { described_class::LOCAL_DEFAULTS[0] }

    context "with an non-local project yml" do
      before do
        allow(described_class).to receive_messages(directory: fixtures_dir,
                                                   global_project: nil)
      end

      it "gets the project as path to the yml file" do
        expect(described_class.project("sample")).
          to eq "#{directory}/sample.yml"
      end
    end

    context "with a local project, but no global project" do
      it "does not return the local project for the name" do
        allow(File).to receive(:exist?).and_call_original
        allow(File).to receive(:exist?).with(default) { true }
        expect(described_class.project("new-project")).
          to eq "#{directory}/new-project.yml"
        expect(described_class.exist?(name: "new-project")).to be false
      end
    end

    context "without project yml" do
      let(:expected) { "#{directory}/new-project.yml" }
      it "gets the project as path to the yml file" do
        expect(described_class.project("new-project")).to eq expected
      end
    end
  end

  describe "#validate" do
    let(:local_yml_default) { described_class::LOCAL_DEFAULTS[0] }
    let(:local_yaml_default) { described_class::LOCAL_DEFAULTS[1] }

    context "when a project config file is provided" do
      it "should raise if the project config file can't be found" do
        project_config = "dont-exist.yml"
        regex = /Project config \(#{project_config}\) doesn't exist\./
        expect do
          described_class.validate(project_config: project_config)
        end.to raise_error RuntimeError, regex
      end

      it "should load and validate the project" do
        project_config = File.join(fixtures_dir, "sample.yml")
        expect(described_class.validate(project_config: project_config)).to \
          be_a Tmuxinator::Project
      end

      it "should take precedence over a named project" do
        allow(described_class).to receive_messages(directory: fixtures_dir)
        project_config = File.join(fixtures_dir, "sample_number_as_name.yml")
        project = described_class.validate(name: "sample",
                                           project_config: project_config)
        expect(project.name).to eq("222")
      end

      it "should take precedence over a local project" do
        expect(described_class).not_to receive(:local?)
        project_config = File.join(fixtures_dir, "sample_number_as_name.yml")
        project = described_class.validate(project_config: project_config)
        expect(project.name).to eq("222")
      end
    end

    context "when a project name is provided" do
      it "should raise if the project file can't be found" do
        allow(described_class).to receive_messages(exist?: false)
        expect do
          described_class.validate(name: "sample")
        end.to raise_error RuntimeError, %r{Project.+doesn't.exist}
      end

      it "should load and validate the project" do
        expect(described_class).to receive_messages(directory: fixtures_dir)
        expect(described_class.validate(name: "sample")).to \
          be_a Tmuxinator::Project
      end
    end

    context "when no project name is provided" do
      it "should raise if the local project file doesn't exist" do
        expect(File).to receive(:exist?).with(local_yml_default) { false }
        expect(File).to receive(:exist?).with(local_yaml_default) { false }
        expect do
          described_class.validate
        end.to raise_error RuntimeError, %r{Project.+doesn't.exist}
      end

      context "and tmuxinator.yml exists" do
        it "should load and validate the local project" do
          content = File.read(File.join(fixtures_dir, "sample.yml"))

          expect(File).to receive(:exist?).
            with(local_yml_default).
            at_least(:once) { true }
          expect(File).to receive(:binread).
            with(local_yml_default).
            and_return(content)
          expect(described_class.validate).to be_a Tmuxinator::Project
        end
      end

      context "and tmuxinator.yaml exists" do
        it "should load and validate the local project" do
          content = File.read(File.join(fixtures_dir, "sample.yml"))

          expect(File).to receive(:exist?).
            with(local_yml_default).
            at_least(:once) { false }
          expect(File).to receive(:exist?).
            with(local_yaml_default).
            at_least(:once) { true }
          expect(File).to receive(:binread).
            with(local_yaml_default).
            and_return(content)
          expect(described_class.validate).to be_a Tmuxinator::Project
        end
      end
    end
  end
end
