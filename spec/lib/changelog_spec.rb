# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "../../tasks/changelog"

describe Changelog do
  let(:root) { Dir.mktmpdir }
  let(:changelog) { described_class.new(root) }
  let(:released) { "## 1.0.0\n### Fixes\n-  Odd   spacing \r\n\n## 0.9\n- x" }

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
                    "changelog.d/a.misc.md" => "- A\n\n### Fixes\n- B\n"
    it_behaves_like "a refusal", /unknown heading/,
                    "CHANGELOG.md" => "## Unreleased\n### Other\n- A\n"
    it_behaves_like "a refusal", /unexpected line/,
                    "CHANGELOG.md" => "## Unreleased\n- No category\n"
    it_behaves_like "a refusal", /only have one/,
                    "CHANGELOG.md" => "## 1.0.0\n\n## Unreleased\n"
    it_behaves_like "a refusal", /already has/,
                    { "changelog.d/a.misc.md" => "- A\n" }, "1.0.0"
    it_behaves_like "a refusal", /nothing to release/, {}
    it_behaves_like "a refusal", /expected a version/,
                    { "changelog.d/a.misc.md" => "- A\n" }, ""
  end
end
