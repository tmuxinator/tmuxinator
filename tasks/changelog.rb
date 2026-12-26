# frozen_string_literal: true

# Combines the files in changelog.d/ into a version section of CHANGELOG.md.
class Changelog
  Error = Class.new(StandardError)

  # File name category => CHANGELOG.md heading, in the order sections are listed
  CATEGORIES = {
    "security" => "Security",
    "dependencies" => "Third-party Dependencies",
    "features" => "Features",
    "enhancements" => "Enhancements",
    "fixes" => "Fixes",
    "misc" => "Misc",
    "tmux" => "tmux",
  }.freeze

  def initialize(root)
    @path = File.join(root, "CHANGELOG.md")
    @directory = File.join(root, "changelog.d")
  end

  # Raises Error if anything waiting for a release is malformed
  def check
    pending
  end

  def release(version)
    unless version =~ /\A\d+\.\d+\.\d+(\.[0-9A-Za-z]+)*\z/
      raise Error, "expected a version such as 1.2.3, got #{version.inspect}"
    end

    text, preamble, rest, entries, files = pending
    if text =~ /^## v?#{Regexp.escape(version)}[ \t\r]*$/
      raise Error, "CHANGELOG.md already has a #{version} section"
    end
    raise Error, "nothing to release" if entries.values.all?(&:empty?)

    section = section_for(version, entries)
    section += "\n" unless rest.empty?
    File.binwrite(@path, preamble + section + rest)
    files.each { |file| File.delete(file) }
  end

  private

  # Returns the changelog, the text before and after the place for a new
  # section, the waiting entries by category and the files they came from
  def pending
    text = read(@path)
    preamble, unreleased, rest = split(text)
    entries = CATEGORIES.keys.map { |category| [category, []] }.to_h
    parse_unreleased(unreleased, entries)
    files = fragments
    files.each { |file| parse_fragment(file, entries) }
    entries.each_value { |list| list.uniq! { |entry| entry.split.join(" ") } }
    [text, preamble, rest, entries, files]
  end

  def read(path)
    text = File.binread(path).force_encoding(Encoding::UTF_8)
    raise Error, "#{path} is not valid UTF-8" unless text.valid_encoding?

    text
  end

  # Splits into the text before the first version, the lines under
  # "## Unreleased" and everything from the first released version on
  def split(text)
    lines = text.lines
    first = lines.index { |line| line.start_with?("## ") } || lines.size
    headings = lines.each_index.select do |index|
      lines[index] =~ /\A## +Unreleased\s*\z/i
    end
    unless headings.empty? || headings == [first]
      raise Error, "CHANGELOG.md may only have one Unreleased section, " \
                   "above all versions"
    end

    last = first
    unless headings.empty?
      offset = lines.drop(first + 1).index { |line| line.start_with?("## ") }
      last = offset ? first + 1 + offset : lines.size
    end
    [lines[0...first].join, lines[(first + 1)...last] || [], lines[last..].join]
  end

  def parse_unreleased(lines, entries)
    category = entry = nil
    blank = ""
    lines.map(&:rstrip).each do |line|
      if line.empty?
        blank += "\n"
        next
      end

      if line.start_with?("### ")
        category = category_for_heading(line[4..].strip)
        entry = nil
      elsif category && line.start_with?("- ")
        entries[category] << (entry = line.dup)
      elsif entry && line.start_with?("  ")
        entry << blank << "\n" << line
      else
        raise Error, "unexpected line under Unreleased: #{line.inspect}"
      end
      blank = ""
    end
  end

  def category_for_heading(heading)
    CATEGORIES.key(heading) ||
      raise(Error, "unknown heading under Unreleased: #{heading.inspect}")
  end

  def fragments
    return [] unless File.directory?(@directory)

    names = Dir.children(@directory).sort
    names.reject! { |name| name == "README.md" || name.start_with?(".") }
    names.map { |name| File.join(@directory, name) }
  end

  def parse_fragment(file, entries)
    name = "changelog.d/#{File.basename(file)}"
    category = File.basename(file)[/\A[\w-]+\.([\w-]+)\.md\z/, 1]
    unless CATEGORIES.key?(category) && File.file?(file)
      raise Error, "#{name}: name it <description>.<category>.md, with one " \
                   "of these categories: #{CATEGORIES.keys.join(', ')}"
    end

    lines = read(file).rstrip.lines.map(&:rstrip)
    raise Error, "#{name} is empty" if lines.empty?

    unless lines.first.start_with?("- ") &&
           lines.all? { |line| line.start_with?("- ", "  ") }
      raise Error, "#{name}: start each entry with \"- \" and indent the " \
                   "lines that continue it by two spaces"
    end

    lines.slice_before { |line| line.start_with?("- ") }.each do |entry|
      entries[category] << entry.join("\n")
    end
  end

  def section_for(version, entries)
    groups = CATEGORIES.map do |category, heading|
      next if entries[category].empty?

      "### #{heading}\n#{entries[category].join("\n")}\n"
    end
    "## #{version}\n#{groups.compact.join}"
  end
end
