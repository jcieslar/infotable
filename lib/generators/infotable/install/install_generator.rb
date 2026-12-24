require "json"

module Infotable
  module Generators
    class InstallGenerator < Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      desc "Install InfoTable into your application"

      # tailwindcss-rails builds an engine's app/assets/tailwind/<engine>/engine.css from this version on
      TAILWINDCSS_RAILS_MINIMUM = Gem::Version.new("4.3.0")
      TAILWINDCSS_RAILS_ENTRY = "app/assets/tailwind/application.css"
      CSSBUNDLING_ENTRY = "app/assets/stylesheets/application.tailwind.css"

      # Tailwind is the app's build tool, not a dependency of the gem: find the app's Tailwind v4
      # build before changing anything
      def check_tailwind
        @tailwind = if (version = Gem.loaded_specs["tailwindcss-rails"]&.version)
          if version < TAILWINDCSS_RAILS_MINIMUM
            stop_install "tailwindcss-rails #{version} is too old",
              "InfoTable needs tailwindcss-rails #{TAILWINDCSS_RAILS_MINIMUM} or newer: older versions do not build",
              "the engine's Tailwind sources (app/assets/tailwind/infotable/engine.css), and before 4.0 they run Tailwind v3.",
              "Run: bundle update tailwindcss-rails"
          end
          stop_install "#{TAILWINDCSS_RAILS_ENTRY} not found", "Run: bin/rails tailwindcss:install" unless File.exist?(TAILWINDCSS_RAILS_ENTRY)
          say "✅ Found tailwindcss-rails #{version}", :green
          :tailwindcss_rails
        elsif (major = npm_tailwind_major)
          stop_install "Tailwind CSS v#{major} found in package.json", "InfoTable needs Tailwind CSS v4." if major < 4
          stop_install "#{CSSBUNDLING_ENTRY} not found", "Point your Tailwind build at it, as cssbundling-rails does (bin/rails css:install:tailwind)." unless File.exist?(CSSBUNDLING_ENTRY)
          say "✅ Found Tailwind CSS v#{major} in package.json", :green
          :npm
        else
          stop_install "Tailwind CSS v4 not found",
            "InfoTable needs Tailwind CSS v4 in your app, through one of:",
            "  bundle add tailwindcss-rails && bin/rails tailwindcss:install   (#{TAILWINDCSS_RAILS_MINIMUM} or newer)",
            "  Tailwind v4 from npm, e.g. cssbundling-rails: bin/rails css:install:tailwind"
        end
      end

      def detect_js_bundler
        @js_bundler = if File.exist?("config/importmap.rb")
          :importmap
        elsif File.exist?("esbuild.config.js") || package_json_has?("esbuild")
          :esbuild
        elsif File.exist?("vite.config.ts") || package_json_has?("vite")
          :vite
        elsif File.exist?("webpack.config.js") || package_json_has?("webpack")
          :webpack
        else
          :unknown
        end

        say "Detected JavaScript bundler: #{@js_bundler}", :green
      end

      def add_routes
        route 'mount Infotable::Engine => "/infotable"'
      end

      def create_infotable_directory
        empty_directory "app/infotable"
        create_file "app/infotable/.keep"
      end

      def setup_javascript
        case @js_bundler
        when :importmap
          setup_importmap
        when :esbuild, :webpack, :vite
          setup_bundler
        else
          say "⚠️  Could not detect JavaScript bundler. Please see manual setup instructions.", :yellow
        end
      end

      # The app's Tailwind entry file imports app/assets/builds/tailwind/infotable.css, which imports
      # the gem's engine.css. tailwindcss-rails writes that file on every build; with Tailwind from
      # npm, `bin/rails infotable:tailwind_sources` does.
      def setup_tailwind
        entry = @tailwind == :npm ? CSSBUNDLING_ENTRY : TAILWINDCSS_RAILS_ENTRY
        import = %(@import "../builds/tailwind/infotable";)
        content = File.read(entry)
        if content.include?(import)
          say "   ℹ️  InfoTable import already exists in #{entry}", :blue
        elsif content.match?(/@import\s+["']tailwindcss["'];?\s*\n/)
          inject_into_file entry, "#{import}\n", after: /@import\s+["']tailwindcss["'];?\s*\n/
        else
          prepend_to_file entry, "#{import}\n"
        end
        create_file "app/assets/builds/tailwind/infotable.css", Infotable.tailwind_sources_css, force: true if @tailwind == :npm
      end

      def create_initializer
        template "initializer.rb", "config/initializers/infotable.rb"
      end

      def show_post_install_message
        say "\n" + "=" * 60, :green
        say "✅ InfoTable installation complete!", :green
        say "=" * 60, :green
        say "\nNext steps:", :cyan
        say "1. Rebuild your assets:", :yellow

        if @js_bundler == :esbuild
          say "   npm run build", :green
        elsif @js_bundler == :webpack
          say "   npm run build", :green
        elsif @js_bundler == :vite
          say "   npm run build", :green
        end

        if @tailwind == :npm
          say "   npm run build:css", :green
          say "\n2. Rewrite app/assets/builds/tailwind/infotable.css before every Tailwind build (it holds the", :yellow
          say "   gem's path, so it is not committed), e.g. in package.json:", :yellow
          say %(   "build:css": "bin/rails infotable:tailwind_sources && tailwindcss -i ./#{CSSBUNDLING_ENTRY} ..."), :green
        else
          say "   bin/rails tailwindcss:build", :green
          say "\n2. Verify Tailwind CSS is loaded in your layout:", :yellow
          say "   Ensure your application layout includes:", :cyan
          say "   <%= stylesheet_link_tag \"tailwind\", \"data-turbo-track\": \"reload\" %>", :green
        end

        say "\n3. Restart your Rails server", :yellow
        say "4. Create your first table definition in app/infotable/", :yellow
        say "5. Use <%= infotable :your_table_name %> in your views", :yellow

        say "\n" + "=" * 60, :cyan
        say "💡 Important Notes:", :cyan
        say "=" * 60, :cyan
        say "• Tailwind scans the gem through @import \"../builds/tailwind/infotable\" in your Tailwind entry file", :green

        say "\n📖 Documentation: https://github.com/jcieslar/infotable", :cyan
      end

      private

      def setup_importmap
        say "Configuring for importmap...", :green
        # Importmap pins are handled by the engine's importmap.rb
      end

      def setup_bundler
        say "Configuring for #{@js_bundler}...", :green

        # Find the infotable gem path
        gem_path = find_gem_path

        case @js_bundler
        when :esbuild
          setup_esbuild(gem_path)
        when :webpack
          setup_webpack(gem_path)
        when :vite
          setup_vite(gem_path)
        else
          say "⚠️  Unknown bundler. Please configure manually.", :yellow
        end
      end

      def setup_esbuild(gem_path)
        # Check for required peer dependencies
        ensure_npm_dependencies

        # Add import for InfoTable controllers from asset paths
        if File.exist?("app/javascript/controllers/index.js")
          content = File.read("app/javascript/controllers/index.js")

          # Check if InfoTable controllers are already registered
          unless content.include?("infotable")
            # Check if application is already imported
            unless content.match?(/from\s+['"]\.\/application['"]/)
              inject_into_file "app/javascript/controllers/index.js", after: /import.*\n/ do
                "import { application } from \"./application\"\n"
              end
            end

            js_content = <<~JS

// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
application.register("infotable--table", InfoTableTableController)
application.register("infotable--drawer", InfoTableDrawerController)
application.register("infotable--editor", InfoTableEditorController)
application.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
application.register("infotable--keyboard", InfoTableKeyboardController)
            JS

            append_to_file "app/javascript/controllers/index.js", js_content
            say "   ✅ Added InfoTable controllers to controllers/index.js", :green
          else
            say "   ℹ️  InfoTable controllers already registered in controllers/index.js", :blue
          end
        elsif File.exist?("app/javascript/application.js")
          content = File.read("app/javascript/application.js")

          unless content.include?("infotable")
            # Find the application instance in application.js
            application_var = if content.include?("const application")
              "application"
            elsif content.include?("export { application }")
              "application"
            else
              "Stimulus.Application.start()"
            end

            js_content = <<~JS

// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
#{application_var}.register("infotable--table", InfoTableTableController)
#{application_var}.register("infotable--drawer", InfoTableDrawerController)
#{application_var}.register("infotable--editor", InfoTableEditorController)
#{application_var}.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
#{application_var}.register("infotable--keyboard", InfoTableKeyboardController)
            JS

            append_to_file "app/javascript/application.js", js_content
            say "   ✅ Added InfoTable controllers to application.js", :green
          else
            say "   ℹ️  InfoTable controllers already registered in application.js", :blue
          end
        else
          say "   ⚠️  Could not find controllers/index.js or application.js", :yellow
          say "   Please manually import InfoTable controllers", :yellow
        end

        say "✅ esbuild configured successfully", :green
      end

      def setup_webpack(gem_path)
        # Check for required peer dependencies
        ensure_npm_dependencies

        # Add import for InfoTable controllers from asset paths
        if File.exist?("app/javascript/controllers/index.js")
          content = File.read("app/javascript/controllers/index.js")

          unless content.include?("infotable")
            # Check if application is already imported
            unless content.match?(/from\s+['"]\.\/application['"]/)
              inject_into_file "app/javascript/controllers/index.js", after: /import.*\n/ do
                "import { application } from \"./application\"\n"
              end
            end

            js_content = <<~JS

// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
application.register("infotable--table", InfoTableTableController)
application.register("infotable--drawer", InfoTableDrawerController)
application.register("infotable--editor", InfoTableEditorController)
application.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
application.register("infotable--keyboard", InfoTableKeyboardController)
            JS

            append_to_file "app/javascript/controllers/index.js", js_content
            say "   ✅ Added InfoTable controllers to controllers/index.js", :green
          else
            say "   ℹ️  InfoTable controllers already registered", :blue
          end
        elsif File.exist?("app/javascript/application.js")
          content = File.read("app/javascript/application.js")

          unless content.include?("infotable")
            # Find the application instance in application.js
            application_var = if content.include?("const application")
              "application"
            elsif content.include?("export { application }")
              "application"
            else
              "Stimulus.Application.start()"
            end

            js_content = <<~JS

// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
#{application_var}.register("infotable--table", InfoTableTableController)
#{application_var}.register("infotable--drawer", InfoTableDrawerController)
#{application_var}.register("infotable--editor", InfoTableEditorController)
#{application_var}.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
#{application_var}.register("infotable--keyboard", InfoTableKeyboardController)
            JS

            append_to_file "app/javascript/application.js", js_content
            say "   ✅ Added InfoTable controllers to application.js", :green
          else
            say "   ℹ️  InfoTable controllers already registered", :blue
          end
        end

        say "✅ webpack configured successfully", :green
      end

      def setup_vite(gem_path)
        # Check for required peer dependencies
        ensure_npm_dependencies

        # Add import for InfoTable controllers from asset paths
        if File.exist?("app/javascript/controllers/index.js")
          content = File.read("app/javascript/controllers/index.js")

          unless content.include?("infotable")
            # Check if application is already imported
            unless content.match?(/from\s+['"]\.\/application['"]/)
              inject_into_file "app/javascript/controllers/index.js", after: /import.*\n/ do
                "import { application } from \"./application\"\n"
              end
            end

            js_content = <<~JS

// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
application.register("infotable--table", InfoTableTableController)
application.register("infotable--drawer", InfoTableDrawerController)
application.register("infotable--editor", InfoTableEditorController)
application.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
application.register("infotable--keyboard", InfoTableKeyboardController)
            JS

            append_to_file "app/javascript/controllers/index.js", js_content
            say "   ✅ Added InfoTable controllers to controllers/index.js", :green
          else
            say "   ℹ️  InfoTable controllers already registered", :blue
          end
        elsif File.exist?("app/javascript/application.js")
          content = File.read("app/javascript/application.js")

          unless content.include?("infotable")
            # Find the application instance in application.js
            application_var = if content.include?("const application")
              "application"
            elsif content.include?("export { application }")
              "application"
            else
              "Stimulus.Application.start()"
            end

            js_content = <<~JS

// InfoTable Stimulus controllers (resolved from Rails asset paths)
import InfoTableTableController from "infotable/controllers/table_controller"
import InfoTableDrawerController from "infotable/controllers/drawer_controller"
import InfoTableEditorController from "infotable/controllers/editor_controller"
import InfoTableThemeSwitcherController from "infotable/controllers/theme_switcher_controller"
import InfoTableKeyboardController from "infotable/controllers/keyboard_controller"
#{application_var}.register("infotable--table", InfoTableTableController)
#{application_var}.register("infotable--drawer", InfoTableDrawerController)
#{application_var}.register("infotable--editor", InfoTableEditorController)
#{application_var}.register("infotable--theme-switcher", InfoTableThemeSwitcherController)
#{application_var}.register("infotable--keyboard", InfoTableKeyboardController)
            JS

            append_to_file "app/javascript/application.js", js_content
            say "   ✅ Added InfoTable controllers to application.js", :green
          else
            say "   ℹ️  InfoTable controllers already registered", :blue
          end
        end

        say "✅ vite configured successfully", :green
      end

      def create_vite_config(gem_path)
        return if File.exist?("vite.config.ts") || File.exist?("vite.config.js")

        vite_config = <<~JS
          import { defineConfig } from 'vite'
          import RubyPlugin from 'vite-plugin-ruby'

          export default defineConfig({
            plugins: [RubyPlugin()],
            resolve: {
              alias: {
                'infotable': '#{gem_path}/app/assets/javascripts/infotable'
              }
            }
          })
        JS

        create_file "vite.config.ts", vite_config
        say "   Created vite.config.ts with infotable alias", :green
      end

      def should_create_vite_config?
        !File.exist?("vite.config.ts") && !File.exist?("vite.config.js")
      end

      def ensure_npm_dependencies
        # Only check for bundlers that require npm packages
        return unless [ :esbuild, :webpack, :vite ].include?(@js_bundler)

        unless File.exist?("package.json")
          say "   ⚠️  No package.json found", :yellow
          say "   📝 You'll need to install npm dependencies manually", :cyan
          return
        end

        package_json = JSON.parse(File.read("package.json"))
        package_json["dependencies"] ||= {}
        package_json["devDependencies"] ||= {}

        missing_deps = []
        missing_tailwind_deps = []

        # Check for required peer dependencies
        unless package_json["dependencies"]["@hotwired/stimulus"] || package_json["devDependencies"]["@hotwired/stimulus"]
          missing_deps << "@hotwired/stimulus"
        end

        unless package_json["dependencies"]["sortablejs"] || package_json["devDependencies"]["sortablejs"]
          missing_deps << "sortablejs"
        end

        # Check for Tailwind plugin (recommended, not required)
        unless package_json["dependencies"]["@tailwindcss/forms"] || package_json["devDependencies"]["@tailwindcss/forms"]
          missing_tailwind_deps << "@tailwindcss/forms"
        end

        if missing_deps.any?
          say "\n" + "=" * 60, :red
          say "❌ ERROR: Missing required npm dependencies", :red
          say "=" * 60, :red
          say "\nInfoTable requires the following npm packages:", :yellow
          missing_deps.each do |dep|
            say "  • #{dep}", :yellow
          end
          say "\nThese are required for esbuild/webpack/vite to bundle the controllers.", :cyan
          say "\nInstall them by running:", :cyan

          package_manager = if File.exist?("yarn.lock")
            "yarn add @hotwired/stimulus sortablejs"
          elsif File.exist?("pnpm-lock.yaml")
            "pnpm add @hotwired/stimulus sortablejs"
          else
            "npm install @hotwired/stimulus sortablejs"
          end

          say "  #{package_manager}", :green
          say "\nAfter installing, restart your dev server.", :cyan
          say "=" * 60, :red
          exit 1
        else
          say "   ✅ All required npm dependencies are installed", :green
        end

        if missing_tailwind_deps.any?
          say "   ℹ️  Recommended Tailwind plugins:", :cyan
          missing_tailwind_deps.each do |dep|
            say "      - #{dep}", :cyan
          end
          say "   Install with: npm install -D @tailwindcss/forms", :cyan
        end

      rescue JSON::ParserError => e
        say "⚠️  Could not parse package.json: #{e.message}", :yellow
      end

      def add_controller_registration
        # This method is no longer needed with npm package approach
      end

      def find_gem_path
        # Use Bundler to find the gem path - works with path:, git:, and rubygems installs
        if defined?(Bundler)
          begin
            spec = Bundler.load.specs.find { |s| s.name == "infotable" }
            return spec.full_gem_path if spec
          rescue => e
            say "   ⚠️  Could not find gem via Bundler: #{e.message}", :yellow
          end
        end

        # Fallback to Gem::Specification
        begin
          spec = Gem::Specification.find_by_name("infotable")
          spec.gem_dir
        rescue Gem::MissingSpecError
          # Last resort: use relative path from generator location
          File.expand_path("../../..", __dir__)
        end
      end

      # Major version of the tailwindcss npm package (@tailwindcss/cli is v4); nil without one
      def npm_tailwind_major
        return unless File.exist?("package.json")

        package_json = JSON.parse(File.read("package.json"))
        packages = package_json.values_at("dependencies", "devDependencies").compact.reduce({}, :merge)
        return 4 if packages.key?("@tailwindcss/cli")

        packages["tailwindcss"]&.then { _1[/\d+/]&.to_i || 4 } # "latest", "*": the current major
      rescue JSON::ParserError
        nil
      end

      def stop_install(problem, *lines)
        say "\n" + "=" * 60, :red
        say "❌ #{problem}", :red
        say "=" * 60, :red
        lines.each { say _1, :yellow }
        say "\nThen run this installer again: bin/rails generate infotable:install", :cyan
        exit 1
      end

      def package_json_has?(package)
        return false unless File.exist?("package.json")

        package_json = JSON.parse(File.read("package.json"))
        (package_json["dependencies"]&.key?(package) ||
         package_json["devDependencies"]&.key?(package))
      rescue JSON::ParserError
        false
      end
    end
  end
end
