require "test_helper"

# Host apps only get the classes Tailwind finds in the gem's sources: tailwindcss-rails (v4) reads
# app/assets/tailwind/infotable/engine.css, Node builds use Infotable.tailwind_content_paths and the
# installer's v3 tailwind.config.js. Every gem file that writes Tailwind classes must be in all three.
class TailwindSourcesTest < ActiveSupport::TestCase
  ROOT = Infotable::Engine.root

  CLASS_FILES = (
    Dir[ROOT.join("{app/views/infotable,app/helpers/infotable,app/assets/javascripts/infotable/controllers,lib/infotable/formatters}/**/*.{rb,erb,js}").to_s] +
    [ ROOT.join("lib/infotable/themes.rb").to_s ]
  ).sort.freeze

  test "the class-bearing files include the helpers (batch button colours, drawer classes)" do
    assert_includes CLASS_FILES, ROOT.join("app/helpers/infotable/tables_helper.rb").to_s
  end

  test "engine.css @source covers every file with Tailwind classes" do
    css = ROOT.join("app/assets/tailwind/infotable/engine.css")
    sources = css.read.scan(/@source\s+"([^"]+)"/).flatten.map { File.expand_path(_1, css.dirname) }

    CLASS_FILES.each do |file|
      assert sources.any? { |source| file == source || file.start_with?("#{source}/") }, "engine.css does not scan #{file.delete_prefix("#{ROOT}/")}"
    end
  end

  test "Infotable.tailwind_content_paths covers every file with Tailwind classes" do
    scanned = Infotable.tailwind_content_paths.flat_map { Dir.glob(_1) }

    CLASS_FILES.each { |file| assert scanned.include?(file), "tailwind_content_paths does not scan #{file.delete_prefix("#{ROOT}/")}" }
  end

  test "the v3 tailwind.config.js template covers every file with Tailwind classes" do
    template = ROOT.join("lib/generators/infotable/install/templates/tailwind.config.js").read
    globs = template.scan(/path\.join\(infotableGemPath, '([^']+)'\)/).flatten.map { ROOT.join(_1).to_s }

    CLASS_FILES.each do |file|
      assert globs.any? { File.fnmatch?(_1, file, File::FNM_PATHNAME | File::FNM_EXTGLOB) }, "tailwind.config.js does not scan #{file.delete_prefix("#{ROOT}/")}"
    end
  end
end
