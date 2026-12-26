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

  VERSION = /\d+\.\d+\.\d+(?:\.[0-9A-Za-z]+)*/.freeze

  def initialize(root)
    @path = File.join(root, "CHANGELOG.md")
    @directory = File.join(root, "changelog.d")
  end

  # Raises Error if anything waiting for a release is malformed
  def check
    pending
  end

  def release(version)
    unless version =~ /\A#{VERSION}\z/
      raise Error, "expected a version such as 1.2.3, got #{version.inspect}"
    end

    text, preamble, rest, entries, files = pending
    if text.lines.any? { |line| line.split == ["##", version] }
      raise Error, "CHANGELOG.md already has a #{version} section"
    end
    raise Error, "nothing to release" if entries.values.all?(&:empty?)

    section = section_for(version, entries)
    section += "\n" unless rest.empty?
    replace(preamble + section + rest)
    files.each { |file| File.delete(file) }
  end

  private

  # Returns the changelog, the text before and after the place for a new
  # section, the waiting entries by category and the files they came from
  def pending
    text = read(@path)
    preamble, unreleased, rest = split(text)
    entries = CATEGORIES.keys.map { |category| [category, []] }.to_h
    parse_entries(unreleased, entries, "the Unreleased section")
    files = fragments
    files.each { |file| parse_fragment(file, entries) }
    entries.each_value(&:uniq!)
    [text, preamble, rest, entries, files]
  end

  def read(path)
    text = File.binread(path).force_encoding(Encoding::UTF_8)
    raise Error, "#{path} is not valid UTF-8" unless text.valid_encoding?

    text
  end

  # Writes through a temporary file, so that a failure cannot truncate the
  # changelog
  def replace(text)
    temporary = "#{@path}.tmp"
    File.binwrite(temporary, text)
    File.chmod(File.stat(@path).mode, temporary)
    File.rename(temporary, @path)
  ensure
    File.delete(temporary) if File.exist?(temporary)
  end

  # Splits into the text before the first version, the lines under
  # "## Unreleased" and everything from the first released version on
  def split(text)
    lines = text.lines
    # Any level two heading, even after a byte order mark or a small indent
    headings = lines.each_index.select do |i|
      lines[i] =~ /\A\uFEFF? {0,3}##(?!#)/
    end
    unreleased = headings.select { |i| lines[i] =~ /\A## +Unreleased\s*\z/i }
    version = headings.detect { |i| lines[i] =~ /\A## +#{VERSION}\s*\z/ }
    first = headings.first || lines.size
    unless unreleased.empty? || unreleased == [first]
      raise Error, "CHANGELOG.md may only have one Unreleased section, " \
                   "above all versions"
    end
    unless unreleased.any? || first == (version || lines.size)
      raise Error, "CHANGELOG.md: expected \"## Unreleased\" or a version, " \
                   "got #{lines[first].rstrip.inspect}"
    end

    last = unreleased.any? ? version || lines.size : first
    [lines[0...first].join, lines[(first + 1)...last] || [], lines[last..].join]
  end

  # Adds the entries in lines to their categories. Without a category, each
  # group of entries needs a "### " heading that names one.
  def parse_entries(lines, entries, source, category = nil)
    headings = category.nil?
    entry = nil
    blank = ""
    # Only line endings go: two trailing spaces break a line in Markdown
    lines.map(&:chomp).each do |line|
      if line.strip.empty?
        blank += "\n"
        next
      end

      if headings && line.start_with?("### ")
        category = category_for_heading(line[4..].strip)
        entry = nil
      elsif category && line =~ /\A- .*\S/
        entries[category] << (entry = line.dup)
      elsif entry && line.start_with?("  ")
        entry << blank << "\n" << line
      else
        raise Error, "unexpected line in #{source}: #{line.inspect} (start " \
                     "each entry with \"- \" and indent the lines that " \
                     "continue it by two spaces)"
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

    lines = read(file).lines
    raise Error, "#{name} is empty" if lines.all? { |line| line.strip.empty? }

    parse_entries(lines, entries, name, category)
  end

  def section_for(version, entries)
    groups = CATEGORIES.map do |category, heading|
      next if entries[category].empty?

      "### #{heading}\n#{entries[category].join("\n")}\n"
    end
    "## #{version}\n#{groups.compact.join}"
  end
end
