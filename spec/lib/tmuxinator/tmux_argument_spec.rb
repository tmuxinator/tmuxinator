# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::TmuxArgument do
  describe ".escape" do
    {
      "a;" => "a\\;",
      ";" => "\\;",
      "a;;" => "a;\\;",
      "a\\;" => "a\\\\;",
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
      allow(project).to receive(:`).and_return("")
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
end
