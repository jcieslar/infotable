require "turbo-rails"
require "stimulus-rails"
require "pagy"

module Infotable
  class Engine < ::Rails::Engine
    isolate_namespace Infotable

    # The helpers go into ActionController::Base, which can be loaded while the app is still booting
    # (by another gem or an initializer). Only the "once" autoloader is ready that early.
    config.autoload_once_paths << root.join("app/helpers").to_s

    # Rails already adds the engine's app/assets/* directories to the asset path;
    # only the precompile list is needed. Skipped for apps without an asset pipeline.
    initializer "infotable.assets" do |app|
      if app.config.respond_to?(:assets)
        app.config.assets.precompile += %w[infotable/controllers/*.js infotable/vendor/*.js]
      end
    end

    # Setup Stimulus controllers for importmap (only runs if importmap-rails is installed)
    initializer "infotable.importmap", before: "importmap" do |app|
      if app.config.respond_to?(:importmap)
        app.config.importmap.paths << root.join("config/importmap.rb") if root.join("config/importmap.rb").exist?
      end
    end

    # Add helpers to host application
    initializer "infotable.helpers" do
      ActiveSupport.on_load(:action_controller_base) do
        helper Infotable::Engine.helpers
      end
    end

    initializer "infotable.deprecator" do |app|
      app.deprecators[:infotable] = Infotable.deprecator
    end

    # Load engine i18n locale files
    initializer "infotable.i18n" do |app|
      config.i18n.load_path += Dir[root.join("config/locales/**/*.yml")]
    end
  end
end
