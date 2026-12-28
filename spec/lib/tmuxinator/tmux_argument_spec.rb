# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::TmuxArgument do
  describe ".escape" do
    {
      "a;" => "a\\;",
      ";" => "\\;",
      "a;;" => "a;\\;",
      "a\\;" => "a\\;",
      "a\\\\;" => "a\\\\;",
      "a; b" => "a; b",
      "a" => "a",
      "" => "",
    }.each do |value, argument|
      it "turns #{value.inspect} into #{argument.inspect}" do
        expect(described_class.escape(value)).to eq argument
      end
    end
  end

  describe "values ending in ';' in a project" do
    let(:yaml) do
      {
        "name" => "session;",
        "root" => "/tmp/root;",
        "pre_window" => "pre_window;",
        "enable_pane_titles" => true,
        "pane_title_format" => "format;",
        "on_project_start" => "hook;",
        "windows" => [
          { "single;" => "window command;" },
          { "split" => { "pre" => "pre;", "panes" => [{ "title;" => "one;" },
                                                      "two"] } },
        ],
      }
    end
    let(:project) { Tmuxinator::Project.new(yaml) }
    let(:script) { project.render }

    before do
      allow(Tmuxinator::Config).to receive(:version).and_return(3.0)
      allow(Tmuxinator::Util).to receive(:read_tmux).and_return([""])
    end

    # The arguments each tmux command in the script receives from the shell
    def tmux_arguments
      script.lines.map(&:strip).grep(/\Atmux /).flat_map(&:shellsplit)
    end

    it "escapes each of them for tmux" do
      expect(tmux_arguments).to include(
        "session\\;", "single\\;", "/tmp/root\\;", "window command\\;",
        "pre_window\\;", "pre\\;", "one\\;", "title\\;", "format\\;"
      )
    end

    it "leaves shell commands outside tmux arguments alone" do
      expect(script).to include("cd /tmp/root\\;\n")
      expect(script).to include("\nhook;\n")
    end
  end

  describe "startup window and pane selectors" do
    def selectors(startup_window, startup_pane = 1)
      project = Tmuxinator::Project.new(
        "name" => "sample",
        "startup_window" => startup_window,
        "startup_pane" => startup_pane,
        "windows" => [{ "editor" => nil }]
      )
      allow(Tmuxinator::Util).to receive(:read_tmux).and_return([""])

      [project.startup_window, project.startup_pane].map do |selector|
        words = selector.shellsplit
        expect(words.size).to eq 1
        words.first
      end
    end

    {
      "a name ending in ';'" =>
        ["editor;", ["sample:editor\\;", "sample:editor;.1"]],
      "a name already ending in a backslash and ';'" =>
        ["name\\;", ["sample:name\\;", "sample:name;.1"]],
      "a name with spaces" =>
        ["my window", ["sample:my window", "sample:my window.1"]],
      "a name quoted by hand" =>
        ["'my window'", ["sample:my window", "sample:my window.1"]],
      "a name with shell syntax" =>
        ["a&b", ["sample:a&b", "sample:a&b.1"]],
      "a name with an unmatched quote" =>
        ["it's", ["sample:it's", "sample:it's.1"]],
      "an index" => [2, ["sample:2", "sample:2.1"]],
    }.each do |description, (value, expected)|
      it "passes #{description} to tmux as one argument" do
        expect(selectors(value)).to eq expected
      end
    end

    context "when a configured name also reads as a shell-quoted value" do
      def selectors_for(names, value)
        project = Tmuxinator::Project.new(
          "name" => "sample",
          "startup_window" => value,
          "startup_pane" => value,
          "windows" => names.map { |n| { n => { "panes" => [{ n => "ls" }] } } }
        )
        allow(Tmuxinator::Util).to receive(:read_tmux).and_return([""])

        [project.startup_window, project.startup_pane].map do |selector|
          selector.shellsplit.join(" ")
        end
      end

      it "prefers the exact window name and pane title" do
        expect(selectors_for(["abc;", "a'b'c;"], "a'b'c;")).
          to eq ["sample:a'b'c\\;", "sample:a'b'c;.a'b'c\\;"]
      end

      it "prefers an exact name that is wrapped in quotes" do
        expect(selectors_for(["my window", "'my window'"], "'my window'")).
          to eq ["sample:'my window'", "sample:'my window'.'my window'"]
      end

      it "reads a configured name ending in '\;' as ';'" do
        expect(selectors_for(["name\\;"], "name\\;")).
          to eq ["sample:name\\;", "sample:name;.name\\;"]
      end
    end

    it "escapes a trailing ';' in the pane selector" do
      expect(selectors("editor", "title;").last).to eq "sample:editor.title\\;"
    end
  end

  describe "a captured pane path ending in ';'" do
    it "does not end the pane command with the ';'" do
      expect(Tmuxinator::Cli.new.cd_command("/a;")).to eq "cd /a\\;/"
    end
  end
end
