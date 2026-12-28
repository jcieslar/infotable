require "test_helper"
require_relative "../../script/check_docs"

# script/check_docs.rb: the docs' Ruby blocks parse, their links lead to a file and a heading, and
# docs/i18n.md names every group of texts
class DocsTest < ActiveSupport::TestCase
  test "the README, CONTRIBUTING, CHANGELOG and docs/ pass the docs check" do
    problems, = CheckDocs.run

    assert_empty problems, "bundle exec ruby script/check_docs.rb:\n#{problems.join("\n")}"
  end

  test "the check reports a Ruby block that does not parse and a link to a missing heading" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "guide.md")
      File.write(path, <<~MARKDOWN)
        # Guide

        ```ruby
        column :name, sortable: true
        <%= infotable :users_table %>
        ```

        ```ruby fragment
        <%= skipped %>
        ```

        See [the guide](#guide), [nowhere](#no-such-heading) and [a file](missing.md).
      MARKDOWN

      problems = CheckDocs.check(path)

      assert problems.any? { _1.start_with?("#{path}:5: ruby block does not parse") }, problems.inspect
      assert_includes problems, "#{path}:12: link to a missing heading: #no-such-heading"
      assert_includes problems, "#{path}:12: link to a missing file: missing.md"
      assert_empty problems.grep(/:9: |#guide\z/), "a fragment and a link to an existing heading pass"
    end
  end
end
