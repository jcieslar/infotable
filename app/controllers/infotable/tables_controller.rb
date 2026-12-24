module Infotable
  class TablesController < ApplicationController
    include Pagy::Method
    include TableLoading

    # A value PostgreSQL cannot represent (e.g. an id filter of 10**40) is a bad request, not a crash
    rescue_from ActiveRecord::RangeError do
      render plain: "Parameter out of range", status: :bad_request
    end
    before_action :set_params

    def show
      process_table_request
      render_table_frame
    end

    def data
      process_table_request

      respond_to do |format|
        format.html {
          # Always render the full frame
          render_table_frame
        }
        format.turbo_stream {
          # For infinite scroll - return turbo stream to append rows and replace pagination frame
          # Following the guide's "Frames + Streams" pattern
          if @page_out_of_range # nothing left: appending the first page again would repeat its rows
            return render turbo_stream: turbo_stream.replace("#{params[:table_name]}_pagination", partial: "infotable/tables/end_indicator")
          end

          streams = [
            turbo_stream.append(
              "#{params[:table_name]}_tbody",
              partial: "infotable/tables/table_rows",
              locals: {
                records: @records,
                table_class: @table_class
              }
            )
          ]

          # Replace the pagination frame with the next one (or end indicator)
          if @pagy.next
            streams << turbo_stream.replace(
              "#{params[:table_name]}_pagination",
              partial: "infotable/tables/next_page_frame"
            )
          else
            # No more pages - replace with end indicator
            streams << turbo_stream.replace(
              "#{params[:table_name]}_pagination",
              partial: "infotable/tables/end_indicator"
            )
          end

          render turbo_stream: streams
        }
      end
    end

    # The footer of the `aggregate:` columns for the current filters and search, as a Turbo Stream
    # (the editor reloads it after a save)
    def footer
      return head :not_found if @table_class.aggregate_columns.empty?

      @aggregates = @table_class.aggregate_values(build_query)
      render turbo_stream: turbo_stream.replace("#{params[:table_name]}_tfoot", partial: "infotable/tables/table_footer")
    end

    # Ids of every row matching the current filters and search, for "select all matching".
    # Same authorization and query as the table; capped by Infotable.configuration.max_select_all.
    def ids
      return head :not_found unless @table_class.checkbox_enabled?

      cap = Infotable.configuration.max_select_all
      ids = @table_class.checkbox_ids(build_query, cap && cap + 1)
      truncated = cap && ids.size > cap
      ids = ids.first(cap) if truncated

      render json: { ids: ids.map(&:to_s), truncated: truncated ? true : false }
    end

    def export
      require "csv"

      # Process the same query as show/data but without pagination
      @query = build_query

      # The browser sends the user's visible columns in their on-screen order; the table decides
      # what may be exported (see Base.columns_for_export)
      requested = scalar_param(:visible_columns).to_s.split(",").map(&:strip)
      visible_columns = @table_class.columns_for_export(requested)

      # Set CSV headers for streaming download
      headers["Content-Type"] = "text/csv; charset=utf-8"
      headers["Content-Disposition"] = "attachment; filename=\"#{params[:table_name].to_s.gsub(/[^\w-]/, '')}_#{Time.current.strftime('%Y%m%d_%H%M%S')}.csv\""
      headers["Last-Modified"] = Time.current.httpdate
      headers["Cache-Control"] = "no-cache"
      headers["X-Accel-Buffering"] = "no" # Disable buffering for nginx
      headers["X-Content-Type-Options"] = "nosniff"

      # Stream CSV response
      self.response_body = Enumerator.new do |y|
        # Write header row
        header_row = visible_columns.map { |col| col[:label] }
        y << CSV.generate_line(header_row)

        # Batches from one run of the query, in its ORDER BY (find_each would ignore the order).
        # One CSV writer and one chunk per batch: CSV.generate_line builds a writer for every line.
        Infotable::Batches.each(@query, of: EXPORT_BATCH_SIZE) do |batch|
          y << CSV.generate do |csv|
            batch.each { |record| csv << visible_columns.map { |column| csv_safe(raw_cell_value(record, column)) } }
          end
        end
      end
    end

    private

    def set_params
      @page = params[:page].to_s.to_i.clamp(1, MAX_PAGE)
      @per_page = sanitize_per_page(scalar_param(:per_page))
      @sorts = parse_sorts
      @sort_column = @sorts.first&.first
      @sort_direction = @sorts.first ? @sorts.first.last : normalize_sort_direction(scalar_param(:sort_direction))
      @filters = params[:filters].respond_to?(:to_unsafe_h) ? params[:filters] : {}
      @search = scalar_param(:search).to_s.strip.presence
      @scope = @table_class.scope_for(scalar_param(:scope))
      @infinite_scroll_enabled = @table_class.infinite_scroll_enabled?
    end

    def process_table_request
      @query = build_query

      # Apply pagination
      @pagy, @records = paginate(@page)
    rescue Pagy::RangeError # page past the end: show the first page
      @page_out_of_range = true
      @pagy, @records = paginate(1)
    end

    # The page's rows come back loaded: `@records.any?` in the view would otherwise be a query of its own
    def paginate(page)
      pagy, records =
        if @table_class.countless?
          pagy(:countless, @query, limit: @per_page, page: page, raise_range_error: true)
        else
          pagy(:offset, @query, limit: @per_page, page: page, raise_range_error: true)
        end
      [ pagy, records.to_a ]
    end

    # Base query + scope + filters + search + sorting, shared by show/data, ids, footer and export
    def build_query(scope = @scope)
      query = @table_class.base_query(self)
      query = scope.apply(query, self) if scope

      if @filters.present?
        query = Infotable::FilterProcessor.new(query, @table_class, @filters).apply
      end

      if @search
        query = Infotable::SearchProcessor.new(query, @table_class, @search).apply
      end

      query = apply_sorting(query)
      @table_class.preloads.any? ? query.preload(*@table_class.preloads) : query
    end

    def apply_sorting(query)
      sorts = @sorts.presence || default_sorts
      return query if sorts.empty?

      query = sorts.reduce(query) do |relation, (column, direction)|
        relation.order(Arel.sql("#{get_sort_expression(column, relation)} #{direction}"))
      end
      add_sort_tiebreaker(query, sorts.map(&:first))
    end

    def default_sorts
      column = @table_class.sort_settings[:column]
      return [] unless column

      [ [ column.to_s, normalize_sort_direction(@table_class.sort_settings[:direction]) ] ]
    end

    MAX_SORTS = 3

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

    MAX_PER_PAGE = 500
    MAX_PAGE = 1_000_000

    # Query params are user input: arrays/hashes ("sort_column[]=x") are treated as absent
    def scalar_param(key)
      value = params[key]
      value.is_a?(String) ? value : nil
    end
    EXPORT_BATCH_SIZE = 1000

    def sanitize_per_page(value)
      default = @table_class.pagination_settings[:per_page]
      requested = value.to_i
      requested.positive? ? [ requested, MAX_PER_PAGE ].min : default
    end

    PLAIN_NUMBER = /\A[+-]?\d+([.,]\d+)?\z/

    # Guard against spreadsheet formula injection. Plain numbers ("-5", "+48123456789") are
    # not formulas and are left alone.
    def csv_safe(value)
      return value unless value.is_a?(String) && value.match?(/\A[=+\-@\t\r]/)
      return value if value.match?(PLAIN_NUMBER)

      "'#{value}"
    end

    def render_table_frame
      @aggregates = @table_class.aggregate_values(@query) if @records.any? && @table_class.aggregate_columns.any?
      @scope_counts = scope_counts if @table_class.scopes.any? && @table_class.scope_counts?
      respond_to do |format|
        format.html { render "infotable/tables/show" }
        format.turbo_stream {
          # For turbo-stream requests, render the show template
          # Turbo will extract the frame content
          render "infotable/tables/show"
        }
      end
    end

    # Rows in each scope tab under the current filters and search; the current scope's is the page total
    def scope_counts
      @table_class.scopes.to_h do |scope|
        count = scope == @scope && @pagy.count ? @pagy.count : build_query(scope).count(:all)
        [ scope.name, count.is_a?(Hash) ? count.size : count ] # a grouped query counts its groups
      end
    end

    # Normalize sort direction to always be a string ('asc' or 'desc')
    def normalize_sort_direction(direction)
      direction = direction.to_s.downcase
      %w[asc desc].include?(direction) ? direction : "asc"
    end

    # Check if column is sortable
    def column_sortable?(column_name)
      @table_class.sortable_columns.any? { |col| col[:name].to_s == column_name.to_s }
    end

    # Sanitize column name to prevent SQL injection
    def sanitize_column_name(column_name)
      # Only allow alphanumeric characters, underscores, and dots (for associations)
      column_name.to_s.gsub(/[^a-zA-Z0-9_.]/, "")
    end

    # Get the SQL expression for sorting a column
    # For virtual columns, use virtual_sql if provided, otherwise use qualified column name
    def get_sort_expression(column_name, query)
      column = @table_class.columns.find { |col| col[:name].to_s == column_name.to_s }

      if column && column[:sort_sql].present?
        column[:sort_sql]
      elsif column && column[:sql].present?
        column[:sql]
      elsif column && column[:virtual] && column[:virtual_sql].present?
        # Virtual column with SQL expression - use it directly
        column[:virtual_sql]
      else
        # Regular column - qualify with table name to avoid ambiguous column errors
        table_name = query.model.table_name
        sanitized_column = sanitize_column_name(column_name)
        "#{table_name}.#{sanitized_column}"
      end
    end

    # Extract raw cell value for CSV export (without formatting)
    def raw_cell_value(record, column)
      value = @table_class.cell_value(record, column)

      # Return nil placeholder if value is nil
      if value.nil?
        return @table_class.nil_value_placeholder
      end

      # Return empty placeholder if value is empty string
      if value.is_a?(String) && value.empty?
        return @table_class.empty_value_placeholder
      end

      # Return raw value without formatting
      case column[:type]
      when :datetime, :date
        value.iso8601
      when :boolean
        value ? "true" : "false"
      else
        value.is_a?(Array) ? value.join(", ") : value.to_s
      end
    end
  end
end
