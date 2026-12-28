module Infotable
  # What one request asks of a table, read from its params the way the URL carries them (page,
  # per_page, sort, filters, search, scope), and the rows that gives: the table's query, scope,
  # filters, search and sort, then the page. `context` is what the table's blocks receive as the
  # controller. The engine's TablesController and Infotable::TestHelpers both read tables through it.
  class TableQuery
    include Pagy::Method

    MAX_SORTS = 3
    MAX_PER_PAGE = 500
    MAX_PAGE = 1_000_000

    # Pagy reads page and limit from the request unless given; both are given, so it gets none
    PAGY_REQUEST = { base_url: "", path: "", params: {}.freeze }.freeze

    attr_reader :table_class, :page, :per_page, :sorts, :filters, :search, :scope

    def initialize(table_class, params, context)
      @table_class = table_class
      @params = params
      @context = context
      @page = params[:page].to_s.to_i.clamp(1, MAX_PAGE)
      @per_page = sanitize_per_page(scalar_param(:per_page))
      @sorts = parse_sorts
      @filters = params[:filters].respond_to?(:to_unsafe_h) ? params[:filters] : {}
      @search = scalar_param(:search).to_s.strip.presence
      @scope = table_class.scope_for(scalar_param(:scope))
    end

    # Base query + scope + filters + search + sorting, shared by the page, ids, footer and export
    def relation(scope = @scope)
      query = table_class.base_query(@context)
      query = scope.apply(query, @context) if scope

      if @filters.present?
        query = Infotable::FilterProcessor.new(query, table_class, @filters).apply
      end

      if @search
        query = Infotable::SearchProcessor.new(query, table_class, @search).apply
      end

      query = apply_sorting(query)
      table_class.preloads.any? ? query.preload(*table_class.preloads) : query
    end

    # The requested page of `query`: [pagy, records], the records loaded (`records.any?` in a view
    # would otherwise be a query of its own). A page past the end gives the first page.
    def paginate(query)
      paginate_page(query, @page)
    rescue Pagy::RangeError
      paginate_page(query, 1)
    end

    # Rows in each scope tab under the current filters and search; the current scope's is `total`
    # (the page's own count). `pending`: counts already started, scope name => promise.
    def scope_counts(total, pending = nil)
      table_class.scopes.to_h do |scope|
        next [ scope.name, total ] if scope == @scope

        [ scope.name, pending ? pending[scope.name].value : scope_count(scope) ]
      end
    end

    def scope_count(scope, async: false)
      count_rows(relation(scope), async: async)
    end

    # Rows `query` matches, counted up to `up_to` (nil: all), so "more than N?" reads at most N + 1 rows
    def count(query, up_to: nil)
      count_rows(up_to ? query.limit(up_to) : query)
    end

    # The sort the rows get: the request's, else the table's default_sort ([[column, direction], ...])
    def applied_sorts
      @sorts.presence || default_sorts
    end

    private

    def paginate_page(query, page)
      pagy, records =
        if table_class.countless?
          pagy(:countless, query, limit: @per_page, page: page, raise_range_error: true, request: PAGY_REQUEST)
        else
          pagy(:offset, query, count: count_rows(query), limit: @per_page, page: page, raise_range_error: true, request: PAGY_REQUEST)
        end
      [ pagy, records.to_a ]
    end

    # Without the ORDER BY, which a grouped count would keep while it may name a select alias the
    # count does not select (`order("posts_n DESC")`). A grouped query counts its groups.
    def count_rows(query, async: false)
      query = query.unscope(:order)
      (async ? query.async_count(:all) : query.count(:all)).then { _1.is_a?(Hash) ? _1.size : _1 }
    end

    # The table's sort comes first; the query's own ORDER BY (it may have picked the rows of a
    # LIMIT, see Base.rows_of) then breaks ties
    def apply_sorting(query)
      sorts = applied_sorts
      return query if sorts.empty?

      orders = sorts.map { |column, direction| Arel.sql("#{get_sort_expression(column, query)} #{direction}") }
      add_sort_tiebreaker(query.reorder(*orders, *query.order_values), sorts.map(&:first))
    end

    def default_sorts
      column = table_class.sort_settings[:column]
      return [] unless column

      [ [ column.to_s, normalize_sort_direction(table_class.sort_settings[:direction]) ] ]
    end

    # Multi-column: sort=name:asc,age:desc (shift-click in the UI). Falls back to the
    # single sort_column / sort_direction pair. Unknown or non-sortable columns are dropped.
    def parse_sorts
      pairs =
        if (multi = scalar_param(:sort)).present?
          multi.split(",").first(MAX_SORTS).map { |item| item.split(":", 2) }
        elsif (single = scalar_param(:sort_column)).present?
          [ [ single, scalar_param(:sort_direction) ] ]
        else
          []
        end

      pairs.filter_map do |name, direction|
        [ name.to_s, normalize_sort_direction(direction) ] if column_sortable?(name)
      end.uniq(&:first)
    end

    # Equal sort keys have no defined order in PostgreSQL, so rows can repeat or vanish
    # between pages. Order by the primary key last to make pagination stable.
    def add_sort_tiebreaker(query, sort_columns)
      model = query.model
      pk = model.primary_key
      return query if pk.blank? || sort_columns.map(&:to_s).include?(pk) || query.distinct_value || query.group_values.any?

      query.order(Arel.sql("#{model.table_name}.#{pk} ASC"))
    end

    # Query params are user input: arrays/hashes ("sort_column[]=x") are treated as absent
    def scalar_param(key)
      value = @params[key]
      value.is_a?(String) ? value : nil
    end

    def sanitize_per_page(value)
      default = table_class.pagination_settings[:per_page]
      requested = value.to_i
      requested.positive? ? [ requested, MAX_PER_PAGE ].min : default
    end

    # Normalize sort direction to always be a string ('asc' or 'desc')
    def normalize_sort_direction(direction)
      direction = direction.to_s.downcase
      %w[asc desc].include?(direction) ? direction : "asc"
    end

    def column_sortable?(column_name)
      table_class.sortable_columns.any? { |col| col[:name].to_s == column_name.to_s }
    end

    # Sanitize column name to prevent SQL injection
    def sanitize_column_name(column_name)
      # Only allow alphanumeric characters, underscores, and dots (for associations)
      column_name.to_s.gsub(/[^a-zA-Z0-9_.]/, "")
    end

    # The SQL expression a column sorts by: sort_sql, sql, an association's label or virtual_sql,
    # else table.column (qualified, so a join cannot make it ambiguous)
    def get_sort_expression(column_name, query)
      column = table_class.columns.find { |col| col[:name].to_s == column_name.to_s }

      if column && column[:sort_sql].present?
        column[:sort_sql]
      elsif column && column[:sql].present?
        column[:sql]
      elsif column && column[:association]
        Infotable::Association.new(query.model, column).label_sql
      elsif column && column[:virtual] && column[:virtual_sql].present?
        column[:virtual_sql]
      else
        "#{query.model.table_name}.#{sanitize_column_name(column_name)}"
      end
    end
  end
end
