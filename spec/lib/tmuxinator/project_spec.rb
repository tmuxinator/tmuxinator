# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

describe Tmuxinator::Project do
  let(:project) { FactoryBot.build(:project) }
  let(:project_with_custom_name) do
    FactoryBot.build(:project_with_custom_name)
  end
  let(:project_with_number_as_name) do
    FactoryBot.build(:project_with_number_as_name)
  end
  let(:project_with_emoji_as_name) do
    FactoryBot.build(:project_with_emoji_as_name)
  end
  let(:project_with_literals_as_window_name) do
    FactoryBot.build(:project_with_literals_as_window_name)
  end
  let(:project_with_deprecations) do
    FactoryBot.build(:project_with_deprecations)
  end
  let(:project_with_force_attach) do
    FactoryBot.build(:project_with_force_attach)
  end
  let(:project_with_force_detach) do
    FactoryBot.build(:project_with_force_detach)
  end

  let(:wemux_project) { FactoryBot.build(:wemux_project) }
  let(:noname_project) { FactoryBot.build(:noname_project) }
  let(:noroot_project) { FactoryBot.build(:noroot_project) }
  let(:nameless_window_project) do
    FactoryBot.build(:nameless_window_project)
  end

  let(:project_with_alias) do
    FactoryBot.build(:project_with_alias)
  end

  let(:project_with_append) do
    FactoryBot.build(:project_with_append)
  end

  it "should include Hooks" do
    expect(project).to be_kind_of(Tmuxinator::Hooks::Project)
  end

  describe "#initialize" do
    context "valid yaml" do
      it "creates an instance" do
        expect(project).to be_a(Tmuxinator::Project)
      end

      it "validates append outside a current session" do
        stub_const("ENV", ENV.to_h.except("TMUX"))
        Tmuxinator::Project.any_instance.stub(tmux_has_session?: false)
        expect { project_with_append }.to(
          raise_error(
            RuntimeError,
            "Cannot append to a session that does not exist"
          )
        )
      end

      it "validates append within a current session" do
        Tmuxinator::Project.any_instance.stub(tmux_has_session?: true)
        expect { project_with_append }.to_not raise_error
      end
    end
  end

  describe "#validate!" do
    it "treats a null environment as unset" do
      project.yaml["environment"] = nil

      expect(project.validate!).to eq(project)
      expect(project).not_to be_environment
    end

    it "accepts an environment that is not a mapping" do
      project.yaml["environment"] = ["PROJECT=/home/me/dev/ensemble"]

      expect(project.validate!).to eq(project)
    end
  end

  describe "#kill" do
    it "stops a project with an invalid window command" do
      project = described_class.new(
        "name" => "sample", "windows" => [{ "w" => [{ "echo a" => "b" }] }]
      )
      allow(project).to receive_messages(tmux_has_session?: true)

      expect(project.validate!.kill).to include("kill-session")
    end
  end

  describe "#render" do
    # Rendering asks for the tmux version, and tmux need not be installed
    before { allow(Tmuxinator::Config).to receive_messages(version: 3.8) }

    it "renders the tmux config" do
      expect(project.render).to_not be_empty
    end

    { "string" => "MODE=dev", "list" => ["MODE=dev"] }.each do |type, value|
      it "rejects an environment given as a #{type}" do
        project.yaml["environment"] = value

        expect(project).not_to be_environment
        expect { project.render }.
          to raise_error("Your project file's 'environment' must be a mapping.")
      end
    end

    it "renders focused pane selection for a window" do
      project.yaml["windows"][0]["editor"]["focused_pane"] = 2

      expect(project.render).to include("select-pane -t sample:0.2")
    end

    it "renders startup pane selection when configured" do
      project.yaml["startup_pane"] = 3

      expect(project.render).to include("select-pane -t sample:0.3")
    end

    it "preserves first-pane startup selection when startup_pane is omitted" do
      project.yaml["startup_window"] = "editor"
      project.yaml["windows"][0]["editor"]["focused_pane"] = "guard"
      project.yaml["windows"][0]["editor"]["panes"] = [
        { "editor" => "vim" },
        { "guard" => "bundle exec guard" }
      ]

      expect(project.render).to include("select-pane -t sample:0.1")
      expect(project.render).to include("select-pane -t sample:editor.0")
    end

    context "wemux" do
      it "renders the wemux config" do
        expect(wemux_project.render).to_not be_empty
      end

      it "sets default-path before tmux 1.8" do
        allow(wemux_project).to receive(:tmux_version).and_return(1.7)

        expect(wemux_project.render).
          to include("wemux set-option -t wemux default-path ")
      end

      it "skips the default path setting on tmux 1.8" do
        allow(wemux_project).to receive(:tmux_version).and_return(1.8)

        expect(wemux_project.render).
          to_not include("wemux set-option -t wemux -c")
      end

      it "warns in the script when the session environment is unsupported" do
        wemux_project.yaml["environment"] = { "MODE" => "dev" }
        allow(wemux_project).to receive_messages(
          tmux_version: 3.2, server_version: 3.1
        )

        expect(wemux_project.render).
          to include(wemux_project.environment_not_supported_warning)
      end

      it "guards session creation when a session environment is configured" do
        allow(wemux_project).to receive_messages(
          tmux_version: 3.2, server_version: 3.2
        )

        expect(wemux_project.render.lines).
          to include("  TMUX= #{wemux_project.tmux_new_session_command}\n")

        wemux_project.yaml["environment"] = { "MODE" => "dev" }

        expect(wemux_project.render.lines).to include(
          "  TMUX= #{wemux_project.tmux_new_session_command}" \
          "#{wemux_project.tmux_new_session_check}\n"
        )
      end

      it "renders focused pane selection for a window" do
        wemux_project.yaml["windows"][0]["editor"]["focused_pane"] = 2

        expect(wemux_project.render).to include("select-pane -t wemux:0.2")
      end
    end

    context "custom name" do
      it "renders the tmux config with custom name" do
        rendered = project_with_custom_name.render
        expect(rendered).to_not be_empty
        expect(rendered).to include("custom")
        expect(rendered).to_not include("sample")
      end
    end

    context "with alias" do
      it "renders the tmux config" do
        rendered = project_with_alias.render
        expect(rendered).to_not be_empty
        expect(rendered).to include("alias_is_working")
      end
    end
  end

  describe ".load with a project file that reads Thor::VERSION" do
    # In a process of its own, as other code here may define the constant
    it "gives the version of thor" do
      Tempfile.create(["project", ".yml"]) do |file|
        file.write("name: <%= Thor::VERSION %>\nwindows:\n  - editor: vim\n")
        file.close
        lib = File.expand_path("../../../lib", __dir__)
        script = 'require "tmuxinator"; ' \
          'print Tmuxinator::Project.load(ARGV.first).yaml["name"]'

        stdout, stderr, status = Open3.capture3(
          RbConfig.ruby, "-I", lib, "-e", script, file.path
        )

        expect(status.exitstatus).to eq(0), stderr
        expect(stdout).to match(/\A1\.\d+\.\d+\z/)
      end
    end
  end

  describe ".load with a non-ASCII project file" do
    def with_encodings(external, internal = nil)
      previous = [Encoding.default_external, Encoding.default_internal]
      verbose = $VERBOSE
      $VERBOSE = nil
      Encoding.default_external = external
      Encoding.default_internal = internal
      yield
    ensure
      Encoding.default_external, Encoding.default_internal = previous
      $VERBOSE = verbose
    end

    def load_project(encoding)
      Tempfile.create(["project", ".yml"]) do |file|
        text = "name: caf\u00e9\nwindows:\n  - \u00e9diteur: vim\n"
        file.binmode
        file.write(text.encode(encoding).b)
        file.close

        described_class.load(file.path)
      end
    end

    {
      "a UTF-8 file under a US-ASCII locale" =>
        [Encoding::UTF_8, Encoding::US_ASCII],
      "a UTF-8 file under an ISO-8859-1 locale" =>
        [Encoding::UTF_8, Encoding::ISO_8859_1],
      "an ISO-8859-1 file under an ISO-8859-1 locale" =>
        [Encoding::ISO_8859_1, Encoding::ISO_8859_1],
    }.each do |description, (file_encoding, locale_encoding)|
      it "loads #{description}" do
        with_encodings(locale_encoding) do
          project = load_project(file_encoding)

          expect(project.yaml["name"]).to eq "caf\u00e9"
          expect(project.windows.first.name.shellsplit).to eq ["\u00e9diteur"]
        end
      end
    end

    [Encoding::UTF_8, Encoding::ISO_8859_1].each do |file_encoding|
      it "loads a #{file_encoding} file with an ISO-8859-1 internal encoding" do
        latin1 = Encoding::ISO_8859_1
        with_encodings(latin1, latin1) do
          project = load_project(file_encoding)

          expect(project.yaml["name"].encode(Encoding::UTF_8)).to eq "caf\u00e9"
        end
      end
    end
  end

  describe ".load with an invalid project file" do
    def with_project_file(content)
      Tempfile.create(["project", ".yml"]) do |file|
        file.write(content)
        file.close
        yield file.path
      end
    end

    {
      "an empty file" => "",
      "a plain string" => "vim\n",
      "a list document" => "- editor: vim\n",
    }.each do |description, content|
      it "rejects #{description}" do
        with_project_file(content) do |path|
          expect { described_class.load(path) }.to raise_error(
            RuntimeError,
            "#{path}: the project file must be a mapping, " \
            "such as `name: my-project`"
          )
        end
      end
    end

    {
      "windows as a string" => [
        "name: sample\nwindows: vim\n",
        "`windows` must be a list",
      ],
      "windows as a mapping" => [
        "name: sample\nwindows:\n  editor: vim\n",
        "`windows` must be a list",
      ],
      "tabs as a string" => [
        "name: sample\ntabs: vim\n",
        "`tabs` must be a list",
      ],
      "a string entry in windows" => [
        "name: sample\nwindows:\n  - editor: vim\n  - vim\n",
        "entry 2 of `windows` must be a mapping, such as `- editor: vim`",
      ],
      "an empty entry in windows" => [
        "name: sample\nwindows:\n  - editor: vim\n  -\n",
        "entry 2 of `windows` must be a mapping, such as `- editor: vim`",
      ],
      "a string entry in tabs" => [
        "name: sample\ntabs:\n  - editor: vim\n  - vim\n",
        "entry 2 of `tabs` must be a mapping, such as `- editor: vim`",
      ],
    }.each do |description, (content, message)|
      it "rejects #{description} in #validate!" do
        with_project_file(content) do |path|
          project = described_class.load(path)

          expect { project.validate!(path) }.
            to raise_error(RuntimeError, "#{path}: #{message}")
        end
      end
    end

    {
      "missing windows" => "name: sample\n",
      "null windows" => "name: sample\nwindows:\n",
      "false windows" => "name: sample\nwindows: false\n",
      "an empty windows list" => "name: sample\nwindows: []\n",
    }.each do |description, content|
      it "leaves #{description} to #validate!" do
        with_project_file(content) do |path|
          project = described_class.load(path)

          expect { project.validate! }.to raise_error(
            RuntimeError,
            "Your project file should include some windows."
          )
        end
      end
    end
  end

  describe "session names tmux reads as something else" do
    let(:version) { 3.8 }

    before do
      allow(Tmuxinator::Config).to receive(:version).and_return(version)
    end

    def project_named(name, **options)
      yaml = { "name" => name, "windows" => [{ "editor" => "vim" }] }
      described_class.new(yaml, **options)
    end

    [
      "=a", "@1", "%1", "~", "{marked}", "{mouse}", "{exact}x", "{active}",
      "{current}"
    ].each do |name|
      it "targets #{name} exactly" do
        project = project_named(name)
        exact = "=#{name}".shellescape

        expect(project.name).to eq(name.shellescape)
        expect(project.tmux_kill_session_command).
          to end_with("kill-session -t #{"=#{name}:".shellescape}")
        window = project.windows.first
        expect(window.tmux_window_target).to start_with("#{exact}:")
        expect(project.startup_window.shellsplit.first).
          to start_with("=#{name}:")
      end
    end

    it "leaves other names as they are" do
      ["a=b", "a@b", "~work", "!", "c++"].each do |name|
        expect(project_named(name).tmux_session_target).to eq(name.shellescape)
      end
    end

    it "replaces a leading $, which tmux reads as a session ID" do
      expect(project_named("$0").name).to eq("_0")
      expect(project_named("a$0").name).to eq("a$0".shellescape)
    end

    it "keeps the current session's name when appending" do
      allow_any_instance_of(described_class).to receive_messages(
        current_session_name: "$a\\\\b\\;",
        current_session_id: "$1",
        tmux_has_session?: true
      )
      project = project_named("x", append: true)

      expect(project.name).to eq("$a\\\\b\\;".shellescape)
      expect(project.stored_session_name).to eq("$a\\\\b\\;")
    end

    {
      3.8 => ["\\\\a", "a\\\\b", "trail\\\\"],
      3.9 => ["\\a", "a\\b", "trail\\"],
      # OpenBSD's tmux gives the version of OpenBSD
      8.0 => ["\\\\a", "a\\\\b", "trail\\\\"],
      Tmuxinator::Config::TMUX_MASTER_VERSION => ["\\a", "a\\b", "trail\\"],
    }.each do |tmux, stored_names|
      context "on tmux #{tmux}" do
        let(:version) { tmux }

        ["\\a", "a\\b", "trail\\"].zip(stored_names).each do |name, stored|
          it "matches and targets #{name} as tmux stores it" do
            project = project_named(name)
            allow(Tmuxinator::Util).to receive(:read_tmux).
              and_return(["#{stored}: 1 windows\n"])

            expect(project.tmux_has_session?(project.name)).to be true
            expect(project.tmux_session_argument).
              to eq("=#{stored}:".shellescape)
          end
        end
      end
    end

    # tmux reads a final "\;" as ";" before it doubles the backslashes
    { "a\\;" => "a;", "a\\\\;" => "a\\\\;" }.each do |name, stored|
      it "matches and targets #{name} as tmux stores it" do
        project = project_named(name)
        allow(Tmuxinator::Util).to receive(:read_tmux).
          and_return(["#{stored}: 1 windows\n"])

        expect(project.tmux_has_session?(project.name)).to be true
        expect(project.tmux_session_argument).to eq("=#{stored}:".shellescape)
      end
    end

    it "asks for the tmux version once per project" do
      project = project_named("a\\b")

      2.times { project.tmux_session_target }

      expect(Tmuxinator::Config).to have_received(:version).once
    end

    # tmux 3.2 to 3.4 escape a "$" that could start a variable
    {
      3.1 => ["a$b", "a${x}", "a$_", "a\\b$c"],
      3.2 => ["a\\$b", "a\\${x}", "a\\$_", "a\\\\b\\$c"],
      3.3 => ["a\\$b", "a\\${x}", "a\\$_", "a\\\\b\\$c"],
      3.4 => ["a\\\\$b", "a\\\\${x}", "a\\\\$_", "a\\\\b\\\\$c"],
      3.5 => ["a$b", "a${x}", "a$_", "a\\\\b$c"],
      3.9 => ["a$b", "a${x}", "a$_", "a\\b$c"],
    }.each do |tmux, stored_names|
      context "a \"$\" in the name on tmux #{tmux}" do
        let(:version) { tmux }

        ["a$b", "a${x}", "a$_", "a\\b$c"].zip(stored_names).
          each do |name, stored|
            it "matches and targets #{name} as tmux stores it" do
              project = project_named(name)
              allow(Tmuxinator::Util).to receive(:read_tmux).
                and_return(["#{stored}: 1 windows\n"])

              expect(project.stored_session_name).to eq(stored)
              expect(project.tmux_has_session?(project.name)).to be true
              # 3.4 lists one more backslash than a target takes
              given = tmux.to_s == "3.4" ? stored.sub("\\\\$", "\\$") : stored
              target = stored.include?("\\") ? "=#{given}" : name
              expect(project.tmux_session_target).to eq(target.shellescape)
            end
          end

        it "leaves a \"$\" before anything else as it is" do
          project = project_named("a$1$")

          expect(project.stored_session_name).to eq("a$1$")
          expect(project.tmux_session_target).to eq("a$1$".shellescape)
        end
      end
    end

    # tmux 2.9 and later read "new-session -s" as a format
    {
      "C#" => "C##",
      "a##b" => "a####b",
      "\#{host}" => "#\#{host}",
      "#(date)" => "##(date)",
      "#[x]" => "#[x]",
      "a##[b" => "a##[b",
      "a#;" => "a##\\;",
    }.each do |name, argument|
      it "creates a session named #{name}" do
        project = project_named(name)

        expect(project.tmux_new_session_command).
          to include("new-session -d -s #{argument.shellescape} ")
        expect(project.stored_session_name).to eq(name)
      end
    end

    # 2.7 to 3.1 read "##[" as "#["
    [2.7, 2.8, 3.1].each do |tmux|
      context "tmux #{tmux}" do
        let(:version) { tmux }

        {
          "a##b" => "a####b",
          "#(date)" => "##(date)",
          "#[x]" => "##[x]",
          "a##[b" => "a####[b",
        }.each do |name, argument|
          it "creates a session named #{name}" do
            expect(project_named(name).tmux_new_session_command).
              to include("new-session -d -s #{argument.shellescape} ")
          end
        end
      end
    end

    context "tmux 2.6, which keeps \"#\" in a new session's name" do
      let(:version) { 2.6 }

      it "does not double it" do
        expect(project_named("a##b").tmux_new_session_command).
          to include("new-session -d -s #{'a##b'.shellescape} ")
      end
    end

    context "tmux 3.1, which stores backslashes as written" do
      let(:version) { 3.1 }

      it "does not double them" do
        expect(project_named("a\\b").stored_session_name).to eq("a\\b")
      end

      it "still reads a final \"\\;\" as \";\"" do
        expect(project_named("a\\;").stored_session_name).to eq("a;")
      end
    end

    context "tmux before 2.1, which has no exact match" do
      let(:version) { 2.0 }

      it "targets the name as before" do
        expect(project_named("@1").tmux_session_target).to eq("@1".shellescape)
      end
    end

    describe ".stop_all" do
      ["app (dev)", "aaa dev", "a\\b"].each do |session|
        it "stops the current session #{session} last" do
          current = project_named(session)
          other = project_named("web")
          allow(described_class).to receive(:active).and_return(
            [["current", current.stored_session_name],
             ["web", other.stored_session_name]]
          )
          allow(Tmuxinator::Config).to receive(:validate) do |name:, **|
            name == "current" ? current : other
          end
          allow(described_class).to receive(:current_session_name).
            and_return(current.stored_session_name)
          allow(current).to receive(:kill).and_return("current")
          allow(other).to receive(:kill).and_return("other")

          expect(Kernel).to receive(:system).with("other").ordered
          expect(Kernel).to receive(:system).with("current").ordered

          described_class.stop_all
        end
      end

      # Files named like a running session are matched first. The other files
      # are only read for the name they give, and only if they have no ERB, so
      # that a project that is not running is neither run nor loaded before
      # the prompt. A session named by several files is listed once.
      it "stops the running projects, whatever the file name" do
        Dir.mktmpdir do |dir|
          files = {
            "a.b" => "name: a.b\nwindows: []\n",
            "renamed" => "name: api\nwindows: []\n",
            "web" => "name: web\nwindows: []\n",
            "again" => "project_name: api\nwindows: []\n",
            "erb" => "<% raise 'ERB was rendered' %>\nname: api\n",
            "broken" => "name: [unclosed\n"
          }
          paths = {}
          files.each do |config, content|
            paths[config] = File.join(dir, "#{config}.yml")
            File.write(paths[config], content)
          end
          allow(Tmuxinator::Config).to receive_messages(
            config_file_basenames: files.keys,
            active_sessions: ["a_b", "api", "web"]
          )
          allow(Tmuxinator::Config).to receive(:project) do |config|
            paths[config]
          end
          named = {
            "a.b" => project_named("a.b"),
            "renamed" => project_named("api"),
            "web" => project_named("web")
          }
          named.each do |config, project|
            allow(project).to receive(:kill).and_return("kill #{config}")
          end
          allow(Tmuxinator::Config).to receive(:validate) do |name:, **|
            named.fetch(name) { raise "should not load #{name}" }
          end
          allow(described_class).to receive_messages(
            current_session_name: "", warn_skipped_erb: nil
          )

          expect(described_class.active).to eq(
            [["a.b", "a_b"], ["web", "web"], ["renamed", "api"]]
          )
          expect(Kernel).to receive(:system).with("kill a.b")
          expect(Kernel).to receive(:system).with("kill web")
          expect(Kernel).to receive(:system).with("kill renamed")

          described_class.stop_all
        end
      end

      it "lists the name in the file, not the file name" do
        allow(Tmuxinator::Config).to receive_messages(
          configs: ["a"], config_file_basenames: ["a"],
          active_sessions: ["a", "b"]
        )

        Dir.mktmpdir do |dir|
          path = File.join(dir, "a.yml")
          File.write(path, "name: b\n")
          allow(Tmuxinator::Config).to receive(:project).and_return(path)

          expect(described_class.active).to eq [["a", "b"]]
        end
      end

      context "when projects run tmux servers of their own" do
        around do |example|
          Dir.mktmpdir do |dir|
            @dir = dir
            example.run
          end
        end

        before do
          {
            "web" => "name: web\n",
            "side" => "name: side\nsocket_name: side\n",
            "renamed" => "name: a.b\nsocket_path: /tmp/own\n",
            "wrapped" => "name: wrapped\ntmux_command: tmux -L side\n",
            "idle" => "name: idle\nsocket_name: none\n",
            "conf" => "name: conf\ntmux_options: -f ~/.tmux.mac.conf\n",
            "erb" => "<% raise 'rendered' %>\nname: erb\nsocket_name: side\n",
          }.each do |config, content|
            File.write(File.join(@dir, "#{config}.yml"), content)
          end
          allow(described_class).to receive(:warn_skipped_erb)
          default_sessions = ["conf", "idle", "side", "web"]
          allow(Tmuxinator::Config).to receive_messages(
            directories: [@dir], active_sessions: default_sessions
          )
          allow(Tmuxinator::Config).to receive(:project) do |config|
            File.join(@dir, "#{config}.yml")
          end
          allow(Tmuxinator::Config).to receive(:server_sessions) do |tmux|
            {
              "tmux" => ["1", default_sessions],
              "tmux -f ~/.tmux.mac.conf" => ["1", default_sessions],
              "tmux -L side" => ["2", ["erb", "side", "wrapped"]],
              "tmux -S /tmp/own" => ["3", ["a_b"]],
              "tmux -L none" => [nil, []],
            }.fetch(tmux)
          end
        end

        it "warns once for an old server and lists the other projects" do
          allow(Tmuxinator::Config).to receive(:server_sessions).
            with("tmux -L side").and_call_original
          allow(Tmuxinator::Util).to receive(:run_to_files).
            with("tmux -L side list-sessions -F '\#{pid} #S'").
            and_return(["", "server version is too old for client\n", nil])
          message = format(Tmuxinator::Util::OLD_SERVER_MSG, "tmux -L side")

          expect do
            projects = nil
            expect { projects = described_class.active }.not_to raise_error
            expect(projects).to eq(
              [["conf", "conf"], ["web", "web"], ["renamed", "a_b"]]
            )
          end.to output("#{message}\n").to_stderr
        end

        it "looks for each on the server it uses" do
          expect(described_class.active).to eq(
            [["conf", "conf"], ["web", "web"], ["renamed", "a_b"],
             ["side", "side"], ["wrapped", "wrapped"]]
          )
        end

        [%w[current other], %w[other current]].each do |configs|
          it "stops its own session last for #{configs.join(', ')}" do
            current = project_named("side")
            other = project_named("side")
            other.yaml["socket_name"] = "side"
            allow(Tmuxinator::Config).to receive(:validate) do |name:, **|
              name == "current" ? current : other
            end
            allow(described_class).to receive(:current_session_name).
              and_return("side")
            allow(current).to receive(:kill).and_return("kill current")
            allow(other).to receive(:kill).and_return("kill other")

            expect(Tmuxinator::Config).to receive(:server_sessions).
              with("tmux -L side").once.and_return(["2", ["side"]])
            expect(Tmuxinator::Config).to receive(:server_sessions).
              with("tmux").once.and_return(["1", ["side"]])
            expect(Kernel).to receive(:system).with("kill other").ordered
            expect(Kernel).to receive(:system).with("kill current").ordered

            described_class.stop_all(configs)
          end
        end

        [["", ""], ["1", "1"]].each do |own_id, id|
          it "stops its session last for the server IDs #{[own_id, id]}" do
            current = project_named("side")
            current.yaml["socket_name"] = "side"
            other = project_named("web")
            other.yaml["socket_path"] = "/tmp/own"
            allow(Tmuxinator::Config).to receive(:validate) do |name:, **|
              name == "side" ? current : other
            end
            allow(described_class).to receive(:current_session_name).
              and_return("side")
            allow(current).to receive(:kill).and_return("kill side")
            allow(other).to receive(:kill).and_return("kill web")

            expect(Tmuxinator::Config).to receive(:server_sessions).
              with("tmux -L side").once.and_return([own_id, ["side"]])
            expect(Tmuxinator::Config).to receive(:server_sessions).
              with("tmux").once.and_return([id, ["side"]])
            expect(Tmuxinator::Config).not_to receive(:server_sessions).
              with("tmux -S /tmp/own")
            expect(Kernel).to receive(:system).with("kill web").ordered
            expect(Kernel).to receive(:system).with("kill side").ordered

            described_class.stop_all(%w[side web])
          end
        end

        it "does not run another command than tmux for the order" do
          current = project_named("side")
          current.yaml["tmux_command"] = "wrapper"
          allow(Tmuxinator::Config).to receive(:validate).and_return(current)
          allow(described_class).to receive(:current_session_name).
            and_return("side")
          allow(current).to receive(:kill).and_return("kill side")

          expect(Tmuxinator::Config).not_to receive(:server_sessions)
          expect(Kernel).to receive(:system).with("kill side").twice

          described_class.stop_all(%w[side again])
        end

        ["other", "wemux", "env tmux", "tmux -L a; other", "tmux $(other)",
         "tmux -L `other`", "x=1 tmux", "tmuxp", "x=/tmux other #",
         "$(other)/tmux", "other /tmux", "tmux run-shell other #",
         "tmux kill-server #", "tmux kill-server", "tmux -L a kill-server",
         "tmux -L 'a' ls", "tmux -L a # b", "tmux -L -c", "tmux -L",
         "tmux -c other", "tmux -C", "tmux -D", "tmux -v",
         "tmux\nother", "sh${IFS}/other/tmux", "sh$IFS/other/tmux",
         "$HOME/bin/tmux", "tmux -L ${USER}", "tmux -S $HOME/a",
         "tmux -L $UNSET kill-server"].each do |command|
          it "does not run #{command.inspect} to find out" do
            File.write(
              File.join(@dir, "web.yml"),
              YAML.dump("name" => "web", "tmux_command" => command)
            )

            expect(described_class.active).to include(["web", "web"])
          end
        end

        ["-c other", "-c 'other' #", "-CC", "run-shell other #",
         "kill-server", "-L x${IFS}new-session${IFS}-d${IFS}/other",
         "-f $HOME/a.conf"].each do |options|
          it "does not run tmux #{options} to find out" do
            File.write(
              File.join(@dir, "web.yml"),
              YAML.dump("name" => "web", "tmux_options" => options)
            )

            expect(described_class.active).to include(["web", "web"])
          end
        end

        ["/usr/local/bin/tmux -L web", "~/bin/tmux -2 -u -L web",
         "tmux -f ~/a.conf  -S /tmp/a-b",
         "tmux -T 256,RGB -l -N -L web "].each do |command|
          it "asks #{command}" do
            File.write(
              File.join(@dir, "web.yml"),
              YAML.dump("name" => "web", "tmux_command" => command)
            )
            expect(Tmuxinator::Config).to receive(:server_sessions).
              with(command).at_least(:once).and_return(["4", ["web"]])

            expect(described_class.active).to include(["web", "web"])
          end
        end

        it "lists them as active or not by the server they use" do
          active = ["conf", "renamed", "side", "web", "wrapped"]

          expect(Tmuxinator::Config.configs(active: true)).to eq(active)
          expect(Tmuxinator::Config.configs(active: false)).
            to eq(["erb", "idle"])
        end
      end

      it "stops the others and reports a skipped project" do
        web = project_named("web")
        allow(web).to receive(:kill).and_return("kill web")
        allow(Tmuxinator::Config).to receive(:validate) do |name:, **|
          name == "web" ? web : raise("no windows")
        end

        expect(Kernel).to receive(:system).with("kill web")
        expect do
          expect(described_class.stop_all(["notes", "web"])).to be true
        end.to output("Skipping notes: no windows\n").to_stderr
      end
    end
  end

  describe "roots with \"#\", which tmux reads as a format" do
    def rooted_project(root, window_root = "sub", options = {})
      project = described_class.new(
        {
          "name" => "sample",
          "root" => root,
          "windows" => [
            { "#W" => { "root" => window_root,
                        "panes" => [{ "#H" => "ls" }, "ls"] } },
          ],
        },
        options
      )
      allow(Tmuxinator::Util).to receive(:read_tmux).and_return([""])
      project
    end

    def stub_tmux(output)
      allow(Tmuxinator::Doctor).to receive(:installed?).and_return(true)
      allow(Tmuxinator::Config).to receive(:`).with("tmux -V").
        and_return("tmux #{output}\n")
    end

    # The directory each command in the script hands to tmux
    def start_directories(script)
      lines = script.lines.map(&:strip)
      lines.grep(/\Atmux (new-window|splitw) /).map do |line|
        words = line.shellsplit
        words[words.index("-c") + 1]
      end
    end

    ["1.9", "2.1", "2.6", "3.0a", "3.1c", "3.2a", "3.6b", "3.8", "master",
     "next-3.9", "openbsd-7.8"].each do |tmux|
      context "tmux #{tmux}" do
        before { stub_tmux(tmux) }

        {
          "/a/#(date)" => "/a/##(date)",
          "/a/\#{pid} b" => "/a/\#\#{pid} b",
          "/a/##" => "/a/####",
          "/a/a#,b" => "/a/a##,b",
          "/a/it's \"#S\";" => "/a/it's \"##S\"\\;",
        }.each do |root, argument|
          it "escapes the project root #{root}" do
            project = rooted_project(root)

            expect(project.tmux_root.shellsplit).to eq [argument]
          end

          it "escapes a window root under #{root}" do
            directories = start_directories(rooted_project(root).render)

            expect(directories.size).to eq 2
            semi = ";" if root.end_with?(";")
            expected = "#{argument.delete_suffix('\\;')}#{semi}/sub"
            expect(directories.uniq).to eq [expected]
          end
        end

        it "leaves the shell's directory, window name and pane title alone" do
          script = rooted_project("/a/#S").render

          expect(script).to include("cd #{'/a/#S'.shellescape}\n")
          expect(script).to include("-n #{'#W'.shellescape}")
          if Tmuxinator::Config.version >= 2.6
            expect(script).to include("-T #{'#H'.shellescape}")
          end
        end
      end
    end

    { "1.9" => "##[x]", "3.1c" => "##[x]", "3.2a" => "#[x]",
      "master" => "#[x]", "openbsd-7.8" => "#[x]" }.each do |tmux, run|
      it "passes a \"#\" before \"[\" as tmux #{tmux} reads it" do
        stub_tmux(tmux)

        expect(rooted_project("/a/#[x]").tmux_root.shellsplit).
          to eq ["/a/#{run}"]
      end
    end

    ["1.5", "1.7", "1.8"].each do |tmux|
      it "does not double \"#\" for tmux #{tmux}" do
        stub_tmux(tmux)
        project = rooted_project("/a/##S", "#H")

        expect(project.tmux_root.shellsplit).to eq ["/a/##S"]
        expect(project.windows.first.tmux_root.shellsplit).to eq ["/a/##S/#H"]
      end
    end

    it "escapes the roots of windows appended to a session" do
      stub_tmux("3.8")
      allow_any_instance_of(described_class).
        to receive(:tmux_has_session?).and_return(true)
      allow_any_instance_of(described_class).
        to receive_messages(current_session_name: "here", current_pane: nil,
                            last_window_index: 0)
      project = rooted_project("/a/#S", "#H", append: true)

      expect(start_directories(project.render).uniq).to eq ["/a/##S/##H"]
    end
  end

  describe "window names and pane titles, which tmux reads as formats" do
    def labeled_project(label)
      project = described_class.new(
        "name" => "sample",
        "enable_pane_titles" => true,
        "windows" => [{ label => { "panes" => [{ label => "ls" }] } }]
      )
      allow(Tmuxinator::Util).to receive(:read_tmux).and_return([""])
      project
    end

    # The window names and pane titles that tmux gets
    def labels(label)
      lines = labeled_project(label).render.lines.map(&:strip)
      options = { "new-session" => "-n", "new-window" => "-n",
                  "select-pane" => "-T" }
      lines.grep(/\Atmux (new-session|new-window|select-pane) /).map do |line|
        words = line.shellsplit
        option = words.index(options[words[1]])
        [words[1], words[option + 1]] if option
      end.compact.to_h
    end

    def stub_version(version)
      allow(Tmuxinator::Config).to receive(:version).and_return(version)
    end

    def all_of(value)
      { "new-session" => value, "new-window" => value, "select-pane" => value }
    end

    simple = [
      "#H", "#h:#S", "#D#F#I#P#T#W", "\#{pane_index}: \#{@my-option}", "C##",
      "#[fg=red]#H", "#[bold]x", "plain;"
    ]
    escaped = {
      "app#(date)" => "app##(date)",
      "\#{E:\#{l:##}(date)}" => "#\#{E:#\#{l:####}(date)}",
      "\#{?pane_active,a,b}" => "#\#{?pane_active,a,b}",
      "\#{=3:pane_title}" => "#\#{=3:pane_title}",
      "###(date)" => "######(date)",
      "#H #(date)" => "##H ##(date)",
      "#[fg=#(date)]" => "##[fg=##(date)]",
      "C#" => "C##",
      "C# dev;" => "C## dev;",
      "#x" => "##x",
    }

    [2.7, 2.9, 3.1, 3.4, 3.8, Float::INFINITY].each do |version|
      context "tmux #{version}" do
        before { stub_version(version) }

        simple.each do |label|
          it "keeps #{label} a format" do
            expected = label.sub(/;\z/) { "\\;" }

            expect(labels(label)).to eq all_of(expected)
          end
        end

        escaped.each do |label, argument|
          # tmux 3.2 and later keep a "#" before "[" as written
          next if label.start_with?("#[") && version >= 3.2

          it "shows #{label} as written" do
            expected = argument.sub(/;\z/) { "\\;" }

            expect(labels(label)).to eq all_of(expected)
          end
        end
      end
    end

    it "escapes inside a style for tmux 3.2 and later" do
      stub_version(3.4)

      expect(labels("#[fg=#(date)]")).to eq all_of("#[fg=##(date)]")
    end

    it "does not double \"#\" in a window name for tmux 3.0" do
      stub_version(3.0)

      expect(labels("a#(date)")).to eq(
        "new-session" => "a#(date)", "new-window" => "a#(date)",
        "select-pane" => "a##(date)"
      )
    end

    it "does not double \"#\" for tmux 2.6" do
      stub_version(2.6)

      expect(labels("a#(date)")).to eq all_of("a#(date)")
    end
  end

  describe "a window name with a line break" do
    ["tmux", "wemux"].each do |command|
      it "stays inside the script's comment with #{command}" do
        project = described_class.new(
          "name" => "sample",
          "tmux_command" => command,
          "windows" => [{ "one\ntouch ran\r\ntouch ran" => "ls" }]
        )
        allow(Tmuxinator::Util).to receive(:read_tmux).and_return([""])
        allow(Tmuxinator::Config).to receive(:version).and_return(3.4)

        comment = project.render.lines.grep(/# Window /).map(&:strip)

        name = project.windows.first.name.tr("\n", " ")
        expect(comment).to eq ["# Window \"#{name}\""]
      end
    end
  end

  describe "#tmux_has_session?" do
    context "no active sessions" do
      before do
        tmux = project.tmux_command
        cmd = "#{tmux} -f ~/.tmux.mac.conf -L foo ls"
        call_tmux_ls = receive(:read_tmux).
                       with(cmd, tmux: anything, quiet: true).
                       at_least(:once).and_return([""])

        expect(Tmuxinator::Util).to call_tmux_ls
      end

      it "should return false if no sessions are found" do
        expect(project.tmux_has_session?("no server running")).to be false
      end
    end

    context "a non-ASCII session name" do
      let(:name) { "caf\u00e9" }
      let(:ls) { "#{project.tmux} ls" }
      let(:utf8_ls) { "#{project.tmux} -u ls" }

      def answer(command, output)
        allow(Tmuxinator::Util).to receive(:read_tmux).
          with(command, tmux: project.tmux, quiet: true).
          and_return([output])
      end

      it "does not pass -u when `tmux ls` lists the session" do
        answer(ls, "#{name}: 1\n")
        expect(Tmuxinator::Util).not_to receive(:read_tmux).
          with(utf8_ls, any_args)

        expect(project.tmux_has_session?(name)).to be true
      end

      it "retries with -u when `tmux ls` does not list the session" do
        answer(ls, "caf_: 1\n")
        answer(utf8_ls, "#{name}: 1\n".b)

        expect(project.tmux_has_session?(name)).to be true
      end

      it "matches the name literally when it retries with -u" do
        name = "caf\u00e9 (dev"
        answer(ls, "caf_ (dev: 1\n")
        answer(utf8_ls, "#{name}: 1\n".b)

        expect(project.tmux_has_session?(name.shellescape)).to be true
      end

      it "returns false when the command does not accept -u" do
        answer(ls, "")
        answer(utf8_ls, "")

        expect(project.tmux_has_session?(name)).to be false
      end
    end

    context "a session name with regular expression characters" do
      before do
        cmd = "#{project.tmux} ls"
        resp = "c++: 1 windows\napp (dev: 1 windows\n"
        allow(Tmuxinator::Util).to receive(:read_tmux).
          with(cmd, tmux: project.tmux, quiet: true).and_return([resp])
      end

      it "matches the name literally" do
        expect(project.tmux_has_session?("c++".shellescape)).to be true
        expect(project.tmux_has_session?("app (dev".shellescape)).to be true
        expect(project.tmux_has_session?("a.*".shellescape)).to be false
      end
    end

    context "active sessions" do
      before do
        cmd = "#{project.tmux} ls"
        resp = ""\
          "foo: 1 window (created Sun May 25 10:12:00 1986) [0x0] (detached)\n"\
          "bar: 1 window (created Sat Sept 01 00:00:00 1990) [0x0] (detached)"
        call_tmux_ls = receive(:read_tmux).
                       with(cmd, tmux: project.tmux, quiet: true).
                       at_least(:once).and_return([resp])

        expect(Tmuxinator::Util).to call_tmux_ls
      end

      it "should return true only when `tmux ls` has the named session" do
        expect(project.tmux_has_session?("foo")).to be true
        expect(project.tmux_has_session?("bar")).to be true
        expect(project.tmux_has_session?("quux")).to be false
      end

      it "should return false if a partial (prefix) match is found" do
        expect(project.tmux_has_session?("foobar")).to be false
      end
    end
  end

  describe "#windows" do
    context "without deprecations" do
      it "gets the list of windows" do
        expect(project.windows).to_not be_empty
      end
    end

    context "with deprecations" do
      it "still gets the list of windows" do
        expect(project_with_deprecations.windows).to_not be_empty
      end
    end
  end

  describe "#root" do
    context "without deprecations" do
      it "gets the root" do
        expect(project.root).to include("test")
      end
    end

    context "with deprecations" do
      it "still gets the root" do
        expect(project_with_deprecations.root).to include("test")
      end
    end

    context "without root" do
      it "doesn't throw an error" do
        expect { noroot_project.root }.to_not raise_error
      end
    end
  end

  describe "#name" do
    context "without deprecations" do
      it "gets the name" do
        expect(project.name).to eq "sample"
      end
    end

    context "with deprecations" do
      it "still gets the name" do
        expect(project_with_deprecations.name).to eq "sample"
      end
    end

    context "wemux" do
      it "is wemux" do
        expect(wemux_project.name).to eq "wemux"
      end
    end

    context "without name" do
      it "displays error message" do
        expect { noname_project.name }.to_not raise_error
      end
    end

    context "as number" do
      it "will gracefully handle a name given as a number" do
        rendered = project_with_number_as_name
        expect(rendered.name.to_i).to_not equal 0
      end
    end

    context "with dots" do
      it "uses the session name tmux creates" do
        project.yaml["project_name"] = "home.arpa"

        expect(project.name).to eq "home_arpa"
      end
    end

    context "with colons" do
      it "uses the session name tmux creates" do
        project.yaml["project_name"] = "home:arpa"

        expect(project.name).to eq "home_arpa"
      end
    end

    context "as emoji" do
      it "will gracefully handle a name given as an emoji" do
        rendered = project_with_emoji_as_name
        # needs to allow for \\ present in shellescape'd project name
        expect(rendered.name).to match(/^\\*🍩/)
      end
    end

    context "window as non-string literal" do
      it "will gracefully handle a window name given as a non-string literal" do
        rendered = project_with_literals_as_window_name
        expect(rendered.windows.map(&:name)).to match_array(
          %w(222 222333 111222333444555666777 222.3 4e5 4E5
             true false nil // /sample/)
        )
      end
    end
  end

  describe "#pre_window" do
    subject(:pre_window) { project.pre_window }

    it "sends non-string scalars as text" do
      [true, 7].each do |command|
        project.yaml["pre_window"] = command
        expect(project.windows.first.tmux_pre_window_command).
          to end_with(" #{command} C-m")
      end
    end

    it "skips false pre_window and pre_tab commands" do
      project.yaml.delete("pre_window")

      ["pre_tab", "pre_window"].each do |key|
        project.yaml[key] = false
        expect(project.windows.first.tmux_pre_window_command).to be_nil
      end
    end

    it "rejects a mapping and tells the user to quote the command" do
      ["pre_window", "pre_tab"].each do |key|
        project.yaml[key] = { "a" => "b" }

        expect { project.pre_window }.to raise_error(
          RuntimeError,
          "#{key}: expected a command, not a YAML mapping. Quote the command."
        )
      end
    end

    it "rejects mappings in command lists, including nested lists" do
      ["pre_window", "pre_tab"].each do |key|
        mapping = { "echo foo" => "bar" }
        [[mapping], ["echo first", [mapping]]].each do |commands|
          project.yaml[key] = commands

          expect { project.pre_window }.to raise_error(
            RuntimeError,
            "#{key}: expected a command, not a YAML mapping. Quote the command."
          )
        end
      end
    end

    context "pre_window in yaml is string" do
      before { project.yaml["pre_window"] = "mysql.server start" }

      it "returns the string" do
        expect(pre_window).to eq("mysql.server start")
      end
    end

    context "pre_window in yaml is Array" do
      before do
        project.yaml["pre_window"] = [
          "mysql.server start",
          "memcached -d"
        ]
      end

      it "joins array using ;" do
        expect(pre_window).to eq("mysql.server start; memcached -d")
      end
    end

    context "with deprecations" do
      context "rbenv option is present" do
        before do
          allow(project).to receive_messages(rbenv?: true)
          allow(project).to \
            receive_message_chain(:yaml, :[]).and_return("2.0.0-p247")
        end

        it "still gets the correct pre_window command" do
          expect(project.pre_window).to eq "rbenv shell 2.0.0-p247"
        end
      end

      context "rvm option is present" do
        before do
          allow(project).to receive_messages(rbenv?: false)
          allow(project).to \
            receive_message_chain(:yaml, :[]).and_return("ruby-2.0.0-p247")
        end

        it "still gets the correct pre_window command" do
          expect(project.pre_window).to eq "rvm use ruby-2.0.0-p247"
        end
      end

      context "pre_tab is present" do
        before do
          allow(project).to receive_messages(rbenv?: false)
          allow(project).to receive_messages(pre_tab?: true)
        end

        it "still gets the correct pre_window command" do
          expect(project.pre_window).to be_nil
        end
      end
    end

    context "no_pre_window option is true" do
      before do
        allow(project).to receive_messages(no_pre_window: true)
      end

      it "returns nil" do
        expect(pre_window).to be_nil
      end
    end
  end

  describe "#socket" do
    context "socket path is present" do
      before do
        allow(project).to receive_messages(socket_path: "/tmp")
      end

      it "gets the socket path" do
        expect(project.socket).to eq " -S /tmp"
      end
    end

    # The words the shell passes to tmux for the socket option
    def words(setting, value, env = {})
      project.yaml.delete("socket_name")
      project.yaml.delete("socket_path")
      project.yaml[setting] = value
      script = "printf '%s\\0'#{project.socket}"
      IO.popen([env, "/bin/sh", "-c", script], &:read).split("\0")
    end

    ["socket_name", "socket_path"].each do |setting|
      it "expands ~ and variables in #{setting}, each to one word" do
        env = { "HOME" => "/home/a b", "SOCK" => "x y" }

        expect(words(setting, "~/s", env).last).to eq "/home/a b/s"
        expect(words(setting, "$HOME/${SOCK}-1", env).last).
          to eq "/home/a b/x y-1"
      end

      it "takes everything else in #{setting} as written" do
        Dir.mktmpdir do |directory|
          marker = "#{directory}/ran"
          ["$(touch #{marker})", "`touch #{marker}`", "x;touch #{marker}",
           "x | touch #{marker}", "x\ntouch #{marker}",
           "${X:-$(touch #{marker})}", "$((1+1))", "a b", "\"q\"", "*",
           "a\\b"].each do |value|
            expect(words(setting, value)[1..]).to eq [value]
          end
          expect(File.exist?(marker)).to be false
        end
      end
    end
  end

  describe "#tmux_command" do
    context "tmux_command specified" do
      before do
        project.yaml["tmux_command"] = "byobu"
      end

      it "gets the custom tmux command" do
        expect(project.tmux_command).to eq "byobu"
      end
    end

    context "tmux_command is not specified" do
      it "returns the default" do
        expect(project.tmux_command).to eq "tmux"
      end
    end
  end

  describe "#tmux_options" do
    context "no tmux options" do
      before do
        allow(project).to receive_messages(tmux_options?: false)
      end

      it "returns nothing" do
        expect(project.tmux_options).to eq ""
      end
    end

    context "with deprecations" do
      before do
        allow(project_with_deprecations).to receive_messages(cli_args?: true)
      end

      it "still gets the tmux options" do
        expect(project_with_deprecations.tmux_options).to \
          eq " -f ~/.tmux.mac.conf"
      end
    end
  end

  describe "#get_pane_base_index" do
    it "extracts pane-base-index from the global tmux window options" do
      allow(Tmuxinator::Util).to receive(:read_tmux).
        with(Regexp.new("tmux.+ show-window-option -g pane-base-index"),
             tmux: project.tmux).
        and_return(["pane-base-index 3\n"])

      expect(project.get_pane_base_index).to eq("3")
    end
  end

  describe "#get_base_index" do
    it "extracts base-index from the global tmux options" do
      allow(Tmuxinator::Util).to receive(:read_tmux).
        with(Regexp.new("tmux.+ show-option -g base-index"),
             tmux: project.tmux).
        and_return(["base-index 1\n"])

      expect(project.get_base_index).to eq("1")
    end
  end

  describe "#base_index" do
    context "when pane_base_index is 1 and base_index is unset" do
      before do
        allow(project).to receive_messages(get_pane_base_index: "1")
        allow(project).to receive_messages(get_base_index: nil)
      end

      it "gets the tmux default of 0" do
        expect(project.base_index).to eq(0)
      end
    end

    context "base index present" do
      before do
        allow(project).to receive_messages(get_base_index: "1")
      end

      it "gets the base index" do
        expect(project.base_index).to eq 1
      end
    end

    context "base index not present" do
      before do
        allow(project).to receive_messages(get_base_index: nil)
      end

      it "defaults to 0" do
        expect(project.base_index).to eq 0
      end
    end

    context "with append set" do
      before do
        Tmuxinator::Project.any_instance.stub(tmux_has_session?: true)
        project_with_append.stub(last_window_index: 3)
      end

      it "defaults to the next window index" do
        expect(project_with_append.base_index).to eq 4
      end
    end
  end

  describe "appending to the current session" do
    let(:format) do
      "\#{session_id} \#{session_created} \#{pid} \#{pane_pid}"
    end
    let(:current_pane) { "tmux display-message -p \"#{format}\"" }
    let(:answers) do
      {
        'tmux display-message -p "#S"' => " $work \n",
        current_pane => "$3 1700000000 42 77\n",
        "tmux list-windows -t \\$3 -F '#I'" => "0\n4\n",
      }
    end
    let(:commands) { [] }

    before do
      allow(Tmuxinator::Config).to receive_messages(version: 3.8)
      stub_const("ENV", ENV.to_h.merge("TMUX" => "/tmp/tmux,1,0"))
      allow(Tmuxinator::Util).to receive(:read_tmux) do |command, **|
        commands << command
        [answers.fetch(command, "")]
      end
    end

    def appending(settings = {})
      yaml = { "name" => "x", "windows" => [{ "editor" => "vim" }] }
      described_class.new(yaml.merge(settings), append: true)
    end

    # The line of the script that asks the project's tmux command
    def check(tmux, identity = "\\$3\\ 1700000000\\ 42\\ 77")
      query = "#{tmux} list-panes -s -t \\$3: -F '#{format}'"
      "printf '%s\\n' \"$({ tmux_status=0; #{query} 2>/dev/null " \
        "|| tmux_status=$?; echo; echo \"end:$tmux_status\"; } | " \
        "while IFS= read -r line; do case $line in (end:*) " \
        'exit "${line#end:}" ;; esac; ' \
        "printf '%s\\n' \"$line\"; done)\" | grep -qxF #{identity} || "
    end

    it "ignores the session environment without warning" do
      project = appending("environment" => { "MODE" => "dev" })
      allow(project).to receive_messages(tmux_version: 3.1)

      expect(project.render).not_to include(
        "-e #{'MODE=dev'.shellescape}",
        project.environment_not_supported_warning
      )
    end

    it "targets it by ID, whatever its name" do
      project = appending
      allow(project).to receive_messages(tmux_config: {})

      expect(project.windows.first.tmux_window_target).
        to eq("#{'$3'.shellescape}:5")
      expect(project.startup_window.shellsplit).to eq(["$3:5"])
      expect(project.tmux_session_argument).to eq("$3".shellescape)
    end

    it "selects the startup window by index, as its name may be taken" do
      project = appending(
        "windows" => [{ "editor" => "vim" }, { "logs" => "vim" }],
        "startup_window" => "logs"
      )
      allow(project).to receive_messages(tmux_config: {})

      expect(project.startup_window.shellsplit).to eq(["$3:6"])
    end

    it "asks for its name and identity once" do
      project = appending

      2.times do
        expect(project.name).to eq(" $work ".shellescape)
        expect(project.tmux_session_target).to eq("$3".shellescape)
      end
      expect(commands).to contain_exactly(
        'tmux display-message -p "#S"', current_pane
      )
    end

    it "takes a non-ASCII name in a locale that is not UTF-8" do
      answers['tmux display-message -p "#S"'] =
        "caf\u00e9\n".dup.force_encoding(Encoding::US_ASCII)

      expect(appending.name).to eq("caf\u00e9".shellescape)
    end

    it "refuses outside tmux, and asks tmux for no identity" do
      stub_const("ENV", ENV.to_h.except("TMUX"))

      expect { appending }.
        to raise_error("Cannot append to a session that does not exist")
      expect(commands).not_to include(current_pane)
    end

    ["tmux", "wemux"].each do |command|
      it "has the script check what #{command} reaches before new-window" do
        script = appending(
          "tmux_command" => command, "on_project_start" => "echo hook"
        ).render

        expect(script.scan(check(command)).size).to eq(1)
        expect(script.index(check(command))).
          to be < script.index("#{command} send-keys")
      end
    end

    it "checks after the hooks and pre" do
      script = appending(
        "socket_name" => "other", "on_project_start" => "echo one",
        "on_project_first_start" => "echo two", "pre" => "echo three"
      ).render

      at = script.index(check("tmux -L other"))
      ["echo one", "echo two", "echo three"].each do |hook|
        expect(script.index(hook)).to be < at
      end
      expect(script[0...at]).not_to include("tmux -L other")
    end

    it "asks the project's server for nothing to generate the script" do
      appending("socket_name" => "other").render

      expect(commands.grep(/-L other/)).to be_empty
    end

    it "compares an identity without the server's pid before tmux 2.1" do
      answers[current_pane] = "$3 1700000000  77\n"

      expect(appending.render).
        to include(check("tmux", "\\$3\\ 1700000000\\ \\ 77"))
    end

    it "adds no check to a script that does not append" do
      script = described_class.new(
        { "name" => "x", "windows" => [{ "editor" => "vim" }] }
      ).render

      expect(script).not_to include("list-panes")
    end

    context "tmux before 1.8, which has no session IDs" do
      let(:answers) do
        {
          'tmux display-message -p "#S"' => "a.b\n",
          current_pane => "   \n",
        }
      end

      it "targets an existing session by name, with no check" do
        answers["tmux ls"] = "a_b: 1 windows\n"

        expect(appending.tmux_session_target).to eq("a_b")
        expect(appending.render).not_to include("display-message")
      end

      it "refuses a session that it cannot find" do
        expect { appending }.
          to raise_error("Cannot append to a session that does not exist")
      end
    end
  end

  describe "#startup_window" do
    context "startup window specified" do
      it "gets the startup window from project config" do
        project.yaml["startup_window"] = "logs"

        expect(project.startup_window).to eq("sample:logs")
      end
    end

    context "startup window not specified" do
      it "returns base index instead" do
        allow(project).to receive_messages(base_index: 8)

        expect(project.startup_window).to eq("sample:8")
      end
    end
  end

  describe "#tmux_startup_pane_command" do
    context "with integer" do
      it "returns command with index" do
        project.yaml["startup_pane"] = 1

        expect(project.tmux_startup_pane_command).
          to match("select-pane -t sample:0.1")
      end
    end

    context "with nil" do
      it "returns command for first pane in startup window" do
        project.yaml["startup_pane"] = nil

        expect(project.tmux_startup_pane_command).
          to eq("tmux -f ~/.tmux.mac.conf -L foo select-pane -t sample:0.0")
      end
    end

    context "with blank string" do
      it "treats startup_pane as unset" do
        project.yaml["startup_pane"] = ""

        expect(project.tmux_startup_pane_command).
          to eq("tmux -f ~/.tmux.mac.conf -L foo select-pane -t sample:0.0")
      end
    end
  end

  describe "a startup_window that tmux would not find by name" do
    def project_starting_in(window, **yaml)
      windows = [{ "first" => "vim" }, { window => "vim" }]
      described_class.new(
        { "name" => "s", "windows" => windows, "startup_window" => window }.
          merge(yaml.transform_keys(&:to_s))
      ).tap do |project|
        allow(project).to receive(:tmux_config).
          and_return("base-index" => "1", "pane-base-index" => "0")
      end
    end

    [
      "a.b", ".a", "a.", "=w", "@x", "+x", "-1", "!", "^", "$", "+", "-",
      "{start}", "{last}", "C#", "a\\b", "{best}x", "{exact}x", "{current}"
    ].each do |window|
      it "selects #{window} by its index" do
        project = project_starting_in(window)

        expect(project.startup_window.shellsplit).to eq(["s:2"])
        expect(project.tmux_startup_pane_command).to end_with("-t s:2.0")
      end
    end

    ["editor", "a:b", "!x", "$x", "a b", "{x}", "~", "a=b"].each do |window|
      it "selects #{window} by name" do
        expect(project_starting_in(window).startup_window.shellsplit).
          to eq(["s:#{window}"])
      end
    end

    ["'a.b'", '"a.b"', "a\\.b"].each do |quoted|
      it "selects a.b given as #{quoted} by its index" do
        project = project_starting_in("a.b", startup_window: quoted)

        expect(project.startup_window.shellsplit).to eq(["s:2"])
      end
    end

    # A final "\;" is read as ";" once, in the value and in each window name
    ["a.\\\\;", "'a.\\\\;'"].each do |value|
      it "tells apart names that differ in backslashes, given #{value}" do
        windows = ["beg", "a.\\;", "a.\\\\;"].map { |name| { name => "vim" } }
        project = project_starting_in(
          "a", windows: windows, startup_window: value
        )

        expect(project.startup_window.shellsplit).to eq(["s:3"])
      end
    end

    # Projects use digits as an index, which tmux tries before a name
    ["1", 1].each do |index|
      it "leaves #{index.inspect} to tmux, even if a window has that name" do
        project = project_starting_in("1", startup_window: index)

        expect(project.startup_window.shellsplit).to eq(["s:1"])
      end
    end

    it "selects the first of several windows with the same name" do
      windows = ["logs", "web", "web"].map { |name| { name => "vim" } }
      project = project_starting_in("web", windows: windows)

      expect(project.startup_window.shellsplit).to eq(["s:2"])
      expect(project.tmux_startup_pane_command).to end_with("-t s:2.0")
    end

    it "keeps a value that names no configured window" do
      project = project_starting_in("web", startup_window: "!")

      expect(project.startup_window.shellsplit).to eq(["s:!"])
    end
  end

  describe "#startup_pane" do
    context "with startup pane configured" do
      it "returns the configured pane target" do
        project.yaml["startup_pane"] = 1

        expect(project.startup_pane).to eq("sample:0.1")
      end
    end

    context "with startup pane unset" do
      it "returns the first pane in the startup window" do
        project.yaml["startup_pane"] = nil

        expect(project.startup_pane).to eq("sample:0.0")
      end
    end

    context "with startup pane blank" do
      it "treats the pane as unset" do
        project.yaml["startup_pane"] = ""

        expect(project.startup_pane).to eq("sample:0.0")
      end
    end
  end

  describe "#window" do
    it "gets the window and index for tmux" do
      expect(project.window(1)).to eq "sample:1"
    end

    context "with append set" do
      it "excludes the session name" do
        Tmuxinator::Project.any_instance.stub(tmux_has_session?: true)
        expect(project_with_append.window(1)).to eq ":1"
      end
    end
  end

  describe "#name?" do
    context "name is present" do
      it "returns true" do
        expect(project.name?).to be_truthy
      end
    end
  end

  describe "#windows?" do
    context "windows are present" do
      it "returns true" do
        expect(project.windows?).to be_truthy
      end
    end
  end

  describe "#root?" do
    context "root are present" do
      it "returns true" do
        expect(project.root?).to be_truthy
      end
    end
  end

  describe "#send_keys" do
    context "no command for window" do
      it "returns empty string" do
        expect(project.send_keys("", 1)).to be_empty
      end
    end

    context "command for window is not empty" do
      it "returns the tmux command" do
        expect(project.send_keys("vim", 1)).to \
          eq "tmux -f ~/.tmux.mac.conf -L foo send-keys -t sample:1 vim C-m"
      end
    end
  end

  describe "#send_pane_command" do
    context "no command for pane" do
      it "returns empty string" do
        expect(project.send_pane_command("", 0, 0)).to be_empty
      end
    end

    context "command for pane is not empty" do
      it "returns the tmux command" do
        expect(project.send_pane_command("vim", 1, 0)).to \
          eq "tmux -f ~/.tmux.mac.conf -L foo send-keys -t sample:1 vim C-m"
      end
    end
  end

  describe "#deprecations" do
    context "without deprecations" do
      it "is empty" do
        expect(project.deprecations).to be_empty
      end
    end

    context "with deprecations" do
      it "is not empty" do
        expect(project_with_deprecations.deprecations).to_not be_empty
      end
    end

    context "with a deprecated option" do
      let(:windows) { [{ "editor" => "vim" }] }

      {
        "rbenv" => :RBENVRVM_DEP_MSG,
        "rvm" => :RBENVRVM_DEP_MSG,
        "cli_args" => :CLIARGS_DEP_MSG,
        "pre" => :PRE_DEP_MSG,
        "post" => :POST_DEP_MSG
      }.each do |option, message|
        it "reports the deprecation of #{option}" do
          deprecated = Tmuxinator::Project.new(
            "name" => "t", option => "x", "windows" => windows
          )

          expect(deprecated.deprecations).to eq(
            [Tmuxinator::Project.const_get(message)]
          )
        end

        it "reports the deprecation of #{option} with wemux" do
          deprecated = Tmuxinator::Project.new(
            "name" => "t", option => "x", "windows" => windows,
            "tmux_command" => "wemux"
          )

          expect(deprecated.deprecations).to eq(
            [
              Tmuxinator::Project.const_get(message),
              Tmuxinator::Project::WEMUX_DEP_MSG
            ]
          )
        end
      end
    end

    context "with tmux_command set to wemux" do
      it "reports the wemux deprecation" do
        expect(wemux_project.deprecations).to include(
          Tmuxinator::Project::WEMUX_DEP_MSG
        )
      end
    end

    context "with the deprecated tabs option and no windows" do
      let(:tabs_only_project) do
        Tmuxinator::Project.new(
          "name" => "t",
          "tabs" => [{ "editor" => "vim" }]
        )
      end

      it "reports the tabs deprecation without raising" do
        expect(tabs_only_project.deprecations).to include(
          Tmuxinator::Project::TABS_DEP_MSG
        )
      end
    end
  end

  describe "#commands" do
    let(:window) { project.windows.keep_if { |w| w.name == "shell" }.first }

    it "splits commands into an array" do
      commands = [
        "tmux -f ~/.tmux.mac.conf -L foo send-keys -t sample:1 git\\ pull C-m",
        "tmux -f ~/.tmux.mac.conf -L foo send-keys -t sample:1 git\\ merge C-m"
      ]
      expect(window.commands).to eq(commands)
    end
  end

  describe "#pre" do
    subject(:pre) { project.pre }

    context "pre in yaml is string" do
      before { project.yaml["pre"] = "mysql.server start" }

      it "returns the string" do
        expect(pre).to eq("mysql.server start")
      end
    end

    context "pre in yaml is Array" do
      before do
        project.yaml["pre"] = [
          "mysql.server start",
          "memcached -d"
        ]
      end

      it "puts each command on its own line" do
        expect(pre).to eq("mysql.server start\nmemcached -d")
      end
    end
  end

  describe "#post" do
    subject(:post) { project.post }

    context "post in yaml is string" do
      before { project.yaml["post"] = "mysql.server stop" }

      it "returns the string" do
        expect(post).to eq("mysql.server stop")
      end
    end

    context "post in yaml is Array" do
      before do
        project.yaml["post"] = [
          "mysql.server stop",
          "killall memcached"
        ]
      end

      it "puts each command on its own line" do
        expect(post).to eq("mysql.server stop\nkillall memcached")
      end
    end
  end

  describe "#tmux_attach_inside_command" do
    before { allow(Tmuxinator::Config).to receive_messages(version: 3.8) }

    it "compares the client's socket with the project server's socket" do
      command = project.tmux_attach_inside_command

      expect(command).to include(
        "tmux -f ~/.tmux.mac.conf -L foo display-message -p " \
        "'\#{socket_path}' 2>/dev/null"
      )
      expect(command).to include('[ "$tmux_socket" != "${TMUX%,*,*}" ]')
      expect(command).not_to include("${TMUX%%,*}")
    end

    it "prints the attach hint with printf so escaping survives" do
      command = project.tmux_attach_inside_command

      expect(command).to include("then printf '%s\\n' ")
      expect(command).not_to include("then echo ")
    end

    it "switches the current client when the project uses its server" do
      command = project.tmux_attach_inside_command

      expect(command).to include(
        "else tmux -f ~/.tmux.mac.conf -L foo -u switch-client -t sample; fi"
      )
    end

    it "says how to attach when the session is on another server" do
      hint = project.tmux_attach_inside_command.shellsplit.join(" ")

      expect(hint).to include("started on another tmux server")
      expect(hint).to include(
        "TMUX= tmux -f ~/.tmux.mac.conf -L foo attach-session -t sample"
      )
    end

    it "is the branch the script runs inside tmux" do
      rendered = project.render

      expect(rendered).to include(
        "if [ -z \"$TMUX\" ]; then\n" \
        "    tmux -f ~/.tmux.mac.conf -L foo -u attach-session -t sample\n" \
        "  else\n    #{project.tmux_attach_inside_command}\n  fi"
      )
    end
  end

  describe "#attach?" do
    context "attach is true in yaml" do
      before { project.yaml["attach"] = true }

      it "returns true" do
        expect(project.attach?).to be_truthy
      end
    end

    context "attach is not defined in yaml" do
      it "returns true" do
        expect(project.attach?).to be_truthy
      end
    end

    context "attach is false in yaml" do
      before { project.yaml["attach"] = false }
      it "returns false" do
        expect(project.attach?).to be_falsey
      end
    end

    context "attach is true in yaml, but command line forces detach" do
      before { project_with_force_attach.yaml["attach"] = true }

      it "returns false" do
        expect(project_with_force_detach.attach?).to be_falsey
      end
    end

    context "attach is false in yaml, but command line forces attach" do
      before { project_with_force_detach.yaml["attach"] = false }

      it "returns true" do
        expect(project_with_force_attach.attach?).to be_truthy
      end
    end
  end

  describe "tmux_new_session_command" do
    let(:command) { "#{executable} new-session -d -s #{session} -n #{window}" }
    let(:executable) { project.tmux }
    let(:session) { project.name }
    let(:window) { project.windows.first.name }

    context "when first window has a name" do
      it "returns command to start a new detached session" do
        expect(project.tmux_new_session_command).to eq command
      end
    end

    context "when first window is nameless" do
      let(:project) { nameless_window_project }
      let(:command) { "#{project.tmux} new-session -d -s #{project.name} " }

      it "returns command to for new detached session without a window name" do
        expect(project.tmux_new_session_command).to eq command
      end
    end

    context "with session environment variables" do
      let(:environment) do
        { "PROJECT" => "/home/me/dev/ensemble", "MODE" => "dev" }
      end

      before do
        project.yaml["environment"] = environment
        allow(project).to receive_messages(
          tmux_version: 3.2, server_version: 3.2
        )
      end

      it "adds an option for each variable after the session name" do
        expect(project.tmux_new_session_command.shellsplit).to eq(
          executable.shellsplit + [
            "new-session", "-d", "-s", session, "-e",
            "PROJECT=/home/me/dev/ensemble", "-e", "MODE=dev", "-n", window,
          ]
        )
      end

      it "escapes the assignment for tmux and the shell" do
        environment["LITERAL"] = "a 'quote' $HOME #S;"
        argument = "LITERAL=a 'quote' $HOME #S\\;"

        expect(project.tmux_new_session_command).
          to include("-e #{argument.shellescape} ")
      end

      it "preserves a backslash before a trailing semicolon" do
        environment["LITERAL"] = "a\\;"

        expect(project.tmux_new_session_command.shellsplit).
          to include("LITERAL=a\\\\;")
      end

      it "converts numbers, booleans, and null to strings" do
        environment.merge!("COUNT" => 3, "ENABLED" => false, "EMPTY" => nil)

        expect(project.tmux_new_session_command.shellsplit).
          to include("COUNT=3", "ENABLED=false", "EMPTY=")
      end

      ["", "MODE=dev"].each do |name|
        it "rejects the invalid environment variable name #{name.inspect}" do
          environment[name] = "value"

          expect { project.tmux_new_session_command }.to raise_error(
            "Your project file's 'environment' has an invalid name: " \
            "#{name.inspect}"
          )
        end
      end

      { "list" => ["a"], "mapping" => { "a" => "b" } }.each do |type, value|
        it "rejects a #{type} as an environment variable value" do
          environment["MODE"] = value

          expect { project.tmux_new_session_command }.to raise_error(
            "Your project file's 'environment' has an invalid value for " \
            '"MODE": expected a scalar.'
          )
        end

        it "rejects a #{type} as an environment variable value on tmux 3.1" do
          environment["MODE"] = value
          allow(project).to receive_messages(
            tmux_version: 3.1, server_version: 3.1, tmux_has_session?: false
          )

          expect { project.render }.to raise_error(
            "Your project file's 'environment' has an invalid value for " \
            '"MODE": expected a scalar.'
          )
        end
      end

      it "omits the options and warns in the script on a tmux 3.1 client" do
        allow(project).to receive_messages(tmux_version: 3.1)

        expect(project.tmux_new_session_command).to eq(command)
        expect(project.render).
          to include(project.environment_not_supported_warning)
      end

      it "omits the options and warns in the script on a tmux 3.1 server" do
        allow(project).to receive_messages(server_version: 3.1)

        expect(project.tmux_new_session_command).to eq(command)
        expect(project.render).
          to include(project.environment_not_supported_warning)
      end
    end

    context "with append set" do
      it "returns nothing" do
        Tmuxinator::Project.any_instance.stub(tmux_has_session?: true)
        expect(project_with_append.tmux_new_session_command).to be_nil
      end
    end
  end

  describe "tmux_kill_session_command" do
    let(:command) { "#{executable} kill-session -t #{session}" }
    let(:executable) { project.tmux }
    let(:session) { project.name }

    context "when first window has a name" do
      it "returns command to start a new detached session" do
        expect(project.tmux_kill_session_command).to eq command
      end
    end
  end

  describe "::load" do
    let(:path) { File.expand_path("../../fixtures/sample.yml", __dir__) }
    let(:options) { {} }

    it "should raise if the project file doesn't parse" do
      bad_yaml = <<-Y
      name: "foo"
        subkey:
      Y
      expect(File).to receive(:binread).with(path) { bad_yaml }
      expect do
        described_class.load(path, options)
      end.to raise_error RuntimeError, /\AFailed to parse config file: .+\z/
    end

    it "should return an instance of the class if the file loads" do
      expect(described_class.load(path, options)).to be_a Tmuxinator::Project
    end
  end

  describe "::parse_settings" do
    let(:args) { ["one", "two=three", "four=five=six"] }

    it "returns settings in a hash" do
      expect(described_class.parse_settings(args)["two"]).to eq("three")
    end

    it "removes settings from args" do
      described_class.parse_settings(args)
      expect(args).to eq(["one"])
    end

    it "handles equals signs in values" do
      expect(described_class.parse_settings(args)["four"]).to eq("five=six")
    end
  end

  describe "#validate!" do
    it "should raise if there are no windows defined" do
      nowindows_project = FactoryBot.build(:nowindows_project)
      expect do
        nowindows_project.validate!
      end.to raise_error RuntimeError, %r{should.include.some.windows}
    end

    it "should raise if there is not a project name" do
      expect do
        noname_project.validate!
      end.to raise_error RuntimeError, %r{didn't.specify.a.'project_name'}
    end
  end

  describe "#pane_titles" do
    before do
      allow(project).to receive(:tmux).and_return "tmux"
    end

    context "pane_titles not enabled" do
      before { project.yaml["enable_pane_titles"] = false }

      it "returns false" do
        expect(project.enable_pane_titles?).to be false
      end
    end

    context "pane_titles enabled" do
      before { project.yaml["enable_pane_titles"] = true }

      it "returns true" do
        expect(project.enable_pane_titles?).to be true
      end
    end

    context "pane_title_position not configured" do
      before { project.yaml["pane_title_position"] = nil }

      it "configures a default position of top" do
        expect(project.tmux_set_pane_title_position("x")).to eq(
          "tmux set-window-option -t x pane-border-status top"
        )
      end
    end

    context "pane_title_position configured" do
      before { project.yaml["pane_title_position"] = "bottom" }

      it "configures a position of bottom" do
        expect(project.tmux_set_pane_title_position("x")).to eq(
          "tmux set-window-option -t x pane-border-status bottom"
        )
      end
    end

    context "pane_title_position invalid" do
      before { project.yaml["pane_title_position"] = "other" }

      it "configures the default position" do
        expect(project.tmux_set_pane_title_position("x")).to eq(
          "tmux set-window-option -t x pane-border-status top"
        )
      end
    end

    context "pane_title_format not configured" do
      before { project.yaml["pane_title_format"] = nil }

      it "configures a default format" do
        resp = ""\
          "tmux set-window-option -t x pane-border-format"\
          " \"\#{pane_index}: \#{pane_title}\""
        expect(project.tmux_set_pane_title_format("x")).to eq(resp)
      end
    end

    context "pane_title_format configured" do
      before { project.yaml["pane_title_format"] = " [ #T ] " }

      it "configures the provided format" do
        expect(project.tmux_set_pane_title_format("x")).to eq(
          'tmux set-window-option -t x pane-border-format " [ #T ] "'
        )
      end
    end

    # The format tmux receives for a configured pane_title_format
    def border_format(value)
      project.yaml["pane_title_format"] = value
      command = project.tmux_set_pane_title_format("x")
      argument = command.split("pane-border-format ", 2).last
      IO.popen(["/bin/sh", "-c", "printf '%s' #{argument}"], &:read)
    end

    context "pane_title_format and the shell" do
      it "passes shell syntax on as written" do
        Dir.mktmpdir do |directory|
          marker = "#{directory}/ran"
          ["$(touch #{marker})", "`touch #{marker}`", "\"; touch #{marker}; \"",
           "$HOME \\ !"].each do |value|
            expect(border_format(value)).to eq value
          end
          expect(File.exist?(marker)).to be false
        end
      end
    end

    context "pane_title_format and tmux formats" do
      before { allow(project).to receive(:tmux_version).and_return(3.4) }

      [
        "\#{pane_index}: \#{pane_title}", "#[fg=green]#T#[default] ##",
        "\#{?pane_active,#[bold]\#{pane_title}#,x#},-}", "\#{=-10:pane_title}",
        "\#{b:pane_current_path} \#{@note} \#{status-left}",
        "\#{?\#{==:\#{host},a},a,b}"
      ].each do |value|
        it "keeps #{value} as a format" do
          expect(border_format(value)).to eq value
        end
      end

      {
        "#(id)" => "##(id)",
        "a #[fg=red]#(id)" => "a #[fg=red]##(id)",
        "\#{E:pane_current_path}" => "#\#{E:pane_current_path}",
        "\#{T:@a}" => "#\#{T:@a}",
        "\#{s/a/b/:pane_title}" => "#\#{s/a/b/:pane_title}",
        "\#{e|+:1,2}" => "#\#{e|+:1,2}",
        "\#{?#(id),a,b}" => "#\#{?##(id),a,b}",
        "###(id)" => "######(id)",
      }.each do |value, shown|
        it "shows #{value} as written" do
          expect(border_format(value)).to eq shown
        end
      end
    end

    context "invalid pane_title_position" do
      it "prints the warning without running the value" do
        project.yaml["pane_title_position"] = "$(echo ran)`echo ran`%s"

        script = project.pane_title_position_not_valid_warning

        expect(IO.popen(["/bin/sh", "-c", script], &:read)).
          to include "'??echo ran??echo ran??s'"
      end
    end

    {
      pane_title_position_not_valid_warning:
        "WARNING: The specified pane title position 'middle' is not valid. " \
        "Please choose one of: top, bottom, or off.",
      pane_titles_not_supported_warning:
        "WARNING: You have enabled pane titles in your configuration, but " \
        "the feature is not supported by your version of tmux.\nPlease " \
        "consider upgrading to a version that supports it (tmux >=2.6).",
    }.each do |warning, text|
      context "color of #{warning}" do
        let(:yellow) { "\e[1m\e[33m#{text}\e[0m\n" }
        let(:terminal) { true }
        let(:output) do
          script = project.public_send(warning)
          IO.popen(["/bin/sh", "-c", script], &:read)
        end

        def stub_env(name, value)
          allow(ENV).to receive(:[]).with(name).and_return(value)
        end

        before do
          project.yaml["pane_title_position"] = "middle"
          allow($stdout).to receive(:tty?).and_return(terminal)
          allow(ENV).to receive(:[]).and_call_original
          stub_env("TERM", "xterm")
          stub_env("NO_COLOR", nil)
        end

        it "is yellow on a terminal" do
          expect(output).to eq yellow
        end

        it "is yellow with an empty NO_COLOR" do
          stub_env("NO_COLOR", "")

          expect(output).to eq yellow
        end

        it "is off with NO_COLOR" do
          stub_env("NO_COLOR", "1")

          expect(output).to eq "#{text}\n"
        end

        it "is off with TERM=dumb" do
          stub_env("TERM", "dumb")

          expect(output).to eq "#{text}\n"
        end

        context "when the output is not a terminal" do
          let(:terminal) { false }

          it "is off" do
            expect(output).to eq "#{text}\n"
          end
        end
      end
    end
  end
end
