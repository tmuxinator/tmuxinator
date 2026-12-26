# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "../../tasks/changelog"

describe Changelog do
  let(:root) { Dir.mktmpdir }
  let(:changelog) { described_class.new(root) }
  let(:released) do
    "## 1.0.0\n### Fixes\n-  Odd   spacing \r\n\n## Misc\n- x\n## 0.9.0\n- y"
  end

  after { FileUtils.remove_entry(root) }

  def write(name, content)
    path = File.join(root, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, content)
  end

  def contents
    Dir.glob("**/*", base: root).sort.map do |name|
      path = File.join(root, name)
      [name, File.file?(path) && File.binread(path)]
    end
  end

  def result
    File.binread(File.join(root, "CHANGELOG.md")).force_encoding("UTF-8")
  end

  it "finds nothing malformed waiting in this repository" do
    expect { described_class.new(File.expand_path("../..", __dir__)).check }.
      not_to raise_error
  end

  describe "#release" do
    it "combines the files by category and keeps older text" do
      write "CHANGELOG.md", released
      write "changelog.d/README.md", "not an entry"
      write "changelog.d/b.fixes.md", "- Second fix\n  continued\n"
      write "changelog.d/a.fixes.md", "- First fix — ünicode\n"
      write "changelog.d/c.features.md", "- One\n- Two"

      changelog.release("1.1.0")

      expect(result).to eq(<<~SECTION + released)
        ## 1.1.0
        ### Features
        - One
        - Two
        ### Fixes
        - First fix — ünicode
        - Second fix
          continued

      SECTION
      expect(Dir.children(File.join(root, "changelog.d"))).to eq(["README.md"])
    end

    it "takes in the Unreleased section without duplicates" do
      write "CHANGELOG.md", <<~TEXT + released
        ## Unreleased
        ### Fixes
        - By hand,
          over two lines
        ### Misc
        - Also in a file
        ### Fixes
        - Another

      TEXT
      write "changelog.d/a.misc.md", "- Also in a file\n"
      write "changelog.d/b.fixes.md", "- From a file\n"

      changelog.release("1.1.0")

      expect(result).to eq(<<~SECTION + released)
        ## 1.1.0
        ### Fixes
        - By hand,
          over two lines
        - Another
        - From a file
        ### Misc
        - Also in a file

      SECTION
    end

    it "allows blank lines in entry files and under Unreleased" do
      write "CHANGELOG.md",
            "## Unreleased\n\n### Misc\n\n- A\n\n  more\n\n#{released}"
      write "changelog.d/a.fixes.md", "\n- B\n\n  more\n\n- C\n \n"

      changelog.release("1.1.0")

      expect(result).to eq(<<~SECTION + released)
        ## 1.1.0
        ### Fixes
        - B

          more
        - C
        ### Misc
        - A

          more

      SECTION
    end

    it "removes duplicates that differ only in line endings" do
      write "CHANGELOG.md",
            "## Unreleased\r\n### Misc\r\n- Same entry,\r\n  wrapped\r\n"
      write "changelog.d/a.misc.md", "- Same entry,\n  wrapped\n"

      changelog.release("1.1.0")

      expect(result).to eq("## 1.1.0\n### Misc\n- Same entry,\n  wrapped\n")
    end

    it "keeps entries that differ in whitespace, as in code spans" do
      write "CHANGELOG.md", released
      write "changelog.d/a.misc.md", "- Allow `a b`\n- Allow `a  b`\n"

      changelog.release("1.1.0")

      expect(result).
        to start_with("## 1.1.0\n### Misc\n- Allow `a b`\n- Allow `a  b`\n")
    end

    it "keeps trailing spaces, which break a line in Markdown" do
      write "CHANGELOG.md",
            "## Unreleased  \n### Misc  \n- A  \r\n  more  \n  \n#{released}"
      write "changelog.d/a.fixes.md", "- B  \n  more\n   \n"

      changelog.release("1.1.0")

      section = "## 1.1.0\n### Fixes\n- B  \n  more\n" \
                "### Misc\n- A  \n  more  \n\n"
      expect(result).to eq(section + released)
    end

    it "takes an indented ## line in an entry as part of its text" do
      older = "## 1.0.0\n- y\n  ## z\n"
      write "CHANGELOG.md",
            "## Unreleased\n### Misc\n- A\n  ## x\n   ## w\n\n#{older}"

      changelog.release("1.1.0")

      expect(result).
        to eq("## 1.1.0\n### Misc\n- A\n  ## x\n   ## w\n\n#{older}")
    end

    it "reads the files in name order, however they are listed" do
      write "CHANGELOG.md", released
      write "changelog.d/a.misc.md", "- A\n"
      write "changelog.d/b.misc.md", "- B\n"
      allow(Dir).to receive(:children).and_wrap_original do |original, path|
        original.call(path).sort.reverse
      end

      changelog.release("1.1.0")

      expect(result).to start_with("## 1.1.0\n### Misc\n- A\n- B\n")
    end

    it "keeps the text above the first version" do
      header = "# Changelog\n\nAll changes.\n\n"
      write "CHANGELOG.md",
            "#{header}## Unreleased\n### Misc\n- A\n\n#{released}"

      changelog.release("1.1.0")

      expect(result).to eq("#{header}## 1.1.0\n### Misc\n- A\n\n#{released}")
    end

    it "does not take dots in the version to match other characters" do
      write "CHANGELOG.md", "#{released}\n## 1.100\n"
      write "changelog.d/a.misc.md", "- A\n"

      changelog.release("1.1.0")

      expect(result).to start_with("## 1.1.0\n")
    end

    it "keeps the file mode" do
      write "CHANGELOG.md", released
      write "changelog.d/a.misc.md", "- A\n"
      File.chmod(0o640, File.join(root, "CHANGELOG.md"))

      changelog.release("1.1.0")

      mode = File.stat(File.join(root, "CHANGELOG.md")).mode
      expect(mode & 0o777).to eq(0o640)
    end

    it "leaves everything as it was when writing fails" do
      write "CHANGELOG.md", released
      write "changelog.d/a.misc.md", "- A\n"
      before = contents
      allow(File).to receive(:binwrite).and_wrap_original do |original, path, _|
        original.call(path, "partial")
        raise Errno::ENOSPC
      end

      expect { changelog.release("1.1.0") }.to raise_error(Errno::ENOSPC)
      expect(contents).to eq(before)
    end

    it "releases an Unreleased section without any files" do
      write "CHANGELOG.md", "## Unreleased\n### Misc\n- Note\n\n#{released}"

      changelog.release("1.1.0")

      expect(result).to eq("## 1.1.0\n### Misc\n- Note\n\n#{released}")
    end

    shared_examples "a refusal" do |message, files, version = "1.1.0"|
      it "changes nothing and reports #{message.inspect}" do
        write "CHANGELOG.md", released
        write "changelog.d/good.fixes.md", "- Good\n" unless files.empty?
        files.each { |name, content| write name, content }
        before = contents

        expect { changelog.release(version) }.
          to raise_error(Changelog::Error, message)
        expect(contents).to eq(before)
      end
    end

    it_behaves_like "a refusal", /categories/,
                    "changelog.d/a.fixed.md" => "- A\n"
    it_behaves_like "a refusal", /categories/, "changelog.d/a.md" => "- A\n"
    it_behaves_like "a refusal", /is empty/, "changelog.d/a.misc.md" => " \n"
    it_behaves_like "a refusal", /start each entry/,
                    "changelog.d/a.misc.md" => "A\n"
    it_behaves_like "a refusal", /start each entry/,
                    "changelog.d/a.misc.md" => "-  \n"
    it_behaves_like "a refusal", /start each entry/,
                    "changelog.d/a.misc.md" => "- A\n\n### Fixes\n- B\n"
    it_behaves_like "a refusal", /not valid UTF-8/,
                    "changelog.d/a.misc.md" => "- \xFF\n"
    it_behaves_like "a refusal", /only have one/,
                    "CHANGELOG.md" => "## Unreleased\n## Unreleased\n"
    ["## Misc", "##Unreleased", "## [Unreleased]"].each do |heading|
      it_behaves_like "a refusal", /unexpected line/,
                      "CHANGELOG.md" => "## Unreleased\n### Misc\n- A\n" \
                                        "#{heading}\n- B\n## 1.0.0\n"
    end
    ["## [Unreleased]", "## Unreleased:", "##Unreleased"].each do |heading|
      it_behaves_like "a refusal", /or a version/,
                      "CHANGELOG.md" => "#{heading}\n### Misc\n- A\n## 1.0.0\n"
    end
    ["\uFEFF## Unreleased", " ## Unreleased", "   ## Unreleased"].each do |line|
      it_behaves_like "a refusal", /or a version/,
                      "CHANGELOG.md" => "#{line}\n### Misc\n- A\n## 1.0.0\n"
    end
    it_behaves_like "a refusal", /unknown heading/,
                    "CHANGELOG.md" => "## Unreleased\n### Other\n- A\n"
    it_behaves_like "a refusal", /unexpected line/,
                    "CHANGELOG.md" => "## Unreleased\n- No category\n"
    it_behaves_like "a refusal", /only have one/,
                    "CHANGELOG.md" => "## 1.0.0\n\n## Unreleased\n"
    it_behaves_like "a refusal", /already has/,
                    { "changelog.d/a.misc.md" => "- A\n" }, "1.0.0"
    it_behaves_like "a refusal", /nothing to release/, {}
    ["", "v1.1.0", "1.1", "1.1.0 ", "1.1.0\n", "1.1.0-rc"].each do |version|
      it_behaves_like "a refusal", /expected a version/,
                      { "changelog.d/a.misc.md" => "- A\n" }, version
    end
  end
end
