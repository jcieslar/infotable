module Infotable
  module TablesHelper
    # Main helper method to render an infotable
    # Usage: <%= infotable :users_table %>
    def infotable(table_name, **options, &block)
      table_class = resolve_table_class(table_name)

      # Merge options with defaults
      config = build_table_config(table_class, options)

      # Allow block configuration
      if block_given?
        yield config if block.arity > 0
      end

      # Build locals for partial
      locals = {
        table_name: table_name,
        table_class: table_class,
        config: config
      }

      # Only pass title/subtitle if explicitly provided
      locals[:title] = options[:title] if options.key?(:title)
      locals[:subtitle] = options[:subtitle] if options.key?(:subtitle)

      # Render the table frame
      render partial: "infotable/tables/table", locals: locals
    end

    # The table's Infotable::Theme (class strings per slot), resolved once per request and table.
    # `name`: a theme picked for this render (`?theme=` inside the engine, `infotable theme:` on a page).
    def infotable_theme(table_class, name = @infotable_theme_name)
      (@infotable_themes ||= {})[[ table_class, name ]] ||= table_class.table_theme(name)
    end

    # Inline width style for a header/body cell. Data columns are clipped to their width (ellipsis);
    # action columns hold buttons, so their width is only a minimum and the column grows to fit all
    # of them (a clipped "Delete" button is worse than a wider column).
    def infotable_cell_width_style(column, ellipsis: false)
      if %w[action actions].include?(column[:type].to_s)
        "width: 1%; min-width: #{column[:width]}; white-space: nowrap;"
      else
        "width: #{column[:width]}; max-width: #{column[:width]}; overflow: hidden;#{' text-overflow: ellipsis;' if ellipsis}"
      end
    end

    # Format cell value based on column definition. A `partial:` column renders the app's partial
    # with the raw value (CSV exports and footer totals do not use it).
    def format_cell_value(record, column, table_class = nil)
      value = (table_class || Infotable::Base).cell_value(record, column)
      return render(partial: column[:partial], locals: { record: record, value: value, column: column }) if column[:partial]

      infotable_format_value(value, record, column, table_class)
    end

    # A footer total, formatted like the column's cells (record: nil for a Proc formatter). A count
    # is a plain number; an average of a column without a formatter is rounded to 2 decimals.
    def infotable_aggregate_text(table_class, column, value)
      return number_with_delimiter(value) if column[:aggregate] == :count

      value = value.round(2) if column[:aggregate] == :avg && value.is_a?(Numeric) && column[:formatter].nil?
      infotable_format_value(value, nil, column, table_class)
    end

    # Choices of a select editor: an Array, or a Proc run in the view (like filter_options). The rows
    # controller checks a save against the same choices, through its view context.
    def infotable_editor_options(editor)
      editor.options.respond_to?(:call) ? instance_exec(&editor.options).to_a : editor.options.to_a
    end

    # The values a select editor can send: each option, or the value of a [label, value] pair
    def infotable_editor_option_values(editor)
      infotable_editor_options(editor).map { |option| (option.is_a?(Array) ? option.grep_v(Hash).last : option).to_s }
    end

    # A select editor offers a blank option while its attribute is empty, and a required one always
    # (Rails and the HTML spec want the blank placeholder; the browser does not let it be sent)
    def infotable_editor_blank?(editor, record)
      editor.input[:required] || record.public_send(editor.attribute).nil? ? true : false
    end

    def infotable_batch_dialog_id(table_name, action)
      "#{table_name}_batch_#{action.name}"
    end

    # What the table controller needs to run a batch action: where to send the selection and how. A
    # `handler:` action posts to the engine, which reads the table's state from the query string.
    def infotable_batch_action_data(table_name, action)
      {
        action: "click->infotable--table#runBatchAction",
        batch_name: action.name,
        batch_url: action.handled? ? Infotable::Engine.routes.url_helpers.table_batch_action_path(table_name, action.name) : action.url,
        batch_method: action.http_method,
        batch_confirm: action.confirm,
        batch_handled: action.handled? || nil,
        batch_conditional: action.conditional? || nil,
        batch_dialog: (infotable_batch_dialog_id(table_name, action) if action.dialog?)
      }
    end

    # The names of the table's batch actions with an `if:` that apply to the record, for its checkbox
    # (nil when the table has no such action)
    def infotable_batch_actions_for(conditional_actions, record)
      conditional_actions.select { _1.applies_to?(record, controller) }.map(&:name).join(" ") if conditional_actions.any?
    end

    private

    def infotable_format_value(value, record, column, table_class)
      # If formatter is provided, use it (formatters handle nil values themselves)
      if column[:formatter]
        if column[:formatter].is_a?(Proc)
          # Execute formatter proc with value and record
          return instance_exec(value, record, &column[:formatter])
        elsif column[:formatter].is_a?(Symbol)
          # Use named formatter
          return placeholder_for(value, column, table_class) ||
                 format_with_named_formatter(value, record, column)
        elsif column[:formatter].is_a?(Hash)
          # Formatter with options: { type: :badge, options: {...} }
          formatter_type = column[:formatter][:type]
          formatter_options = column[:formatter][:options] || {}
          return format_with_named_formatter(value, record, column.merge(formatter: formatter_type, formatter_options: formatter_options))
        end
      end

      # Return nil placeholder for nil values (except for types that handle nil specially)
      if value.nil? && table_class && ![ :boolean, :action ].include?(column[:type])
        return table_class.nil_value_placeholder
      end

      # Return empty placeholder for empty strings (except for types that handle empty specially)
      if value.is_a?(String) && value.empty? && table_class && ![ :boolean, :action ].include?(column[:type])
        return table_class.empty_value_placeholder
      end

      # Default formatting based on type
      case column[:type]
      when :datetime
        format_datetime(value)
      when :date
        format_date(value)
      when :boolean
        format_boolean(value, column)
      when :currency
        format_currency(value, column)
      when :badge
        format_badge(value, column)
      when :action
        format_actions(value, record, column)
      else
        value.to_s
      end
    end

    def resolve_table_class(table_name)
      Infotable::TableResolver.resolve(table_name)
    end

    def build_table_config(table_class, options)
      ActiveSupport::OrderedOptions.new.merge!({
        per_page: options[:per_page] || table_class.pagination_settings[:per_page],
        per_page_options: options[:per_page_options] || table_class.pagination_settings[:per_page_options],
        drawer_position: options[:drawer_position] || Infotable.configuration.drawer_position,
        drawer_width: options[:drawer_width] || Infotable.configuration.drawer_width,
        theme: (Infotable::Themes.fetch(options[:theme]).name.to_sym if options[:theme]), # nil: the table's own theme
        autofilter: options.fetch(:autofilter, Infotable.configuration.autofilter)
      })
    end

    # nil / "" placeholders for named formatters, which would otherwise each
    # render their own idea of "nothing" (BooleanFormatter and ActionFormatter handle it themselves)
    def placeholder_for(value, column, table_class)
      return unless table_class
      return if %i[boolean action actions avatar].include?(column[:type]) || %i[boolean action actions avatar].include?(column[:formatter])

      return table_class.nil_value_placeholder if value.nil?
      table_class.empty_value_placeholder if value.is_a?(String) && value.empty?
    end

    def format_with_named_formatter(value, record, column)
      formatter_name = column[:formatter]
      formatter_options = column[:formatter_options] || {}

      formatter_class = Infotable::Formatters.built_in[formatter_name.to_sym] ||
        # Custom formatter: :stars => StarsFormatter (or Namespaced::StarsFormatter)
        "#{formatter_name.to_s.camelize}Formatter".safe_constantize ||
        raise(Infotable::Error, "Unknown formatter :#{formatter_name} for column :#{column[:name]}. " \
                                "Built-ins: #{Infotable::Formatters.built_in.keys.join(', ')}; custom: define #{formatter_name.to_s.camelize}Formatter.")

      formatter_class.new(self).format(value, record, formatter_options)
    end

    # Default formatters for types
    def format_datetime(value)
      return "" if value.blank?
      formatter = Infotable::Formatters::DateFormatter.new(self)
      formatter.format(value, nil, format: :datetime)
    end

    def format_date(value)
      return "" if value.blank?
      formatter = Infotable::Formatters::DateFormatter.new(self)
      formatter.format(value, nil, format: :short)
    end

    def format_boolean(value, column)
      formatter = Infotable::Formatters::BooleanFormatter.new(self)
      formatter.format(value, nil, column[:formatter_options] || {})
    end

    def format_currency(value, column)
      return "" if value.blank?
      formatter = Infotable::Formatters::CurrencyFormatter.new(self)
      formatter.format(value, nil, column[:formatter_options] || {})
    end

    def format_badge(value, column)
      return "" if value.blank?
      formatter = Infotable::Formatters::BadgeFormatter.new(self)
      formatter.format(value, nil, column[:formatter_options] || {})
    end

    def format_actions(value, record, column)
      formatter = Infotable::Formatters::ActionFormatter.new(self)
      formatter.format(value, record, column[:formatter_options] || column[:actions] || {})
    end

    # Route helpers for engine routes
    def infotable_table_path(options = {})
      Infotable::Engine.routes.url_helpers.table_path(options)
    end

    def infotable_table_data_path(options = {})
      Infotable::Engine.routes.url_helpers.table_data_path(options)
    end

    def infotable_table_export_path(options = {})
      Infotable::Engine.routes.url_helpers.table_export_path(options)
    end

    # data-* of a link to an export format: the table controller's click action; the format, by which
    # the controller finds the link to keep its URL on the table's current columns and filters; and the
    # most rows the file may hold, with what the table says instead of exporting more
    def infotable_export_link_data(table_class, format)
      data = { action: "click->infotable--table#export", turbo: false, export_format: format.name }
      limit = table_class.export_row_limit(format)
      data.merge!(max_rows: limit, limit_message: t("infotable.table.export.too_many_rows", max: number_with_delimiter(limit))) if limit
      data
    end

    # The turbo-frame an editor loads into: one per table for the cell being edited, one for the modal form
    def infotable_editor_frame_id(table_name, inline:)
      "#{table_name}_#{inline ? 'inline' : 'row'}_editor"
    end

    def infotable_edit_hint_id(table_name)
      "#{table_name}_edit_hint"
    end

    # The edit URL of a row, with __ID__ where the editor controller puts the row's id
    def infotable_edit_url_template(table_name)
      Infotable::Engine.routes.url_helpers.edit_table_row_path(table_name: table_name, id: "__ID__")
    end

    # The URL of one row (rows#show), with __ID__ where the table controller puts the row's id
    def infotable_row_url_template(table_name)
      Infotable::Engine.routes.url_helpers.table_row_path(table_name: table_name, id: "__ID__")
    end

    def infotable_row_path(table_name, record)
      Infotable::Engine.routes.url_helpers.table_row_path(table_name: table_name, id: record.id, theme: @infotable_theme_name)
    end

    # Data attributes of the table wrapper for the infotable--editor controller
    def infotable_editor_attributes(table_name, table_class, theme)
      {
        data: {
          action: "dblclick->infotable--editor#dblclick keydown->infotable--editor#keydown click->infotable--editor#click " \
                  "focusout->infotable--editor#focusout change->infotable--editor#change " \
                  "turbo:submit-start->infotable--editor#submitStart turbo:submit-end->infotable--editor#submitEnd",
          infotable__editor_edit_url_value: infotable_edit_url_template(table_name),
          infotable__editor_inline_frame_value: infotable_editor_frame_id(table_name, inline: true),
          infotable__editor_forbidden_text_value: t("infotable.editing.forbidden"),
          infotable__editor_error_text_value: t("infotable.editing.failed"),
          infotable__editor_error_class_value: theme[:editor_error],
          infotable__editor_footer_url_value: (Infotable::Engine.routes.url_helpers.table_footer_path(table_name: table_name) if table_class.aggregate_columns.any?)
        }.compact
      }
    end

    INITIAL_STATE_KEYS = %w[search sort sort_column sort_direction page per_page filters scope].freeze

    # Table state carried by the host page's own URL as `?users_table[search]=x&users_table[page]=2`
    # (written by the table controller). Only known keys and plain values survive; the data
    # endpoint validates them again when the frame loads.
    def infotable_initial_state(table_name)
      raw = params[table_name.to_s]
      return {} unless raw.respond_to?(:to_unsafe_h)

      raw.to_unsafe_h.slice(*INITIAL_STATE_KEYS).each_with_object({}) do |(key, value), state|
        clean = sanitize_state_value(value)
        state[key.to_sym] = clean unless clean.nil? || clean == ""
      end
    end

    # Helper to build table URL params while preserving current state
    # This ensures sorting, pagination, and other state is maintained across interactions
    def table_url_params(new_params = {})
      base_params = {
        table_name: params[:table_name],
        sort_column: scalar_request_param(:sort_column),
        sort_direction: scalar_request_param(:sort_direction),
        sort: scalar_request_param(:sort),
        page: scalar_request_param(:page),
        per_page: scalar_request_param(:per_page),
        scope: scalar_request_param(:scope),
        theme: @infotable_theme_name
      }
      base_params[:search] = params[:search] if params[:search].is_a?(String) && params[:search].present?
      base_params[:filters] = params[:filters].to_unsafe_h if params[:filters].respond_to?(:to_unsafe_h) && params[:filters].present?

      base_params.compact.merge(new_params)
    end

    def sanitize_state_value(value, depth = 0)
      case value
      when String then value.delete("\u0000")[0, 500]
      when Array then depth < 3 ? value.first(50).filter_map { sanitize_state_value(_1, depth + 1) }.select { _1.is_a?(String) } : nil
      when Hash then depth < 3 ? value.first(50).to_h { |k, v| [ k.to_s[0, 100], sanitize_state_value(v, depth + 1) ] }.compact : nil
      end
    end

    DRAWER_WIDTH_FORMAT = /\A\d+(\.\d+)?(px|rem|em|vw|%)\z/
    DEFAULT_DRAWER_WIDTH = "26rem".freeze

    # HTML attributes for the slide-in drawer (side and width from config)
    # `rail`: the drawer sits flush against the rail, so no rounded corners or heavy shadow
    def infotable_drawer_attributes(config, rail: false)
      side = config.drawer_position.to_s == "left" ? "left" : "right"
      width = config.drawer_width.to_s.match?(DRAWER_WIDTH_FORMAT) ? config.drawer_width.to_s : DEFAULT_DRAWER_WIDTH
      hidden = side == "left" ? "-100%" : "100%"

      # With a rail the drawer must line up with the card's inner edge: inset it by the card's 1px border
      inset = rail ? "1px" : "0"
      {
        style: "#{side}: #{inset}; #{"top: 1px; bottom: 1px; " if rail}width: #{width}; max-width: 90%; transform: translateX(#{hidden});",
        class: "absolute top-0 bottom-0 bg-white #{side == 'left' ? 'border-r' : 'border-l'}#{side == 'left' ? (rail ? ' rounded-l-[11px]' : ' rounded-r-xl') : (rail ? ' rounded-r-[11px]' : ' rounded-l-xl')} border-gray-200 #{rail ? 'shadow-none' : 'shadow-xl'} transition-all duration-300 ease-in-out z-50",
        role: "dialog",
        inert: true, # closed drawer is off-screen: keep it out of the tab order (JS toggles it)
        aria: { label: I18n.t("infotable.drawer.label"), hidden: true },
        data: { infotable__drawer_target: "drawer", drawer_side: side }
      }
    end

    BATCH_BUTTON_COLORS = {
      default: "border-gray-300 bg-white text-gray-700 hover:bg-gray-50",
      primary: "border-indigo-600 bg-indigo-600 text-white hover:bg-indigo-700",
      success: "border-green-600 bg-green-600 text-white hover:bg-green-700",
      warning: "border-yellow-500 bg-yellow-500 text-white hover:bg-yellow-600",
      danger: "border-red-600 bg-red-600 text-white hover:bg-red-700"
    }.freeze

    NUMBER_OP_SYMBOLS = { "eq" => "=", "neq" => "\u2260", "gt" => ">", "gte" => "\u2265", "lt" => "<", "lte" => "\u2264" }.freeze

    # The filters and search that are narrowing the table right now, as chips:
    #   [{ name: "age", type: "number", label: "Age", text: "\u2265 45" }, { search: true, text: "..." }]
    # Only filterable columns with something to apply are listed; blank inputs are not active.
    def infotable_active_filters(table_class, filters, search = nil)
      filters = filters.to_unsafe_h if filters.respond_to?(:to_unsafe_h)
      filters = {} unless filters.is_a?(Hash)
      filters = filters.with_indifferent_access

      chips = table_class.filterable_columns.filter_map do |column|
        params = filters[column[:name]]
        type = filter_type_for_column(column)
        text = infotable_filter_chip_text(type, params, labels: ->(values) { infotable_filter_option_labels(table_class, column, values) })
        next if text.blank?

        { name: column[:name].to_s, type: type, label: column[:label].to_s, text: text }
      end

      chips.unshift(search: true, text: t("infotable.filters.active.search", query: search)) if search.present?
      chips
    end

    # labels: called with the chosen values only for a select filter that has some, as the options may
    # come from a query
    def infotable_filter_chip_text(type, params, labels: ->(_values) { {} })
      case type
      when "select", "boolean"
        raw = params.is_a?(Hash) ? params[:value] : params
        values = Array(raw).flatten.reject { |v| v.is_a?(Hash) || v.blank? }.map(&:to_s)
        return if values.empty?

        return values.map { |v| infotable_boolean_chip_text(v) }.join(", ") if type == "boolean"

        names = labels.call(values)
        text = values.map { |v| names.fetch(v, v) }.join(", ")
        params.is_a?(Hash) && params[:op] == "not_in" ? "#{t('infotable.filters.select_ops.not_in')} #{text}" : text
      else
        return unless params.is_a?(Hash)

        op = params[:op].to_s
        return t("infotable.filters.text_ops.#{op}") if %w[is_empty is_not_empty].include?(op)
        return t("infotable.filters.date_presets.#{op}") if type == "date" && Infotable::DatePresets.names.include?(op)

        value = params[:value].is_a?(String) ? params[:value].strip : nil
        from = params[:from].is_a?(String) ? params[:from].strip : nil
        to = params[:to].is_a?(String) ? params[:to].strip : nil

        if type == "text"
          return if value.blank?

          "#{t("infotable.filters.text_ops.#{op.presence_in(%w[contains exact not_contain starts_with ends_with]) || 'contains'}")} \u201c#{value}\u201d"
        elsif op.present? && op != "between" && value.present?
          type == "number" ? "#{NUMBER_OP_SYMBOLS.fetch(op, op)} #{value}" : "#{t("infotable.filters.date_ops.#{op}", default: op)} #{value}"
        elsif from.present? && to.present?
          "#{from} \u2013 #{to}"
        elsif from.present?
          "\u2265 #{from}"
        elsif to.present?
          "\u2264 #{to}"
        end
      end
    end

    def infotable_boolean_chip_text(value)
      key = { "true" => "true", "false" => "false", "is_empty" => "empty", "is_not_empty" => "not_empty" }[value]
      key ? t("infotable.filters.boolean.#{key}") : value
    end

    def infotable_batch_button_classes(color)
      "inline-flex items-center px-3 py-1.5 border text-sm font-medium rounded-lg transition-colors disabled:opacity-50 disabled:cursor-not-allowed #{BATCH_BUTTON_COLORS.fetch(color, BATCH_BUTTON_COLORS[:default])}"
    end

    # Query params are user input: only plain strings are echoed back into links
    def scalar_request_param(key)
      value = params[key]
      value.is_a?(String) ? value : nil
    end

    # [[column, direction], ...] currently applied, for header indicators
    def current_sorts
      @sorts || []
    end

    # Page numbers to link to: first, last and two either side of the current page.
    # (Pagy's #series is protected since Pagy 43, and gaps were never rendered anyway.)
    def infotable_page_window(pagy, around: 2)
      last = pagy.last.to_i
      ([ 1, last ] + ((pagy.page - around)..(pagy.page + around)).to_a).select { |n| n.between?(1, last) }.uniq.sort
    end

    # DOM id for a filter control, scoped by table so two tables on one page
    # with the same column names do not collide (labels, getElementById).
    def infotable_filter_id(table_name, column, suffix)
      "filter_#{table_name}_#{column[:name]}_#{suffix}"
    end

    # [options, total] for a select filter. The Proc runs in the view (so it can use helpers),
    # the result is cut to the column's `filter_options_limit` (default
    # Infotable.configuration.max_filter_options) and, with `filter_options_cache: 5.minutes`,
    # cached per table and column. Do not cache options that depend on the current user.
    def infotable_filter_options(table_class, column)
      return infotable_association_options(table_class, column) if column[:association] && column[:filter_options].nil?

      source = column[:filter_options]
      options = if source.is_a?(Proc)
        ttl = column[:filter_options_cache]
        if ttl
          key = [ "infotable", "filter_options", table_class&.name || table_class.object_id, column[:name].to_s ]
          Rails.cache.fetch(key, expires_in: ttl) { instance_exec(&source).to_a }
        else
          instance_exec(&source).to_a
        end
      else
        source.to_a
      end

      limit = column[:filter_options_limit] || Infotable.configuration.max_filter_options
      [ limit ? options.first(limit) : options, options.size ]
    end

    # [options, total] of an association column's filter: the associated records the table's rows
    # point at, by label, so the list follows the table's query (an account's own records). One more
    # than the limit is read to tell that there are more; how many is not counted (total nil).
    def infotable_association_options(table_class, column)
      limit = column[:filter_options_limit] || Infotable.configuration.max_filter_options
      rows = infotable_rows(table_class)
      options = Infotable::Association.new(rows.model, column).options(rows, limit && limit + 1)
      limit && options.size > limit ? [ options.first(limit), nil ] : [ options, options.size ]
    end

    # { "value" => "label" } for the chosen values of a select filter: its options, or for an
    # association column the chosen records among those the table's rows point at
    def infotable_filter_option_labels(table_class, column, values)
      if column[:association] && column[:filter_options].nil?
        rows = infotable_rows(table_class)
        return Infotable::Association.new(rows.model, column).labels(rows, values)
      end

      options, = infotable_filter_options(table_class, column)
      options.select { |option| option.is_a?(Array) }.to_h { |label, value| [ value.to_s, label.to_s ] }
    end

    # The table's query for this request (its `query` block gets the controller), built once
    def infotable_rows(table_class)
      (@infotable_rows ||= {})[table_class] ||= table_class.base_query(controller)
    end

    # Per-page choices for the selector: the table's own options plus the current limit
    def per_page_choices(table_class, current)
      (table_class.pagination_settings[:per_page_options].to_a + [ current ]).compact.map(&:to_i).uniq.sort
    end

    # Determine which filter partial to render based on column type and filter_type
    def filter_type_for_column(column)
      # Explicit filter_type takes precedence
      return column[:filter_type].to_s if column[:filter_type]

      # Otherwise infer from column type
      case column[:type]
      when :string, :text
        "text"
      when :boolean
        "boolean"
      when :integer, :float, :decimal, :number
        "number"
      when :date, :datetime
        "date"
      when :select
        "select"
      else
        "text" # default to text filter
      end
    end
  end
end
