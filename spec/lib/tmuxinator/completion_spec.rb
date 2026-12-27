# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

describe "Bash completion" do
  let(:script) do
    File.expand_path("../../../completion/tmuxinator.bash", __dir__)
  end
  let(:projects) do
    [
      "plain", "$(echo one)", "`echo two`", "$HOME", "*", "my project", "it's",
      'say "hi"', "back\\slash", "a;b",
      "~root", "kids'", "wow!"
    ]
  end

  # Completes "tmuxinator <words>" and returns the arguments that the shell
  # would pass on for each candidate. As readline does, a candidate replaces
  # what follows an open quote, which is then closed. A word that mixes quotes
  # is replaced only in part, which this does not model: nothing may be offered
  # for one.
  def complete(*words, setup: "")
    code = <<-'BASH'
      tmuxinator() {
        case "$1" in
          commands) printf '%s\n' new start ;;
          completions) if [[ $2 == start ]]; then printf '%s\n' "$PROJECTS"; fi ;;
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
    output.force_encoding(Encoding::UTF_8).split("\n")
  end

  it "offers commands and project names as written" do
    expect(complete("")).to eq(["new", "start"] + projects)
    expect(complete("pl")).to eq(["plain"])
  end

  it "offers project names as written after a command" do
    expect(complete("start", "")).to eq(projects)
  end

  it "completes paths for the project config option" do
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        Dir.mkdir("config")
        File.write("config/my project.yml", "")

        expect(complete("start", "-p", "./config/my")).
          to eq(["./config/my project.yml"])
        expect(complete("stop", "--project-config", "./config/my\\ p")).
          to eq(["./config/my project.yml"])
        expect(complete("debug", "--project-config", "=", "./config/my")).
          to eq(["./config/my project.yml"])
        expect(complete("s", "--project-config=./config/my")).
          to eq(["./config/my project.yml"])
        expect(complete("new", "-p", "./config/my")).to eq([])
      end
    end
  end

  # What has been typed of the word, and the name that it starts
  {
    "my" => "my project",
    "my\\ p" => "my project",
    "m\\y" => "my project",
    "\\m\\y\\ " => "my project",
    "\\$H" => "$HOME",
    "$H" => "$HOME",
    "\"my p" => "my project",
    "'my p" => "my project",
    "\"a" => "a;b",
    "'a" => "a;b",
    "back\\\\" => "back\\slash",
    "ki" => "kids'",
    "~r" => "~root",
    "\\~" => "~root",
    "w" => "wow!",
  }.each do |typed, name|
    it "completes #{typed} to #{name}" do
      expect(complete("start", typed)).to eq([name])
    end
  end

  # Within quotes these would need an escape, so none is offered
  [
    "\"$H", "'$H", "\"it", "'it", "\"say ", "'say ", "\"back", "'back", "\"`",
    "'`", "\"ki", "'ki", "\"w", "'w", "\"\\$H", "\"say \\\"", "'it'\\''"
  ].each do |typed|
    it "offers nothing for #{typed}" do
      expect(complete("start", typed)).to eq([])
    end
  end

  # readline would keep the start of these and insert the whole name after it
  ["my' '", "'my'\\ ", "\"my\"", "$'my"].each do |typed|
    it "offers nothing for #{typed}, which mixes quotes" do
      expect(complete("start", typed)).to eq([])
    end
  end

  # Bash reads back\s as backs, and 'back\s' as written
  context "with names that differ by a backslash" do
    let(:projects) { ["backslash", "back\\slash"] }

    {
      "back\\s" => ["backslash"],
      "back\\\\" => ["back\\slash"],
      "'back" => ["backslash"],
      "\"back\\s" => [],
      "back\\" => ["backslash", "back\\slash"],
    }.each do |typed, names|
      it "offers #{names} for #{typed}" do
        expect(complete("start", typed)).to eq(names)
      end
    end
  end

  # readline leaves "a\" for "a\ b" and "a\$c", and must get both again
  context "with names that go on with different escaped characters" do
    let(:projects) { ["a b", "a$c"] }

    it "offers them for the backslash that they share" do
      expect(complete("start", "a\\")).to eq(projects)
    end
  end

  context "with names that are not ASCII" do
    let(:projects) { ["café-a", "café-b", "my project-é"] }

    ["C", "C.UTF-8"].each do |locale|
      it "completes a partial word in the #{locale} locale" do
        setup = "export LC_ALL=#{locale}"

        expect(complete("start", "caf", setup: setup)).
          to eq(["café-a", "café-b"])
        expect(complete("start", "my\\ p", setup: setup)).
          to eq(["my project-é"])
      end

      # readline cannot extend a name rewritten in another form, such as $'...'
      it "inserts them as written in the #{locale} locale" do
        code = <<-'BASH'
          tmuxinator() { printf '%s\n' "$PROJECTS"; }
          source "$SCRIPT"
          COMP_WORDS=(tmuxinator start "") COMP_CWORD=2
          _tmuxinator
          printf '%s\n' "${COMPREPLY[0]}"
        BASH
        output, = Open3.capture2(
          { "PROJECTS" => "café-a", "SCRIPT" => script, "LC_ALL" => locale },
          "bash", "--norc", "--noprofile", "-c", code
        )

        expect(output.force_encoding(Encoding::UTF_8)).to eq("café-a\n")
      end
    end
  end

  # An unquoted words[0] is a file name pattern
  ["failglob", "nullglob"].each do |option|
    it "completes an argument with #{option} set" do
      setup = "shopt -s #{option}"

      expect(complete("start", "pl", setup: setup)).to eq(["plain"])
    end
  end

  it "does not end a shell that stops at the first failing command" do
    setup = "set -eu; shopt -s inherit_errexit 2>/dev/null || :"

    expect(complete("pl", setup: setup)).to eq(["plain"])
    expect(complete("start", "pl", setup: setup)).to eq(["plain"])
    expect(complete("start", "none", setup: setup)).to eq([])
  end
end
