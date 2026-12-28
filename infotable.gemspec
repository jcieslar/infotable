require_relative "lib/infotable/version"

Gem::Specification.new do |spec|
  spec.name        = "infotable"
  spec.version     = Infotable::VERSION
  spec.authors     = [ "Jakub Cieślar" ]
  spec.email       = [ "jakub@infovation.pl" ]
  spec.homepage    = "https://infotable.infovation.eu/"
  spec.summary     = "Modern, flexible datatable engine for Rails 8+ with Hotwire"
  spec.description = "InfoTable provides server-side datatable functionality with filtering, sorting, searching, and pagination. Built with Hotwire, Stimulus, and Tailwind CSS for a modern, no-reload user experience."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.3" # Pagy 43

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/jcieslar/infotable"
  spec.metadata["changelog_uri"] = "https://github.com/jcieslar/infotable/blob/main/CHANGELOG.md"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib,exe}/**/*", "docs/**/*.md", "MIT-LICENSE", "Rakefile", "README.md", "CHANGELOG.md"]
  end

  spec.bindir = "exe"
  spec.executables = [ "infotable-mcp" ]

  # Rails and core dependencies
  spec.add_dependency "rails", ">= 8.0"
  spec.add_dependency "rails-i18n", ">= 8.0" # month names, plural rules and number formats for every locale we ship
  spec.add_dependency "csv" # CSV export; no longer a default gem in Ruby 3.4+

  # Hotwire stack
  spec.add_dependency "turbo-rails", "~> 2.0"
  spec.add_dependency "stimulus-rails", "~> 1.3"

  # Pagination
  spec.add_dependency "pagy", "~> 43.0"

  # No Tailwind dependency: the gem ships no CSS. The host's Tailwind v4 build (tailwindcss-rails
  # 4.3+, or Tailwind from npm) compiles the classes the gem's views and themes use, so the app
  # keeps its own Tailwind version and no CSS build tool is added to its runtime bundle.

  # Development dependencies
  spec.add_development_dependency "tailwindcss-rails", ">= 4.3" # the dummy app's CSS; 4.3 builds engines' engine.css
  spec.add_development_dependency "pg"
  spec.add_development_dependency "puma"
  spec.add_development_dependency "propshaft"
  spec.add_development_dependency "mcp" # exe/infotable-mcp (optional in host apps)
  spec.add_development_dependency "caxlsx", ">= 4.0" # XLSX export (optional in host apps)
end
