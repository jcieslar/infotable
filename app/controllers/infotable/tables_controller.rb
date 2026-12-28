module Infotable
  class TablesController < ApplicationController
    include TableLoading

    # A value PostgreSQL cannot represent (e.g. an id filter of 10**40) is a bad request, not a crash
    rescue_from ActiveRecord::RangeError do
      render plain: "Parameter out of range", status: :bad_request
    end
    before_action :set_params
    helper_method :footer_totals

    def show
      respond_to do |format|
        format.html {
          process_table_request(frame: true)
          render_table_frame
        }
        format.turbo_stream {
          # A fresh frame that loads the same state, so the page handles it like any other frame load
          query = request.query_parameters.except("format").to_query
          render turbo_stream: turbo_stream.replace(
            "#{params[:table_name]}_content",
            partial: "infotable/tables/frame",
            locals: { table_name: params[:table_name], src: [ table_path(params[:table_name]), query.presence ].compact.join("?") }
          )
        }
      end
    end

    def data
      process_table_request(frame: !request.format.turbo_stream?)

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

      @footer_totals = @table_class.aggregate_values(@table_query.relation)
      render turbo_stream: turbo_stream.replace("#{params[:table_name]}_tfoot", partial: "infotable/tables/table_footer")
    end

    # Ids of every row matching the current filters and search, for a `url:` batch action run on
    # every matching row (?batch_action=name: only the rows its `if:` accepts). Same authorization
    # and query as the table; capped by Infotable.configuration.max_select_all.
    def ids
      return head :not_found unless @table_class.checkbox_enabled?

      cap = Infotable.configuration.max_select_all
      action = @table_class.find_batch_action(scalar_param(:batch_action))
      ids = @table_class.checkbox_ids(@table_query.relation, cap && cap + 1, action: action, controller: self)
      truncated = cap && ids.size > cap
      ids = ids.first(cap) if truncated

      render json: { ids: ids.map(&:to_s), truncated: truncated ? true : false }
    end

    # Every row matching the current scope, filters, search and sort (not one page), as a file in one
    # of the table's `export_formats` (export.xlsx; no extension: the first). Other formats are a 404.
    # More rows than the table's `max_export_rows` are a 422 that says to narrow the search or filters.
    def export
      format = @table_class.export_format(scalar_param(:format))
      return head :not_found unless format

      query = @table_query.relation

      # The browser sends the user's visible columns in their on-screen order; the table decides
      # what may be exported (see Base.columns_for_export)
      requested = scalar_param(:visible_columns).to_s.split(",").map(&:strip)
      columns = @table_class.columns_for_export(requested)

      limit = @table_class.export_row_limit(format)
      rows = @table_query.count(query, up_to: limit && limit + 1)
      if limit && rows > limit
        return render plain: t("infotable.table.export.too_many_rows", max: helpers.number_with_delimiter(limit)), status: :unprocessable_entity
      end

      @table_class.notify_export(export_context(format, rows, columns))
      send_export_headers(format)
      self.response_body = Infotable::Export.body(format, table: @table_class, columns: columns, query: query, limit: limit)
    end

    private

    # The views read the request's sort, filters, search and scope from these
    def set_params
      @table_query = Infotable::TableQuery.new(@table_class, params, self)
      @sorts = @table_query.sorts
      @filters = @table_query.filters
      @search = @table_query.search
      @scope = @table_query.scope
      @infinite_scroll_enabled = @table_class.infinite_scroll_enabled?
    end

    # frame: the whole frame is rendered, with its footer totals and scope tab counts.
    # Instrumented as query.infotable (payload: table, rows, total, page, per_page).
    def process_table_request(frame: false)
      ActiveSupport::Notifications.instrument("query.infotable", table: @table_class.name) do |payload|
        @query = @table_query.relation
        start_frame_queries if frame
        @pagy, @records = @table_query.paginate(@query)
        @page_out_of_range = @pagy.page != @table_query.page # past the end: the first page instead
        payload.merge!(rows: @records.size, total: @pagy.count, page: @pagy.page, per_page: @table_query.per_page)
      end
    end

    # With an async query executor (config.active_record.async_query_executor) the footer totals and
    # the other tabs' counts start before the page's own queries and run on other connections
    # meanwhile. Without one, and inside a transaction (Active Record runs no async query there),
    # they run after the page, one by one.
    def start_frame_queries
      return unless ActiveRecord.async_query_executor
      return if @query.model.connection.current_transaction.joinable?

      @pending_aggregates = @table_class.aggregate_values(@query, async: true) if @table_class.aggregate_columns.any?
      @pending_counts = (@table_class.scopes - [ @scope ]).to_h { [ _1.name, @table_query.scope_count(_1, async: true) ] } if @table_class.scope_counts?
    end

    # Query params are user input: arrays/hashes ("sort_column[]=x") are treated as absent
    def scalar_param(key)
      value = params[key]
      value.is_a?(String) ? value : nil
    end

    def export_context(format, rows, columns)
      filters = @table_query.filters
      Infotable::Export::Context.new(
        table: @table_class, controller: self, format: format.name, rows: rows, columns: columns.map { _1[:name] },
        filters: filters.respond_to?(:to_unsafe_h) ? filters.to_unsafe_h : {}, search: @table_query.search,
        sort: @table_query.applied_sorts, scope: @table_query.scope&.name
      )
    end

    # A streamed download: no buffering by nginx, no caching
    def send_export_headers(format)
      headers["Content-Type"] = format.mime
      headers["Content-Disposition"] = "attachment; filename=\"#{params[:table_name].to_s.gsub(/[^\w-]/, '')}_#{Time.current.strftime('%Y%m%d_%H%M%S')}.#{format.name}\""
      headers["Last-Modified"] = Time.current.httpdate
      headers["Cache-Control"] = "no-cache"
      headers["X-Accel-Buffering"] = "no"
      headers["X-Content-Type-Options"] = "nosniff"
    end

    def render_table_frame
      @scope_counts = @table_query.scope_counts(@pagy.count, @pending_counts) if @table_class.scope_counts?
      render "infotable/tables/show"
    end

    # The footer's totals (nil: no footer). The view reads them after the rows, so totals started
    # by start_frame_queries have had the page's queries and the rows' rendering to finish.
    def footer_totals
      return @footer_totals if defined?(@footer_totals)

      @footer_totals = if @records.any? && @table_class.aggregate_columns.any?
        @pending_aggregates ? @pending_aggregates.value : @table_class.aggregate_values(@query)
      end
    end
  end
end
