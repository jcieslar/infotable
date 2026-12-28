module Infotable
  class Base
    # Options column accepts; anything else is logged as a probable typo
    COLUMN_OPTIONS = %i[label type sortable searchable filterable visible exportable pinned virtual virtual_sql
                        sql sort_sql value includes formatter formatter_options actions filter_type filter_options
                        filter_options_cache filter_options_limit filter_multi_select width editable aggregate association
                        partial].freeze

    EDIT_MODES = %i[inline modal both].freeze

    # `aggregate:` functions of a footer cell, computed in SQL over every row the table matches
    AGGREGATES = %i[sum avg min max count].freeze

    # A tab above the rows (`scope`): a named narrowing of the table's query. No block: every row.
    # A LIMIT or OFFSET of its own picks rows the way the query's does (see Base.rows_of).
    Scope = Data.define(:name, :label, :block) do
      def apply(query, controller)
        block ? Base.rows_of(block.call(query, controller)) : query
      end
    end

    class << self
      attr_accessor :table_columns, :table_query, :table_query_sql, :pagination_settings, :sort_settings, :height_settings, :infinite_scroll_settings, :row_link_settings, :row_attr_settings, :row_size_settings, :theme_setting, :filters_button_settings, :display_settings, :nil_value_settings, :empty_value_settings, :table_authorize, :checkbox_settings, :batch_action_list, :countless_setting, :url_state_setting, :resizable_columns_setting, :edit_settings, :export_settings

      def inherited(subclass)
        super
        subclass.table_columns = []
        subclass.pagination_settings = {
          per_page: Infotable.configuration.default_per_page,
          per_page_options: Infotable.configuration.per_page_options
        }
        subclass.sort_settings = {}
        subclass.height_settings = {
          min_height: nil, # nil means use global config
          max_height: nil, # nil means use global config
          fill_offset: nil # Integer when the table fills the viewport (table_height :fill)
        }
        subclass.infinite_scroll_settings = {
          enabled: false
        }
        subclass.row_attr_settings = { class: nil, data: nil }
        subclass.row_link_settings = {
          enabled: false,
          url: nil
        }
        subclass.row_size_settings = {
          size: nil # :slim, :mid, :default; nil = the theme's own padding and text size
        }
        subclass.theme_setting = { name: nil, slots: {} } # name nil = Infotable.configuration.theme
        subclass.filters_button_settings = {
          visible: true
        }
        subclass.display_settings = {
          title: nil,
          subtitle: nil
        }
        subclass.nil_value_settings = {
          value: nil # nil means use global config
        }
        subclass.empty_value_settings = {
          value: nil # nil means use global config
        }
        subclass.checkbox_settings = { enabled: false, id_method: :id }
        subclass.batch_action_list = []
        subclass.countless_setting = false
        subclass.url_state_setting = nil
        subclass.resizable_columns_setting = nil
        subclass.edit_settings = { mode: nil, authorize: nil, update: nil } # mode nil = :inline
        subclass.export_settings = { formats: nil, on_export: nil } # formats nil = CSV only; :max_rows only once set

        inherit_from_parent(subclass)
      end

      # Copy parent table definition so a subclass can extend it
      def inherit_from_parent(subclass)
        parent = subclass.superclass
        return if parent == Infotable::Base || parent.table_columns.nil?

        subclass.table_columns = parent.table_columns.map(&:dup)
        subclass.table_query = parent.table_query
        subclass.table_query_sql = parent.table_query_sql
        subclass.table_authorize = parent.table_authorize
        subclass.checkbox_settings = parent.checkbox_settings.dup
        subclass.batch_action_list = parent.batch_action_list
        subclass.countless_setting = parent.countless_setting
        subclass.url_state_setting = parent.url_state_setting
        subclass.resizable_columns_setting = parent.resizable_columns_setting
        subclass.instance_variable_set(:@toolbar_setting, parent.instance_variable_get(:@toolbar_setting))
        %i[@scope_list @default_scope_name @scope_counts_setting @theme_switcher_setting @row_detail_setting @live_updates_setting].each { subclass.instance_variable_set(_1, parent.instance_variable_get(_1)) }
        subclass.instance_variable_set(:@export_column_names, parent.instance_variable_get(:@export_column_names)&.dup)
        %i[pagination_settings sort_settings height_settings infinite_scroll_settings row_link_settings row_attr_settings
           row_size_settings theme_setting filters_button_settings display_settings
           nil_value_settings empty_value_settings edit_settings export_settings].each do |attr|
          subclass.public_send("#{attr}=", parent.public_send(attr).dup)
        end
      end

      # Define data source using ActiveRecord.
      # The block receives the controller (current_user, params, ...) for per-request scoping:
      #   query { |controller| Post.where(account: controller.current_account) }
      def query(&block)
        @table_query = block
      end

      # Skip SELECT COUNT(*) (slow on big tables): no total, no page numbers, only prev/next.
      def countless(enabled = true)
        @countless_setting = enabled
      end

      # Keep search, filters, sort and page in the page's address bar (shareable links, working Back
      # button). Default: Infotable.configuration.url_state. Turn it off for tables in modals/tabs
      # or when several unrelated tables should not fight over the URL.
      def url_state(enabled = true)
        @url_state_setting = enabled
      end

      # Drag handles on the column headers (and arrow keys on the focused handle) to change
      # column widths; widths are remembered per browser. Double-click resets one column.
      #   resizable_columns false
      def resizable_columns(enabled = true)
        @resizable_columns_setting = enabled
      end

      def resizable_columns?
        @resizable_columns_setting.nil? ? true : @resizable_columns_setting ? true : false
      end

      def url_state?
        @url_state_setting.nil? ? Infotable.configuration.url_state : @url_state_setting ? true : false
      end

      def countless?
        @countless_setting ? true : false
      end

      # Tabs above the rows, each a narrowing of the query; search and filters apply inside the chosen
      # one. The block gets the query and the controller; without a block the tab shows every row.
      # The first scope is the default unless one says `default: true`. The URL carries ?scope=name.
      #   scope :all
      #   scope :active, label: "Active", default: true do |query| query.where(active: true) end
      #   scope :mine do |query, controller| query.where(owner: controller.current_user) end
      def scope(name, label: nil, default: false, &block)
        name = name.to_sym
        raise ArgumentError, "scope :#{name} is defined twice in #{self.name || 'the table'}" if scopes.any? { _1.name == name }
        raise ArgumentError, "scope :#{name}: :#{@default_scope_name} is already the default scope" if default && @default_scope_name

        @scope_list = [ *scopes, Scope.new(name: name, label: label || name.to_s.humanize, block: block) ].freeze
        @default_scope_name = name if default
      end

      def scopes
        @scope_list || []
      end

      # The scope a request names (unknown or blank: the default scope); nil when there are no scopes
      def scope_for(name)
        scopes.find { _1.name.to_s == name.to_s } || scopes.find { _1.name == @default_scope_name } || scopes.first
      end

      # Row counts on the scope tabs (one COUNT per scope); off with `scope_counts false` or `countless`
      def scope_counts(enabled = true)
        @scope_counts_setting = enabled
      end

      # The tabs show row counts: the table has scopes, and neither `scope_counts false` nor `countless`
      def scope_counts?
        scopes.any? && @scope_counts_setting != false && !countless?
      end

      # Row checkboxes without bulk actions (e.g. to read the selection from your own JS)
      def checkbox_column(enabled: true, id_method: :id)
        @checkbox_settings = { enabled: enabled, id_method: id_method }
      end

      # Bulk actions (an Infotable::BatchAction each); defining any turns the checkbox column on.
      # `batch_actions do action ... end` sets the list, `batch_action` adds one to it.
      #   batch_action :archive, handler: ->(posts) { posts.update_all(archived: true) }
      def batch_actions(&block)
        builder = Infotable::BatchAction::Builder.new
        builder.instance_eval(&block)
        @batch_action_list = builder.actions.freeze
      end

      def batch_action(name, **options)
        raise ArgumentError, "batch action :#{name} is defined twice in #{self.name || 'the table'}" if find_batch_action(name)

        @batch_action_list = [ *@batch_action_list, Infotable::BatchAction.build(name, options) ].freeze
      end

      def find_batch_action(name)
        @batch_action_list.find { _1.name.to_s == name.to_s }
      end

      # For the endpoint of a `url:` action, which gets the ids from the browser: the rows of the
      # table's query among `ids` that the action applies to (its `if:`), as a relation
      #   posts = PostsTable.batch_scope(:publish, params[:ids], self)
      def batch_scope(name, ids, controller)
        action = find_batch_action(name) or raise ArgumentError, "#{self.name} has no batch action :#{name}"
        action.target(self, base_query(controller), Infotable::BatchSelection.parse(ids: ids), controller).records
      end

      def checkbox_enabled?
        @checkbox_settings[:enabled] || @batch_action_list.any?
      end

      def checkbox_value(record)
        record.public_send(@checkbox_settings[:id_method])
      end

      # The id method when it is a column of `model`: rows are then picked by it in SQL
      def checkbox_id_column(model)
        method = @checkbox_settings[:id_method].to_s
        method if model.column_names.include?(method)
      end

      # Ids of every row the query matches (the "select all matching" button), at most `limit`.
      # Plucks when the id method is a plain column of an ungrouped query, loads records otherwise.
      # With a batch action that has an `if:`, only the rows it applies to.
      def checkbox_ids(query, limit = nil, action: nil, controller: nil)
        return applicable_checkbox_ids(query, limit, action, controller) if action&.conditional?

        method = @checkbox_settings[:id_method]
        # Without a cap the order is irrelevant (and costs a sort); with one, the table's own order
        # decides which rows make it in, so a capped selection is the first N rows the user sees
        scope = limit ? query.limit(limit) : query.reorder(nil)
        model = query.model

        if model.column_names.include?(method.to_s) && scope.group_values.empty? && scope.having_clause.empty?
          scope.pluck(model.arel_table[method])
        else
          scope.map { |record| checkbox_value(record) }
        end
      end

      def applicable_checkbox_ids(query, limit, action, controller)
        ids = []
        catch(:full) do
          Infotable::Batches.each(limit ? query : query.reorder(nil), of: 1000) do |records|
            records.each do |record|
              next unless action.applies_to?(record, controller)

              ids << checkbox_value(record)
              throw :full if limit && ids.size >= limit
            end
          end
        end
        ids
      end
      private :applicable_checkbox_ids

      # Per-table access check. Block receives the controller; falsy => 403.
      #   authorize { |controller| controller.current_user&.admin? }
      def authorize(&block)
        @table_authorize = block
      end

      def authorized?(context = nil)
        @table_authorize.nil? || @table_authorize.call(context) ? true : false
      end

      # How `editable:` columns are edited: :inline (default; double-click, Enter or F2 on the cell),
      # :modal (an edit button per row opens a form with every editable column) or :both.
      def edit_mode(mode)
        raise ArgumentError, "Invalid edit mode: #{mode.inspect}. Must be one of #{EDIT_MODES.join(', ')}" unless EDIT_MODES.include?(mode)

        @edit_settings[:mode] = mode
      end

      def edit_mode_value
        @edit_settings[:mode] || :inline
      end

      # Who may edit a row, checked after `authorize` on every edit and save (falsy => 403). Rows it
      # refuses render without edit controls, so it runs once per row: keep it cheap.
      #   authorize_edit { |controller, record| record.user_id == controller.current_user.id }
      def authorize_edit(&block)
        @edit_settings[:authorize] = block
      end

      def edit_authorized?(controller, record)
        @edit_settings[:authorize].nil? || @edit_settings[:authorize].call(controller, record) ? true : false
      end

      # How an edit is saved. `attributes` holds only the editable attributes the request sent.
      # Truthy => saved; falsy => the form comes back with record.errors. Default: record.update(attributes).
      #   on_update { |record, attributes, controller| record.update(attributes.merge(editor: controller.current_user)) }
      def on_update(&block)
        @edit_settings[:update] = block
      end

      def update_record(record, attributes, controller)
        saved = @edit_settings[:update] ? @edit_settings[:update].call(record, attributes, controller) : record.update(attributes)
        saved ? true : false
      end

      def editable_columns
        columns.select { |col| col[:editor] }
      end

      def inline_editing?
        edit_mode_value != :modal && editable_columns.any?
      end

      def modal_editing?
        edit_mode_value != :inline && editable_columns.any?
      end

      # Define data source using raw SQL
      # Raw SQL data source. The SQL becomes a sub-select aliased as the model's table, so
      # filters, search, sorting, pagination and export work like with `query`:
      #   query_sql "SELECT u.*, COUNT(p.id) AS posts_n FROM users u LEFT JOIN posts p ON ... GROUP BY u.id", model: User
      # The SQL is developer-defined (never interpolate request input into it).
      def query_sql(sql, model:)
        raise ArgumentError, "query_sql requires a model: (an ActiveRecord class used for types and the table alias)" unless model.respond_to?(:table_name)

        @table_query_sql = { sql: sql.to_s, model: model }
      end

      # Define a column
      def column(name, **options)
        @table_columns ||= []
        unknown = options.keys - COLUMN_OPTIONS
        if unknown.any? && defined?(Rails) && Rails.logger
          Rails.logger.warn("[Infotable] #{self.name || 'table'}: column :#{name} ignores unknown option(s) #{unknown.map(&:inspect).join(', ')}")
        end
        if options[:partial] && options[:formatter]
          raise ArgumentError, "column :#{name}: partial: and formatter: cannot be combined (the partial renders the cell)"
        end
        type = options[:type] || :string

        # Determine width - use custom if provided and not blank, otherwise use default
        width = if options[:width].present?
          options[:width]
        else
          default_column_width(type)
        end

        column_definition = {
          name: name,
          label: options[:label] || name.to_s.tr("_", " "),
          type: type,
          sortable: options.fetch(:sortable, false),
          searchable: options.fetch(:searchable, false),
          filterable: options.fetch(:filterable, false),
          visible: options.fetch(:visible, true),
          exportable: options.fetch(:exportable, !%i[action actions].include?(type)), # false keeps the column out of exports
          pinned: options[:pinned], # :left, :right, or nil
          virtual: options.fetch(:virtual, false), # Virtual/computed columns (aggregates, subqueries)
          virtual_sql: options[:virtual_sql], # SQL expression for aggregate columns (used in HAVING clause)
          sql: options[:sql], # Row-level SQL expression for filtering/sorting (WHERE), e.g. "authors.name"
          sort_sql: options[:sort_sql], # Overrides :sql for ORDER BY only, e.g. filter by id, sort by name
          value: options[:value], # ->(record) { ... } reads the cell value when it is not a record attribute
          includes: options[:includes], # association(s) to preload for this column (avoids N+1), e.g. :author
          formatter: options[:formatter],
          formatter_options: options[:formatter_options],
          partial: options[:partial]&.to_s, # the host app's partial renders the cell (locals: record, value, column)
          actions: options[:actions], # For action columns (deprecated - use formatter_options)
          filter_type: options[:filter_type],
          filter_options: options[:filter_options],
          filter_options_cache: options[:filter_options_cache], # e.g. 5.minutes: cache a Proc's result (not for per-user options)
          filter_options_limit: options[:filter_options_limit], # max <option>s rendered; default Infotable.configuration.max_filter_options
          filter_multi_select: options.fetch(:filter_multi_select, false),
          width: width
        }
        apply_association(column_definition, options[:association]) if options[:association]
        column_definition[:editor] = Infotable::Editor.build(column_definition, options[:editable]) if options[:editable]
        column_definition[:aggregate] = parse_aggregate(column_definition, options[:aggregate]) if options[:aggregate]
        @table_columns << column_definition
      end

      # `association:` (see Infotable::Association): a select filter on the foreign key, the
      # association preloaded for the cells
      def apply_association(column, value)
        column[:association] = Infotable::Association.parse(column[:name], value)
        column[:filter_type] ||= :select
        column[:includes] ||= column[:association][:name]
        return if column[:filter_type].to_sym == :select

        raise ArgumentError, "column :#{column[:name]}: an association: column filters with filter_type: :select"
      end
      private :apply_association

      def parse_aggregate(column, function)
        where = "column :#{column[:name]}"
        raise ArgumentError, "#{where}: aggregate: must be one of #{AGGREGATES.join(', ')} (got #{function.inspect})" unless AGGREGATES.include?(function)
        if column[:sql].blank? && !column[:virtual] && (column[:value] || column[:association] || %i[action actions].include?(column[:type]))
          raise ArgumentError, "#{where}: aggregate: runs in SQL, so a value:, association: or action column needs sql: (the expression to aggregate)"
        end

        function
      end
      private :parse_aggregate

      # Get default width based on column type
      def default_column_width(type)
        case type
        when :boolean
          "80px"
        when :date
          "120px"
        when :datetime
          "180px"
        when :integer
          "100px"
        when :decimal, :float, :currency
          "120px"
        when :badge, :status
          "120px"
        when :action, :actions
          "100px"
        when :text
          "300px"
        when :string
          "200px"
        else
          "200px"
        end
      end

      # Set pagination per_page
      def per_page(value)
        @pagination_settings[:per_page] = value
      end

      # Set per_page options
      def per_page_options(values)
        @pagination_settings[:per_page_options] = values
      end

      # Set default sort
      def default_sort(column, direction = :asc)
        @sort_settings = { column: column, direction: direction }
      end

      # Set table minimum height
      def table_min_height(value)
        @height_settings[:min_height] = value
      end

      # Set table maximum height
      def table_max_height(value)
        @height_settings[:max_height] = value
      end

      # Size the table to the viewport: the rows area grows until the bottom of the table (and its
      # pagination) sits `offset` pixels above the bottom of the window, and follows window resizes.
      # table_min_height still applies as a floor. :fixed (default) uses table_max_height.
      # @example
      #   table_height :fill
      #   table_height :fill, offset: 32
      def table_height(mode, offset: 16)
        unless [ :fill, :fixed ].include?(mode)
          raise ArgumentError, "Invalid table height: #{mode}. Must be one of fill, fixed"
        end
        raise ArgumentError, "offset must be a non-negative Integer" unless offset.is_a?(Integer) && offset >= 0

        @height_settings[:fill_offset] = mode == :fill ? offset : nil
      end

      # Pixels to keep free below the table when it fills the viewport, nil for a fixed height
      def fill_offset
        @height_settings[:fill_offset]
      end

      def fill_height?
        !fill_offset.nil?
      end

      # Enable/disable infinite scroll
      def infinite_scroll(enabled)
        @infinite_scroll_settings[:enabled] = enabled
      end

      # Check if infinite scroll is enabled
      def infinite_scroll_enabled?
        @infinite_scroll_settings[:enabled]
      end

      # Configure row link
      # @param url [Proc, String] - URL generator (Proc receives record) or static URL
      # @example
      #   row_link ->(record) { "/comments/#{record.id}" }
      #   row_link "/posts/show"
      def row_link(url)
        @row_link_settings[:enabled] = true
        @row_link_settings[:url] = url
      end

      # Check if row link is enabled
      def row_link_enabled?
        @row_link_settings[:enabled]
      end

      # Get row link URL for a record
      def row_link_url(record)
        return nil unless row_link_enabled?

        url_generator = @row_link_settings[:url]
        if url_generator.is_a?(Proc)
          url_generator.call(record)
        else
          url_generator
        end
      end

      # Extra CSS classes per row: a String, or a Proc that receives the record (nil/false adds nothing).
      # Tailwind only generates classes it can see in your source, so write them out in full.
      # @example
      #   row_class ->(order) { "bg-red-50" if order.overdue? }
      def row_class(value = nil, &block)
        @row_attr_settings[:class] = value || block
      end

      def row_classes_for(record)
        setting = @row_attr_settings[:class]
        (setting.respond_to?(:call) ? setting.call(record) : setting).presence
      end

      # Extra data-* attributes per row: a Proc that receives the record and returns a Hash
      # ({ post_id: 1 } becomes data-post-id="1"). Handy for your own Stimulus controllers.
      # @example
      #   row_data ->(post) { { post_id: post.id, status: post.status } }
      def row_data(value = nil, &block)
        @row_attr_settings[:data] = value || block
      end

      def row_data_for(record)
        setting = @row_attr_settings[:data]
        data = setting.respond_to?(:call) ? setting.call(record) : setting
        data.is_a?(Hash) ? data : {}
      end

      # Clicking a row (not a link, button or input inside it) fires a cancelable
      # `infotable:row-click` event on the row (detail: { id, url, data }). If nothing calls
      # preventDefault() and the table has a row_link, the click falls back to following it.
      # @example
      #   row_click true
      def row_click(enabled = true)
        @row_link_settings[:click] = enabled ? true : false
      end

      def row_click?
        @row_link_settings[:click] ? true : false
      end

      # Rows react to clicks (row_link and/or row_click)
      def row_clickable?
        row_link_enabled? || row_click?
      end

      # Expandable rows: a toggle at the start of each row opens a full-width row below it, which
      # loads the URL into a lazy turbo-frame. The block gets the record and runs in the view, so
      # helpers work (`main_app.` for the app's routes); nil leaves that row without a toggle.
      # @example
      #   row_detail { |order| main_app.order_details_path(order) }
      #   row_detail ->(order) { "/orders/#{order.id}/details" }
      def row_detail(url = nil, &block)
        url ||= block
        raise ArgumentError, "row_detail takes a block (or a Proc) that returns a record's detail URL" unless url.respond_to?(:call)

        @row_detail_setting = url
      end

      def row_detail?
        @row_detail_setting ? true : false
      end

      # The detail URL of a record; the block runs in `view` when one is given
      def row_detail_url(record, view = nil)
        view ? view.instance_exec(record, &@row_detail_setting) : @row_detail_setting.call(record)
      end

      # Rows follow changes the app broadcasts (Infotable.broadcast_row_update, broadcast_row_remove,
      # broadcast_refresh) on every page that shows the table. The page subscribes to a signed stream
      # of this table; the block (it gets the controller) splits it, e.g. one per account, and nil
      # keeps that page off the stream. See Infotable::LiveUpdates.
      # @example
      #   live_updates
      #   live_updates { |controller| controller.current_account }
      def live_updates(enabled = true, &block)
        @live_updates_setting = enabled ? (block || true) : nil
      end

      def live_updates?
        @live_updates_setting ? true : false
      end

      # What a page subscribes to: nil without live updates, when `authorize` refuses or the block returns nil
      def live_stream(controller)
        return unless live_updates? && authorized?(controller)
        return Infotable::LiveUpdates.streamables(self) unless @live_updates_setting.respond_to?(:call)

        to = @live_updates_setting.call(controller)
        Infotable::LiveUpdates.streamables(self, to) if to
      end

      # Set row size (padding and text size); replaces those slots of the table's theme
      # @param size [Symbol] - Row size (:slim, :mid, :default)
      # @example
      #   row_size :slim
      #   row_size :mid
      #   row_size :default
      def row_size(size)
        valid_sizes = [ :slim, :mid, :default ]
        unless valid_sizes.include?(size)
          raise ArgumentError, "Invalid row size: #{size}. Must be one of #{valid_sizes.join(', ')}"
        end
        @row_size_settings[:size] = size
      end

      # Get current row size (:default when the table leaves it to its theme)
      def row_size_value
        @row_size_settings[:size] || :default
      end

      # Deprecated: use `row_size :slim` (`slim_rows false` is the same as leaving row_size out)
      def slim_rows(enabled = true)
        Infotable.deprecator.warn("slim_rows is deprecated and will be removed in Infotable 2.0. Use `row_size :slim` instead (for `slim_rows false`, leave row_size out).")
        @row_size_settings[:size] = enabled ? :slim : nil
      end

      # Deprecated: use `row_size_value == :slim`
      def slim_rows_enabled?
        Infotable.deprecator.warn("slim_rows_enabled? is deprecated and will be removed in Infotable 2.0. Use `row_size_value == :slim` instead.")
        row_size_value == :slim
      end

      # The look of the table: a built-in theme (:default, :compact, :comfortable) or one added with
      # `config.register_theme`, with some slots replaced if you like. Without a name, the slots are
      # replaced on the inherited theme (or `config.theme`). See Infotable::Themes::SLOTS.
      # @example
      #   theme :compact
      #   theme :comfortable, th: "text-sm font-bold text-gray-900", pinned_cell: "!bg-white"
      #   theme td: "text-gray-900"
      def theme(name = nil, **slot_overrides)
        raise ArgumentError, "theme takes a theme name and/or slot overrides" if name.nil? && slot_overrides.empty?

        Infotable::Themes.fetch(name || :default).merge(slot_overrides) # unknown names and slots fail here, not at render
        @theme_setting = if name
          { name: name.to_sym, slots: slot_overrides }
        else
          { name: @theme_setting[:name], slots: @theme_setting[:slots].merge(slot_overrides) }
        end
      end

      # The Infotable::Theme the views render with: the table's theme (or config.theme), then
      # `row_size` (padding and text size), then the slots the table replaced. A theme picked for one
      # render (`infotable ..., theme:` or the theme switcher) replaces the theme and its row size;
      # the replaced slots still apply.
      def table_theme(name = nil)
        theme = Infotable::Themes.fetch(name || theme_name)
        theme = theme.merge(Infotable::Themes::ROW_SIZES.fetch(@row_size_settings[:size])) if @row_size_settings[:size] && name.nil?
        theme.merge(@theme_setting[:slots])
      end

      # The name of the table's theme (`theme`, else config.theme)
      def theme_name
        (@theme_setting[:name] || Infotable.configuration.theme).to_sym
      end

      # Lets users switch the table between themes in the columns drawer; the browser remembers the
      # choice per table. Without names: compact, default and comfortable. On for every table with
      # `config.theme_switcher = true`; `theme_switcher false` turns it off for one.
      #   theme_switcher
      #   theme_switcher :default, :brand
      def theme_switcher(*names)
        @theme_switcher_setting = if names == [ false ] || names == [ true ] || names.empty?
          names != [ false ]
        else
          names.map { Infotable::Themes.fetch(_1).name.to_sym }.uniq.freeze # unknown names fail here
        end
      end

      # The themes the switcher offers (empty: no switcher)
      def theme_switcher_themes
        setting = @theme_switcher_setting.nil? ? Infotable.configuration.theme_switcher : @theme_switcher_setting
        case setting
        when Array then setting
        when true then Infotable::Themes::SWITCHER
        else []
        end
      end

      # Show/hide filters button
      # @param visible [Boolean] - Whether to show the filters button
      # @example
      #   show_filters_button false
      def show_filters_button(visible = true)
        @filters_button_settings ||= { visible: true }
        @filters_button_settings[:visible] = visible
      end

      # Where the controls live. :header (default) is the bar above the table with title, search,
      # export and filters buttons. :rail hides that bar and puts filters, columns, export and
      # refresh on a slim vertical rail at the table's right edge; search moves into the drawer.
      # @example
      #   toolbar :rail
      def toolbar(mode)
        unless [ :header, :rail ].include?(mode)
          raise ArgumentError, "Invalid toolbar: #{mode}. Must be one of header, rail"
        end
        @toolbar_setting = mode
      end

      def toolbar_mode
        @toolbar_setting || :header
      end

      def rail_toolbar?
        toolbar_mode == :rail
      end

      # Check if filters button is visible
      def filters_button_visible?
        @filters_button_settings ||= { visible: true }
        @filters_button_settings[:visible]
      end

      # Set table title
      # @param text [String] - The title to display above the table
      # @example
      #   table_title "User Management"
      def table_title(text)
        @display_settings ||= { title: nil, subtitle: nil }
        @display_settings[:title] = text
      end

      # Set table subtitle
      # @param text [String] - The subtitle to display below the title
      # @example
      #   table_subtitle "Manage all users in the system"
      def table_subtitle(text)
        @display_settings ||= { title: nil, subtitle: nil }
        @display_settings[:subtitle] = text
      end

      # Get table title
      def title
        @display_settings ||= { title: nil, subtitle: nil }
        @display_settings[:title]
      end

      # Get table subtitle
      def subtitle
        @display_settings ||= { title: nil, subtitle: nil }
        @display_settings[:subtitle]
      end

      # Set nil value placeholder
      # @param text [String] - The text to display for nil values
      # @example
      #   nil_value "N/A"
      #   nil_value ""
      def nil_value(text)
        @nil_value_settings ||= { value: nil }
        @nil_value_settings[:value] = text
      end

      # Get nil value placeholder (table-specific or global)
      def nil_value_placeholder
        @nil_value_settings ||= { value: nil }
        @nil_value_settings[:value].nil? ? Infotable.configuration.nil_value : @nil_value_settings[:value]
      end

      # Set empty value placeholder
      # @param text [String] - The text to display for empty strings
      # @example
      #   empty_value "N/A"
      #   empty_value ""
      def empty_value(text)
        @empty_value_settings ||= { value: nil }
        @empty_value_settings[:value] = text
      end

      # Get empty value placeholder (table-specific or global)
      def empty_value_placeholder
        @empty_value_settings ||= { value: nil }
        @empty_value_settings[:value].nil? ? Infotable.configuration.empty_value : @empty_value_settings[:value]
      end

      # Get minimum height (table-specific or global)
      def min_height
        @height_settings[:min_height] || Infotable.configuration.table_min_height
      end

      # Get maximum height (table-specific or global)
      def max_height
        @height_settings[:max_height] || Infotable.configuration.table_max_height
      end

      # The table's rows: the `query` block's relation (see rows_of) or the query_sql sub-select
      def base_query(context = nil)
        if @table_query
          rows_of(@table_query.call(context))
        elsif @table_query_sql
          model = @table_query_sql[:model]
          model.from(Arel.sql("(#{@table_query_sql[:sql]}) AS #{model.connection.quote_table_name(model.table_name)}"))
        else
          raise Infotable::Error, "No query or query_sql defined for #{name}"
        end
      end

      # A relation whose LIMIT or OFFSET picks its rows (`order(age: :desc).limit(10)`) as the same
      # relation without them, kept to the primary keys the LIMIT picks (a sub-select with the
      # query's ORDER BY): paging, counts, filters, search, sorting and totals then work inside those
      # rows instead of replacing the LIMIT, and its joins, grouping, ORDER BY and preloads stay.
      # Without a primary key to pick rows by (none, or a GROUP BY without it) the relation becomes a
      # sub-select aliased as the model's table, like query_sql. Any other relation is returned as it is.
      def rows_of(query)
        return query unless query.limit_value || query.offset_value

        model = query.model
        return rows_as_sub_select(query) unless rows_are_records?(query)

        table = model.arel_table
        picked = query.select_values.empty? ? query.select(table[Arel.star]) : query
        picked = picked.select(table[model.primary_key].as("infotable_row_id"))
        ids = model.unscoped.from(picked, "infotable_rows").select(Arel.sql("infotable_rows.infotable_row_id"))
        query.unscope(:limit, :offset).where(model.primary_key => ids)
      end

      # Each row of the query is one record: the model has a single-column primary key and the
      # query is not grouped, or groups by that key
      def rows_are_records?(query)
        model = query.model
        key = model.primary_key
        return false unless key.is_a?(String)
        return true if query.group_values.empty?

        groups = query.arel.ast.cores.first.groups.map { model.connection.visitor.compile(_1) }
        groups.join(",").delete(%("`)).split(",").map { _1.strip.downcase }.intersect?([ key, "#{model.table_name}.#{key}" ])
      end
      private :rows_are_records?

      def rows_as_sub_select(query)
        model = query.model
        preloads = query.preload_values + query.includes_values + query.eager_load_values
        rows = model.unscoped.from(query, model.connection.quote_table_name(model.table_name))
        preloads.any? ? rows.preload(*preloads) : rows
      end
      private :rows_as_sub_select

      # Raw cell value of a record for a column (value: proc, attribute or association)
      def cell_value(record, column)
        return column[:value].call(record) if column[:value]
        return Infotable::Association.new(record.class, column).label_of(record) if column[:association]

        name = column[:name]
        # A defined reader is called directly: `try` asks Active Record's respond_to? first, which
        # costs as much as the read itself (an unselected column raises either way)
        value = record.class.public_method_defined?(name) ? record.public_send(name) : record.try(name)
        value || record[name]
      end

      # Associations to preload for the table's columns (deduplicated)
      def preloads
        columns.flat_map { |col| Array.wrap(col[:includes]) }.uniq
      end

      # Get all columns
      def columns
        @table_columns || []
      end

      # Columns with a footer total (`aggregate:`)
      def aggregate_columns
        columns.select { |col| col[:aggregate] }
      end

      # The footer totals over every row `query` matches (not one page), in one SQL query:
      # { column name => value }. The query becomes a sub-select, so grouped (virtual_sql) and
      # query_sql tables work: a virtual column is aggregated by its alias, a sql: column by its
      # expression, any other column as table.column. async: true answers an ActiveRecord::Promise
      # of them (the query runs on the async query executor, or right away without one).
      def aggregate_values(query, async: false)
        aggregated = aggregate_columns
        return {} if aggregated.empty?

        model = query.model
        connection = model.connection
        inner = rows_of(query).unscope(:order) # a LIMIT's ORDER BY stays inside rows_of's sub-select
        inner = inner.select(model.arel_table[Arel.star]) if inner.select_values.empty?

        selects = aggregated.each_with_index.map do |column, i|
          ref = if column[:virtual] && column[:sql].blank?
            "infotable_footer.#{connection.quote_column_name(column[:name])}"
          else
            inner = inner.select(Arel.sql("#{column[:sql].presence || "#{model.table_name}.#{column[:name]}"} AS infotable_value_#{i}"))
            "infotable_footer.infotable_value_#{i}"
          end
          "#{column[:aggregate].upcase}(#{ref}) AS infotable_aggregate_#{i}"
        end

        sql = "SELECT #{selects.join(', ')} FROM (#{inner.to_sql}) infotable_footer"
        connection.select_all(sql, "Infotable aggregates", async: async).then do |result|
          values = aggregated.one? ? [ result.cast_values.first ] : result.cast_values.first
          aggregated.zip(values).to_h { |column, value| [ column[:name], cast_aggregate(model, column, value) ] }
        end
      end

      # SQLite returns plain numbers and strings: read sum/min/max of a model attribute the way the
      # model does (BigDecimal for decimals, Time for datetimes). An average stays a number.
      def cast_aggregate(model, column, value)
        return value.to_i if column[:aggregate] == :count
        return value if value.nil? || column[:aggregate] == :avg || column[:virtual] || column[:sql].present?

        model.type_for_attribute(column[:name].to_s).deserialize(value)
      end
      private :cast_aggregate

      # Get virtual (computed/aggregated) columns
      def virtual_columns
        columns.select { |col| col[:virtual] }
      end

      # Get non-virtual (regular database) columns
      def regular_columns
        columns.reject { |col| col[:virtual] }
      end

      # Get visible columns
      def visible_columns
        columns.select { |col| col[:visible] }
      end

      # Columns an export may contain (action columns and `exportable: false` are left out)
      def exportable_columns
        columns.select { |col| col[:exportable] }
      end

      # Which columns an export contains and in which order, when the user has not chosen:
      #   export_columns :name, :email, :created_at
      # Without it the export uses the visible, exportable columns in table order. With it, the
      # list is also the pool the user can pick from (visible_columns can only narrow and reorder it).
      def export_columns(*names)
        @export_column_names = names.flatten.map(&:to_sym)
      end

      def export_column_names
        @export_column_names
      end

      # The formats of the export button, in menu order (default: CSV only). :xlsx needs the caxlsx gem.
      #   export_formats :csv, :xlsx, :json
      def export_formats(*names)
        @export_settings[:formats] = Infotable::Export.formats(names)
      end

      # The table's export formats (Infotable::Export::Format)
      def export_format_list
        @export_settings[:formats] || [ Infotable::Export::FORMATS[:csv] ]
      end

      # The export format a request names (nil: the table's first); nil when the table does not offer it
      def export_format(name = nil)
        name.nil? ? export_format_list.first : export_format_list.find { _1.name.to_s == name }
      end

      # The most rows an export may hold; when more rows match, the export is refused and the user is
      # asked to narrow the search or filters (a cut file would pass for the whole result). nil: no
      # limit. Default: Infotable.configuration.max_export_rows.
      #   max_export_rows 50_000
      def max_export_rows(rows)
        unless rows.nil? || (rows.is_a?(Integer) && rows.positive?)
          raise ArgumentError, "max_export_rows must be a positive Integer or nil (got #{rows.inspect})"
        end

        @export_settings[:max_rows] = rows
      end

      # The most rows an export in `format` may hold (nil: no limit): max_export_rows, and what a
      # file of the format can hold
      def export_row_limit(format)
        [ max_export_rows_value, format.max_rows ].compact.min
      end

      # The table's max_export_rows, else config.max_export_rows (nil: no limit)
      def max_export_rows_value
        @export_settings.fetch(:max_rows) { Infotable.configuration.max_export_rows }
      end

      # Runs before every export is sent, e.g. for an audit log, with an Infotable::Export::Context
      # (table, controller, format, rows, columns, filters, search, sort, scope). An exception stops
      # the export. Not called for a refused export (`max_export_rows`).
      #   on_export { |export| AuditLog.create!(user: export.controller.current_user, table: export.table.name, rows: export.rows) }
      def on_export(&block)
        @export_settings[:on_export] = block
      end

      def notify_export(context)
        @export_settings[:on_export]&.call(context)
      end

      # The columns to export, as column definitions in export order. `requested` is the list of
      # names the browser sends (the user's visible columns in their on-screen order).
      def columns_for_export(requested = nil)
        pool = exportable_columns
        pool = export_column_names.map { |name| pool.find { |col| col[:name] == name } || raise(ArgumentError, "export_columns: unknown or non-exportable column #{name.inspect} in #{self.name}") } if export_column_names

        by_name = pool.index_by { |col| col[:name].to_s }
        picked = Array(requested).map { |name| by_name[name.to_s] }.compact.uniq
        return picked if picked.any?

        export_column_names ? pool : pool.select { |col| col[:visible] }
      end

      # Get sortable columns
      def sortable_columns
        columns.select { |col| col[:sortable] }
      end

      # Get filterable columns
      def filterable_columns
        columns.select { |col| col[:filterable] }
      end

      # Get searchable columns
      def searchable_columns
        columns.select { |col| col[:searchable] }
      end
    end
  end
end
