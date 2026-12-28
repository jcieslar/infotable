require "rails-i18n"
require "infotable/version"
require "infotable/configuration"
require "infotable/engine"

module Infotable
  class Error < StandardError; end

  # Warns about options that go away in 2.0. Registered in the host's `Rails.application.deprecators`.
  def self.deprecator
    @deprecator ||= ActiveSupport::Deprecation.new("2.0", "Infotable")
  end

  # Autoload core components
  autoload :Association, "infotable/association"
  autoload :Base, "infotable/base"
  autoload :Batches, "infotable/batches"
  autoload :DatePresets, "infotable/date_presets"
  autoload :FilterProcessor, "infotable/filter_processor"
  autoload :LiveUpdates, "infotable/live_updates"
  autoload :BatchAction, "infotable/batch_action"
  autoload :BatchSelection, "infotable/batch_action"
  autoload :Editor, "infotable/editor"
  autoload :Export, "infotable/export"
  autoload :SearchProcessor, "infotable/search_processor"
  autoload :Sql, "infotable/sql"
  autoload :TableQuery, "infotable/table_query"
  autoload :TableResolver, "infotable/table_resolver"
  autoload :Theme, "infotable/themes"
  autoload :Themes, "infotable/themes"

  # Formatters
  module Formatters
    autoload :BaseFormatter, "infotable/formatters/base_formatter"
    autoload :DateFormatter, "infotable/formatters/date_formatter"
    autoload :CurrencyFormatter, "infotable/formatters/currency_formatter"
    autoload :BooleanFormatter, "infotable/formatters/boolean_formatter"
    autoload :BadgeFormatter, "infotable/formatters/badge_formatter"
    autoload :ActionFormatter, "infotable/formatters/action_formatter"
    autoload :LinkFormatter, "infotable/formatters/link_formatter"
    autoload :AvatarFormatter, "infotable/formatters/avatar_formatter"
    autoload :PercentFormatter, "infotable/formatters/percent_formatter"
    autoload :NumberFormatter, "infotable/formatters/number_formatter"
    autoload :TagsFormatter, "infotable/formatters/tags_formatter"
    autoload :TruncateFormatter, "infotable/formatters/truncate_formatter"
    autoload :ImageFormatter, "infotable/formatters/image_formatter"
    autoload :FilesizeFormatter, "infotable/formatters/filesize_formatter"
    autoload :DurationFormatter, "infotable/formatters/duration_formatter"

    # `formatter: :name` => class. Anything else is looked up as a custom "<Name>Formatter" constant.
    def self.built_in
      @built_in ||= {
        date: DateFormatter, datetime: DateFormatter,
        currency: CurrencyFormatter,
        boolean: BooleanFormatter,
        badge: BadgeFormatter, status: BadgeFormatter,
        action: ActionFormatter, actions: ActionFormatter,
        link: LinkFormatter, avatar: AvatarFormatter, percent: PercentFormatter,
        number: NumberFormatter, tags: TagsFormatter, list: TagsFormatter,
        truncate: TruncateFormatter, image: ImageFormatter,
        filesize: FilesizeFormatter, duration: DurationFormatter
      }.freeze
    end
  end

  # Live updates of a table with `live_updates`, e.g. from a model's after_commit (see Infotable::LiveUpdates).
  # `to:` is what the table's `live_updates` block returns for the pages that should hear it.
  def self.broadcast_row_update(table, record, to: nil) = LiveUpdates.broadcast(table, :update, record, to: to)
  def self.broadcast_row_remove(table, record, to: nil) = LiveUpdates.broadcast(table, :remove, record, to: to)
  def self.broadcast_refresh(table, to: nil) = LiveUpdates.broadcast(table, :refresh, nil, to: to)

  # Returns the root path of the InfoTable gem
  def self.root
    Engine.root
  end

  # Globs of the gem's files with Tailwind classes, for a Tailwind setup that lists its sources
  # itself (`@source` lines, a JS config's `content`). app/assets/tailwind/infotable/engine.css
  # lists the same files for tailwindcss-rails and tailwind_sources_css.
  def self.tailwind_content_paths
    [
      root.join("app/views/infotable/**/*.{erb,html,rb}").to_s,
      root.join("app/helpers/infotable/**/*.rb").to_s,
      root.join("lib/infotable/formatters/**/*.rb").to_s,
      root.join("lib/infotable/themes.rb").to_s,
      root.join("app/assets/javascripts/infotable/**/*.js").to_s
    ]
  end

  # app/assets/builds/tailwind/infotable.css as tailwindcss-rails (4.3+) writes it on every build:
  # an @import of the gem's engine.css. A Tailwind build without tailwindcss-rails (Tailwind from
  # npm, cssbundling-rails) writes it with `bin/rails infotable:tailwind_sources`.
  def self.tailwind_sources_css
    %(/* Written by `bin/rails infotable:tailwind_sources`: the infotable gem's Tailwind sources */\n@import "#{root.join("app/assets/tailwind/infotable/engine.css")}";\n)
  end
end
