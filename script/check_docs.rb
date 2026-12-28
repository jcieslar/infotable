# Checks the Markdown docs (README.md, CONTRIBUTING.md, CHANGELOG.md, docs/*.md):
#
# - every ```ruby block parses (Prism). A block that is only a piece of a file, such as the body
#   of a class, still has to parse. Mark one that cannot as ```ruby fragment
# - every relative link points at a file that exists, and its #anchor at a heading of that file
#   (GitHub's anchors: lowercase, punctuation dropped, spaces as hyphens)
#
# Run it with `bundle exec ruby script/check_docs.rb`; test/lib/docs_test.rb runs it with the suite.
require "prism"

module CheckDocs
  ROOT = File.expand_path("..", __dir__)
  FILES = %w[README.md CONTRIBUTING.md CHANGELOG.md docs/*.md].freeze

  Block = Struct.new(:info, :code, :line)

  module_function

  def files
    FILES.flat_map { Dir.glob(File.join(ROOT, _1)) }.sort
  end

  # Problems as "path:line: message", and how many blocks and links were checked
  def run
    problems = []
    counts = Hash.new(0)
    files.each do |path|
      text = File.read(path)
      blocks(text).each do |block|
        next unless block.info.first == "ruby"
        next counts[:fragments] += 1 if block.info.include?("fragment")

        counts[:ruby] += 1
        Prism.parse(block.code).errors.each do |error|
          problems << "#{relative(path)}:#{block.line + error.location.start_line}: ruby block does not parse: #{error.message}"
        end
      end
      links(text).each do |target, line|
        counts[:links] += 1
        message = broken_link(path, target)
        problems << "#{relative(path)}:#{line}: #{message}" if message
      end
    end
    [ problems, counts ]
  end

  # Fenced code blocks: info string words, code, line of the opening fence
  def blocks(text)
    found = []
    open = nil
    text.each_line.with_index(1) do |line, number|
      if open.nil? && (fence = line[/\A\s*```+(.*)$/, 1])
        open = Block.new(fence.split, +"", number)
      elsif open && line.match?(/\A\s*```+\s*$/)
        found << open
        open = nil
      elsif open
        open.code << line
      end
    end
    found
  end

  # Lines outside code fences, with their numbers
  def prose_lines(text)
    in_fence = false
    text.each_line.with_index(1).filter_map do |line, number|
      if line.match?(/\A\s*```/)
        in_fence = !in_fence
        next
      end
      [ line, number ] unless in_fence
    end
  end

  # Relative link targets ([text](target)) outside code, with their line numbers
  def links(text)
    prose_lines(text).flat_map do |line, number|
      line.gsub(/`[^`]*`/, "").scan(/\]\(([^)\s]+)\)/).flatten
        .reject { _1.match?(%r{\A[a-z]+:}i) }
        .map { [ _1, number ] }
    end
  end

  def broken_link(path, target)
    file, anchor = target.split("#", 2)
    linked = file.empty? ? path : File.expand_path(file, File.dirname(path))
    return "link to a missing file: #{target}" unless File.exist?(linked)
    return if anchor.nil? || File.extname(linked) != ".md"
    return if anchors(linked).include?(anchor)

    "link to a missing heading: #{target}"
  end

  def anchors(path)
    @anchors ||= {}
    @anchors[path] ||= begin
      seen = Hash.new(0)
      prose_lines(File.read(path)).filter_map do |line, _|
        heading = line[/\A\#{1,6}\s+(.+?)\s*#*\s*$/, 1] or next
        slug = slug(heading)
        count = seen[slug]
        seen[slug] += 1
        count.zero? ? slug : "#{slug}-#{count}"
      end
    end
  end

  # GitHub's heading anchor: the heading's text (links and code as their text), lowercase, without
  # punctuation and symbols except - and _, spaces as hyphens
  def slug(heading)
    text = heading.gsub(/\[([^\]]*)\]\([^)]*\)/, '\1').delete("`")
    text.downcase.gsub(/[^\p{L}\p{M}\p{N}\p{Pc}\- ]/, "").tr(" ", "-")
  end

  def relative(path)
    path.delete_prefix("#{ROOT}/")
  end
end

if $PROGRAM_NAME == __FILE__
  problems, counts = CheckDocs.run
  puts problems
  puts "#{CheckDocs.files.size} files: #{counts[:ruby]} ruby blocks parsed (#{counts[:fragments]} fragments skipped), " \
       "#{counts[:links]} relative links checked, #{problems.size} problems"
  exit(problems.empty? ? 0 : 1)
end
