# frozen_string_literal: true

require "spec_helper"
require "open3"

describe "Bash completion" do
  let(:script) do
    File.expand_path("../../../completion/tmuxinator.bash", __dir__)
  end
  let(:projects) do
    [
      "plain", "$(echo one)", "`echo two`", "$HOME", "*", "my project", "it's",
      'say "hi"', "back\\slash", "a;b"
    ]
  end

  # Completes "tmuxinator <words>" and returns the arguments that the shell
  # would pass on for each candidate inserted as the last word
  def complete(*words, setup: "")
    code = <<-'BASH'
      tmuxinator() {
        case "$1" in
          commands) printf '%s\n' new start ;;
          completions) printf '%s\n' "${PROJECTS}" ;;
        esac
      }
      source "$SCRIPT"
      COMP_WORDS=(tmuxinator "$@")
      COMP_CWORD=$#
      _tmuxinator
      last=${COMP_WORDS[COMP_CWORD]}
      case $last in [\"\']*) quote=${last:0:1} ;; *) quote= ;; esac
      for reply in ${COMPREPLY[@]+"${COMPREPLY[@]}"}; do
        eval "printf '%s\n' $quote$reply$quote"
      done
    BASH
    output, status = Open3.capture2(
      { "PROJECTS" => projects.join("\n"), "SCRIPT" => script },
      "bash", "--norc", "--noprofile", "-c", "#{setup}\n#{code}", "bash", *words
    )
    expect(status).to be_success
    output.split("\n")
  end

  it "offers commands and project names as written" do
    expect(complete("")).to eq(["new", "start"] + projects)
    expect(complete("pl")).to eq(["plain"])
  end

  it "offers project names as written after a command" do
    expect(complete("start", "")).to eq(projects)
  end

  # What has been typed of the word, and the name that it starts
  {
    "my" => "my project",
    "my\\ p" => "my project",
    "\\$H" => "$HOME",
    "$H" => "$HOME",
    "\"my p" => "my project",
    "'my p" => "my project",
    "\"$H" => "$HOME",
    "\"\\$H" => "$HOME",
    "'$H" => "$HOME",
    "\"it" => "it's",
    "'it" => "it's",
    "'it'\\''" => "it's",
    "\"say \\\"" => 'say "hi"',
    "\"back" => "back\\slash",
    "\"`" => "`echo two`",
  }.each do |typed, name|
    it "completes #{typed} to #{name}" do
      expect(complete("start", typed)).to eq([name])
    end
  end

  it "does not end a shell that stops at the first failing command" do
    setup = "set -eu; shopt -s inherit_errexit 2>/dev/null || :"

    expect(complete("pl", setup: setup)).to eq(["plain"])
    expect(complete("start", "pl", setup: setup)).to eq(["plain"])
    expect(complete("start", "none", setup: setup)).to eq([])
  end
end
