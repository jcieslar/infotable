module Infotable
  class Configuration
    attr_accessor :default_per_page,
                  :per_page_options,
                  :drawer_position,
                  :drawer_width,
                  :theme,
                  :table_min_height,
                  :table_max_height,
                  :autofilter,
                  :nil_value,
                  :empty_value,
                  :parent_controller,
                  :max_filter_options,
                  :url_state,
                  :max_select_all,
                  :max_export_rows,
                  :theme_switcher
    attr_reader :turbo_enabled, :pagination_gem # deprecated, no effect
    attr_reader :themes # themes added with register_theme, by name (built-ins: Infotable::Themes::BUILT_IN)

    def initialize
      @default_per_page = 25
      @per_page_options = [ 10, 25, 50, 100 ]
      @drawer_position = :right # :left or :right
      @drawer_width = "26rem"
      @theme = :default # :default, :compact, :comfortable or a registered theme; a table's own `theme` wins
      @themes = {}
      @theme_switcher = false # true: every table gets the compact / default / comfortable switcher (`theme_switcher`)
      @turbo_enabled = true
      @pagination_gem = :pagy
      @table_min_height = "400px"
      @table_max_height = "600px"
      @autofilter = true # true = auto-apply filters (debounced), false = manual apply button
      @nil_value = "-" # Default placeholder for nil values
      @empty_value = "-" # Default placeholder for empty strings
      @url_state = true # mirror table state in the address bar
      @max_select_all = 50_000 # ids a `url:` batch action gets for "select all matching" (nil = no limit); they go in a JSON body, ~500 KB, under nginx's 1 MB default client_max_body_size
      @max_filter_options = 500 # select filters render at most this many <option>s (nil = no limit)
      @max_export_rows = nil # an export of more rows is refused (nil = no limit); a table's own `max_export_rows` wins
      @parent_controller = "ActionController::Base" # Set to "ApplicationController" to inherit host auth/filters
    end

    def turbo_enabled=(value)
      Infotable.deprecator.warn("config.turbo_enabled has no effect and will be removed in Infotable 2.0. Remove it from your initializer: Turbo is always on.")
      @turbo_enabled = value
    end

    def pagination_gem=(value)
      Infotable.deprecator.warn("config.pagination_gem has no effect and will be removed in Infotable 2.0. Remove it from your initializer: Pagy is the only pagination backend.")
      @pagination_gem = value
    end

    # A theme made from `base` with some slots replaced, usable as `config.theme = name` or `theme name`:
    #   config.register_theme :brand, base: :compact, th: "text-xs font-bold uppercase text-brand-700"
    # Tailwind only generates classes it finds in your sources, so write them out in full.
    def register_theme(name, base: :default, **slot_overrides)
      @themes[name.to_sym] = Infotable::Themes.fetch(base).merge(slot_overrides).with(name: name)
    end
  end

  class << self
    attr_writer :configuration

    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration)
    end

    def reset_configuration!
      @configuration = Configuration.new
    end
  end
end
