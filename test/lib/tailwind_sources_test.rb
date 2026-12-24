require "test_helper"

# Host apps only get the classes Tailwind finds in the gem's sources: tailwindcss-rails (4.3+) and
# `bin/rails infotable:tailwind_sources` import app/assets/tailwind/infotable/engine.css, a setup
# that lists its sources itself uses Infotable.tailwind_content_paths. Every gem file that writes
# Tailwind classes must be in both.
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

  # What `bin/rails infotable:tailwind_sources` leaves in an app whose root is a fresh directory:
  # the @import paths of app/assets/builds/tailwind/infotable.css. The block may prepare the app.
  def tailwind_sources_imports(task = -> { Rake::Task["infotable:tailwind_sources"].execute })
    Dir.mktmpdir do |app|
      yield Pathname(app) if block_given?
      capture_io { Rails.stub(:root, Pathname(app)) { task.call } }
      File.read("#{app}/app/assets/builds/tailwind/infotable.css").scan(/@import "([^"]+)";/).flatten
    end
  end

  def load_app_tasks
    require "rake"
    Rake::TaskManager.record_task_metadata = true # keeps descriptions, as `bin/rails -T` does
    Rails.application.load_tasks unless Rake::Task.task_defined?("infotable:tailwind_sources")
  end

  test "a host app gets infotable:tailwind_sources from the engine, listed with a description" do
    load_app_tasks

    assert_match(/without tailwindcss-rails/, Rake::Task["infotable:tailwind_sources"].comment)
  end

  test "infotable:tailwind_sources writes the import tailwindcss-rails writes for the engine" do
    load_app_tasks
    require "tailwindcss/engines" # a development dependency, not required in tests

    ours = tailwind_sources_imports
    assert_equal [ ROOT.join("app/assets/tailwind/infotable/engine.css").to_s ], ours
    assert_equal tailwind_sources_imports(-> { Tailwindcss::Engines.bundle }), ours
  end

  test "infotable:tailwind_sources replaces a file that points at another copy of the gem" do
    load_app_tasks

    imports = tailwind_sources_imports do |app|
      app.join("app/assets/builds/tailwind").mkpath
      app.join("app/assets/builds/tailwind/infotable.css").write(%(@import "/old/gems/infotable-1.7.1/app/assets/tailwind/infotable/engine.css";\n))
    end

    assert_equal [ ROOT.join("app/assets/tailwind/infotable/engine.css").to_s ], imports
  end
end
