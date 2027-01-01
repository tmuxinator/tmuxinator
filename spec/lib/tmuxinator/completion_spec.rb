# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "open3"
require "pty"
require "timeout"
require "tmpdir"

module CompletionSpecHelpers
  def with_interactive_shell(env, *command, **options)
    PTY.spawn(env, *command, **options) do |output, input, pid|
      yield output, input
    ensure
      # Interactive zsh ignores TERM. Wait before PTY.spawn detaches the child.
      stop_interactive_shell(pid)
    end
  end

  def stop_interactive_shell(pid)
    begin
      Process.kill("KILL", pid)
    rescue Errno::ESRCH
      # The shell has already exited.
    end
    Process.wait(pid)
  rescue Errno::ECHILD
    # The shell has already been reaped.
  end
end

describe "Bash completion" do
  include CompletionSpecHelpers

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
  # for one. With readline_word, the replies cover only the text to insert.
  def complete(*words, setup: "", readline_word: nil)
    code = <<-'BASH'
      tmuxinator() {
        case "$1" in
          commands) printf '%s\n' new start ;;
          completions)
            case "$2" in
              start|delete|rm|d) printf '%s\n' "$PROJECTS" ;;
            esac
            ;;
        esac
      }
      source "$SCRIPT"
      COMP_WORDS=(tmuxinator "$@")
      COMP_CWORD=$#
      if [[ ${READLINE_WORD+x} ]]; then
        _tmuxinator tmuxinator "$READLINE_WORD" "${COMP_WORDS[COMP_CWORD-1]}"
      else
        _tmuxinator
      fi
      last=${COMP_WORDS[COMP_CWORD]}
      case $last in [\"\']*) quote=${last:0:1} ;; *) quote= ;; esac
      for reply in ${COMPREPLY[@]+"${COMPREPLY[@]}"}; do
        eval "printf '%s\n' $quote$reply$quote"
      done
    BASH
    env = {
      "PROJECTS" => projects.join("\n"),
      "SCRIPT" => script,
      "READLINE_WORD" => readline_word
    }
    output, status = Open3.capture2(
      env,
      "bash", "--norc", "--noprofile", "-c", "#{setup}\n#{code}", "bash", *words
    )
    expect(status).to be_success
    output.force_encoding(Encoding::UTF_8).split("\n")
  end

  def complete_split(line, *words, readline_word: nil)
    setup = "COMP_LINE=#{line.inspect}; COMP_POINT=${#COMP_LINE}"
    complete(*words, readline_word: readline_word, setup: setup)
  end

  it "offers nothing when completing the command word itself" do
    expect(complete(setup: "exec 2>&1")).to eq([])
    expect(complete(setup: "set -eu; exec 2>&1")).to eq([])
  end

  it "offers commands and project names as written" do
    expect(complete("")).to eq(["new", "start"] + projects)
    expect(complete("pl")).to eq(["plain"])
  end

  it "offers project names as written after a command" do
    expect(complete("start", "")).to eq(projects)
  end

  it "offers further project names only after delete and its aliases" do
    ["delete", "rm", "d"].each do |command|
      expect(complete(command, "plain", "pl")).to eq(["plain"])
    end
    expect(complete("start", "plain", "pl")).to eq([])
  end

  context "with project names that contain a colon" do
    let(:projects) { ["web:prod", "my app:prod"] }

    it "offers the part after a colon in the first project name after start" do
      expect(complete("start", "web:", readline_word: "")).to eq(["prod"])
      expect(complete("start", "web:p", readline_word: "p", setup: "set -eu")).
        to eq(["prod"])
      expect(complete("start", '"web:p', readline_word: "web:p")).
        to eq(["web:prod"])
      expect(complete("start", "web:p", readline_word: "web:p")).
        to eq(["web:prod"])
    end

    it "offers the part after a colon in the first word" do
      expect(complete("web:", readline_word: "")).to eq(["prod"])
    end

    it "offers the suffix when Bash splits a name without start" do
      expect(complete_split("tmuxinator web:p", "web", ":", "p",
                            readline_word: "p")).
        to eq(["prod"])
      expect(complete_split("tmuxinator web:", "web", ":", readline_word: "")).
        to eq(["prod"])
      expect(complete_split("tmuxinator web: p", "web", ":", "p",
                            readline_word: "p")).
        to eq([])
    end

    it "offers the part after a colon in a name with a space" do
      expect(complete("start", 'my\ app:p', readline_word: "p")).to eq(["prod"])
    end

    it "offers the part after a colon when Bash splits the word" do
      expect(complete_split("tmuxinator start web:", "start", "web", ":",
                            readline_word: "")).
        to eq(["prod"])
      expect(complete_split("tmuxinator start web:p", "start", "web", ":", "p",
                            readline_word: "p")).
        to eq(["prod"])
      expect(complete_split("tmuxinator delete a=b web:p", "delete",
                            "a", "=", "b", "web", ":", "p",
                            readline_word: "p")).
        to eq(["prod"])
    end
  end

  context "with a redirection after delete" do
    let(:projects) { ["alpha"] }

    it "enables default file completion for a redirection target" do
      setup = 'compopt() { printf "%s\n" "$@"; }'

      expect(complete("delete", "<", "./config/my", setup: setup)).
        to eq(["-o", "default"])
    end

    it "leaves redirection targets to file completion" do
      ["delete", "rm", "d"].each do |command|
        [">", ">>", "<", ">|", "&>"].each do |operator|
          expect(complete(command, operator, "al", readline_word: "al")).
            to eq([])
        end
        expect(complete(command, "2", ">", "al", readline_word: "al")).to eq([])
      end
    end
  end

  context "with project names that contain an equals sign or an at sign" do
    let(:projects) { ["a=b:c", "me@host", "my app=prod"] }

    it "offers the part after an equals sign" do
      expect(complete("start", "a=b", readline_word: "b", setup: "set -eu")).
        to eq(["b:c"])
      expect(complete("start", "a=", readline_word: "")).to eq(["b:c"])
      expect(complete("start", 'my\ app=p', readline_word: "p")).to eq(["prod"])
      expect(complete("start", '"a=b', readline_word: "a=b")).to eq(["a=b:c"])
    end

    it "offers the part starting at an at sign" do
      expect(complete("start", "me@h", readline_word: "@h")).to eq(["@host"])
    end

    it "offers the suffix when Bash splits the word" do
      expect(complete_split("tmuxinator start a=b", "start", "a", "=", "b",
                            readline_word: "b")).
        to eq(["b:c"])
      expect(complete_split("tmuxinator start a=", "start", "a", "=",
                            readline_word: "")).
        to eq(["b:c"])
      expect(complete_split("tmuxinator start a=b:", "start", "a", "=", "b",
                            ":", readline_word: "")).
        to eq(["c"])
      expect(complete_split("tmuxinator start me@h", "start", "me", "@", "h",
                            readline_word: "@h")).
        to eq(["@host"])
      expect(complete_split("tmuxinator start me@", "start", "me", "@",
                            readline_word: "@")).
        to eq(["@host"])
    end
  end

  context "with the cursor inside a word" do
    let(:projects) do
      ["test-app", "a=a-app", "a=bbbb", "éé-app", "a\u2003a-app"]
    end

    def complete_at(before, after, word, readline_word)
      setup = <<-BASH
        set -eu
        export LC_ALL=C.UTF-8
        COMP_LINE='tmuxinator start #{before}'
        case ${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]} in
          3.*|4.[0-2]) COMP_POINT=#{"tmuxinator start #{before}".bytesize} ;;
          *) COMP_POINT=${#COMP_LINE} ;;
        esac
        COMP_LINE+='#{after}'
      BASH
      complete("start", word, readline_word: readline_word, setup: setup)
    end

    it "offers the whole name when Readline keeps none of the prefix" do
      expect(complete_at("t", "est", "test", "t")).to eq(["test-app"])
      expect(complete_at("", "test", "test", "")).to eq(["test-app"])
      expect(complete_at("a", "=a", "a=a", "a")).to eq(["a=a-app"])
      expect(complete_at("é", "é", "éé", "é")).to eq(["éé-app"])
      expect(complete_at("a", "\u2003a", "a\u2003a", "a")).
        to eq(["a\u2003a-app"])
    end

    it "offers the suffix when Readline keeps part of the prefix" do
      expect(complete_at("a=b", "b", "a=bb", "b")).to eq(["bbbb"])
      expect(complete_at("a=a", "", "a=a", "a")).to eq(["a-app"])
      expect(complete_at("a=a\\\n", "", "a=a\\\n", "a\\\n")).to eq(["a-app"])
      expect(complete_at("a=a", " -n x", "a=a", "a")).to eq(["a-app"])
      expect(complete_at("a=a", ">log", "a=a", "a")).to eq(["a-app"])
    end
  end

  ["start", "debug"].each do |command|
    it "enables file completion for redirection targets after #{command}" do
      setup = 'compopt() { printf "%s\n" "$@"; }'

      expect(complete(command, ">", "al", readline_word: "al", setup: setup)).
        to eq(["-o", "default"])
    end
  end

  def read_bash_prompt(output)
    Timeout.timeout(5) do
      transcript = +""
      until transcript.match?(/(?:\A|\n)(?:READY|CONTINUE)> \z/)
        transcript << output.readpartial(4096)
      end
      transcript
    end
  end

  # Readline performs file completion and inserts the resulting text into the
  # command line. Check that Bash opens the redirect and passes the arguments.
  it "completes config and redirect paths in an interactive Bash session" do
    Dir.mktmpdir do |dir|
      paths = ["config/my project.yml", "home/my.yml", "onlydir/inside.yml"]
      paths.each do |path|
        FileUtils.mkdir_p(File.join(dir, File.dirname(path)))
        File.write(File.join(dir, path), "")
      end

      env = {
        "HOME" => File.join(dir, "home"),
        "INPUTRC" => "/dev/null",
        "TERM" => "dumb",
        "PS1" => "READY> ",
        "PS2" => "CONTINUE> ",
        "SCRIPT" => script
      }
      bash = ["bash", "--noprofile", "--norc", "-i"]
      with_interactive_shell(env, *bash, chdir: dir) do |output, input|
        read_bash_prompt(output)
        input.puts('tmuxinator() { echo "COMPLETED$(printf "<%s>" "$@")"; }')
        read_bash_prompt(output)
        input.puts('source "$SCRIPT"')
        read_bash_prompt(output)

        config = "./config/my project.yml"
        home_config = File.join(env.fetch("HOME"), "my.yml")
        {
          "delete < ./config/my\t" => "<delete>",
          "start -p ./config/my\t" => "<start><-p><#{config}>",
          "stop --project-config ./config/my\\ p\t" =>
            "<stop><--project-config><#{config}>",
          "start -p ~/my\t" => "<start><-p><#{home_config}>",
          "start -p onlyd\tins\t" => "<start><-p><onlydir/inside.yml>",
          "debug --project-config=./config/my\t" =>
            "<debug><--project-config=#{config}>",
          "debug --project-config=\"./config/my\t" =>
            "<debug><--project-config=#{config}>",
          "s --project-config='./config/my\t" =>
            "<s><--project-config=#{config}>"
        }.each do |command, args|
          input.puts("tmuxinator #{command}")
          expect(read_bash_prompt(output)).to include("COMPLETED#{args}")
        end

        input.puts("COMP_WORDBREAKS=${COMP_WORDBREAKS//=}")
        read_bash_prompt(output)
        input.puts("tmuxinator debug --project-config=./config/my\t")
        expect(read_bash_prompt(output)).
          to include("COMPLETED<debug><--project-config=#{config}>")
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

  # An unquoted array element would be a file name pattern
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
    expect(complete("delete", "plain", "pl", setup: setup)).to eq(["plain"])
    expect(complete("start", "plain", "pl", setup: setup)).to eq([])
  end
end

describe "Zsh completion" do
  include CompletionSpecHelpers

  let(:script) do
    File.expand_path("../../../completion/tmuxinator.zsh", __dir__)
  end
  let(:completion_setup) do
    <<~'ZSH'
      fpath=("$DIR" $fpath)
      autoload -Uz compinit
      compinit -D -u
    ZSH
  end

  before do
    skip "zsh is not installed" unless system("zsh", "-fc", "true")
  end

  def read_zsh_until(output, pattern)
    Timeout.timeout(15) do
      buffer = +""
      loop do
        match = pattern.match(buffer)
        break match if match

        buffer << output.readpartial(4096)
      end
    end
  end

  # Types the line and Tab in an interactive Zsh, and returns the command line
  def complete(line, files: [])
    Dir.mktmpdir do |dir|
      FileUtils.cp(script, File.join(dir, "_tmuxinator"))
      files.each { |name| File.write(File.join(dir, name), "") }
      rc = <<~'ZSH'
        PS1='READY> '
        unset zle_bracketed_paste
        tmuxinator() {
          case "$1" in
            commands)
              print -rl -- 'new:Create it' 'start:Start it' 'stop:Stop it' ;;
            completions)
              # Like the real command, accept exactly one argument
              (( $# == 2 )) && print -rl -- alpha web:prod 'back\slash' ;;
          esac
        }
        show() { print -r -- "<<$BUFFER>>"; BUFFER=; }
        zle -N show
        bindkey '^X' show
        bindkey '^I' complete-word
      ZSH
      File.write(File.join(dir, "rc"), rc + completion_setup)

      env = { "DIR" => dir, "TERM" => "dumb" }
      completed = nil
      zsh = ["zsh", "-f", "-i"]
      with_interactive_shell(env, *zsh, chdir: dir) do |output, input|
        input.puts('. "$DIR/rc"')
        read_zsh_until(output, /READY> /)
        input.write("#{line}\t\cX")
        completed = read_zsh_until(output, /<<(.*?)>>/m)[1]
      end
      completed
    end
  end

  it "completes a project name with a colon" do
    expect(complete("tmuxinator web")).to eq("tmuxinator web:prod ")
  end

  it "keeps a backslash in a project name" do
    expect(complete("tmuxinator back")).to eq("tmuxinator back\\\\slash ")
  end

  it "still completes commands" do
    expect(complete("tmuxinator ne")).to eq("tmuxinator new ")
  end

  it "completes project names after the aliases of stop and delete" do
    expect(complete("tmuxinator st al")).to eq("tmuxinator st alpha ")
    expect(complete("tmuxinator d al")).to eq("tmuxinator d alpha ")
  end

  it "completes project config paths for -p and --project-config" do
    {
      "tmuxinator start -p ./pro" => "tmuxinator start -p ./project.yml ",
      "tmuxinator s -p ./pro" => "tmuxinator s -p ./project.yml ",
      "tmuxinator stop -p ./pro" => "tmuxinator stop -p ./project.yml ",
      "tmuxinator st -p ./pro" => "tmuxinator st -p ./project.yml ",
      "tmuxinator debug -p ./pro" => "tmuxinator debug -p ./project.yml ",
      "tmuxinator start --project-config ./pro" =>
        "tmuxinator start --project-config ./project.yml ",
      "tmuxinator start --project-config=./pro" =>
        "tmuxinator start --project-config=./project.yml "
    }.each do |line, expected|
      expect(complete(line, files: ["project.yml"])).to eq(expected)
    end
  end

  it "completes further project names only after delete and its aliases" do
    expect(complete("tmuxinator delete alpha we")).
      to eq("tmuxinator delete alpha web:prod ")
    expect(complete("tmuxinator rm alpha we")).
      to eq("tmuxinator rm alpha web:prod ")
    expect(complete("tmuxinator start alpha we")).
      to eq("tmuxinator start alpha we")
    ["copy", "open", "edit"].each do |command|
      expect(complete("tmuxinator #{command} al")).
        to eq("tmuxinator #{command} alpha ")
      line = "tmuxinator #{command} alpha we"
      expect(complete(line)).to eq(line)
    end
  end

  context "with the Bash script loaded via bashcompinit" do
    let(:script) do
      File.expand_path("../../../completion/tmuxinator.bash", __dir__)
    end
    let(:completion_setup) do
      <<~'ZSH'
        autoload -Uz compinit bashcompinit
        compinit -D -u
        bashcompinit
        source "$DIR/_tmuxinator"
      ZSH
    end

    it "completes a project name after debug" do
      expect(complete("tmuxinator debug al")).to eq("tmuxinator debug alpha ")
    end

    it "completes further project names after delete" do
      expect(complete("tmuxinator delete alpha we")).
        to eq("tmuxinator delete alpha web:prod ")
    end
  end
end

describe "Fish completion" do
  before do
    skip "fish is not installed" unless system("fish", "-N", "-c", "true")
  end

  def complete(line, dir: Dir.pwd)
    script = File.expand_path("../../../completion/tmuxinator.fish", __dir__)
    code = <<~'FISH'
      # Do not pick up Fish's own completions for tmuxinator.
      set fish_complete_path /dev/null
      complete -e -c tmuxinator
      function tmuxinator
        switch "$argv"
          case commands
            printf '%s\n' start debug
          case 'completions start'
            printf '%s\n' alpha web:prod project
        end
      end
      source $argv[1]
      complete -C "tmuxinator $argv[2]"
    FISH
    output, status = Open3.capture2(
      "fish", "-N", "-c", code, script, line, chdir: dir
    )
    expect(status).to be_success
    output.lines.map { |s| s.split("\t").first.chomp }
  end

  it "completes commands and project names without a command" do
    expect(complete("sta")).to eq(["start"])
    expect(complete("al")).to eq(["alpha"])
    expect(complete("web:")).to eq(["web:prod"])
  end

  it "completes projects after aliases and further names only for delete" do
    %w[s st c cp e o d rm].each do |command|
      expect(complete("#{command} al")).to eq(["alpha"])
    end
    expect(complete("rm alpha web")).to eq(["web:prod"])
    expect(complete("copy alpha web")).not_to include("web:prod")
  end

  it "offers projects after options and their values" do
    [
      "start -a", "s --no-attach", "start -n work", "stop --name work",
      "debug --append", "start -p ./prod.yml", "st --project-config=file",
      "start -a --name=work --no-pre-window", "start -an work",
      "debug -ap ./prod.yml"
    ].each do |prefix|
      expect(complete("#{prefix} al")).to eq(["alpha"])
    end
  end

  it "offers neither projects nor files after a single project" do
    Dir.mktmpdir do |dir|
      FileUtils.touch(File.join(dir, "web.yml"))
      [
        "edit alpha", "start -n work alpha", "start -an work alpha"
      ].each do |prefix|
        expect(complete("#{prefix} web", dir: dir)).to be_empty
      end
    end
  end

  it "offers projects after an explicit value for --attach" do
    %w[start s debug].each do |command|
      expect(complete("#{command} --attach=false al")).to eq(["alpha"])
      expect(complete("#{command} --attach=true al")).to eq(["alpha"])
    end
  end

  it "suggests -ap only for commands that support -a" do
    %w[start s debug].each do |command|
      expect(complete("#{command} -a")).to include("-ap")
    end

    %w[stop st].each do |command|
      expect(complete("#{command} -a")).not_to include("-ap")
      expect(complete("#{command} -")).to include("-p", "--project-config")
    end
  end

  it "completes files instead of projects for the config path" do
    Dir.mktmpdir do |dir|
      FileUtils.touch(File.join(dir, "prod.yml"))
      [
        "start -p", "stop -p", "st -p", "st --project-config", "debug -p",
        "start -ap"
      ].each do |prefix|
        expect(complete("#{prefix} pro", dir: dir)).to eq(["prod.yml"])
      end
      expect(complete("s --project-config=./pro", dir: dir)).
        to eq(["--project-config=./prod.yml"])
    end
  end
end
