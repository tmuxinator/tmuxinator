# frozen_string_literal: true

require "spec_helper"
require "open3"

describe "Bash completion" do
  let(:script) do
    File.expand_path("../../../completion/tmuxinator.bash", __dir__)
  end
  let(:projects) do
    ["plain", "$(echo one)", "`echo two`", "$HOME", "*"]
  end

  # Completes "tmuxinator <words>" and returns the candidates
  def complete(*words)
    code = <<-BASH
      tmuxinator() {
        case "$1" in
          commands) printf '%s\\n' new start ;;
          completions) printf '%s\\n' "${PROJECTS}" ;;
        esac
      }
      source #{script.shellescape}
      COMP_WORDS=(tmuxinator "$@")
      COMP_CWORD=$#
      _tmuxinator
      printf '%s\\n' "${COMPREPLY[@]}"
    BASH
    output, status = Open3.capture2(
      { "PROJECTS" => projects.join("\n") },
      "bash", "--norc", "--noprofile", "-c", code, "bash", *words
    )
    expect(status).to be_success
    output.split("\n")
  end

  # Candidates are split at spaces, as before
  let(:offered) { projects.join(" ").split }

  it "offers commands and project names as written" do
    expect(complete("")).to eq(["new", "start"] + offered)
    expect(complete("pl")).to eq(["plain"])
  end

  it "offers project names as written after a command" do
    expect(complete("start", "")).to eq(offered)
  end
end
