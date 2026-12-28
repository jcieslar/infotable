require "infotable"

module Infotable
  # Run a table in a test the way the engine runs it for a request, without a browser or HTTP:
  # the same params, `authorize`, query, scope, filters, search, sort and page (Infotable::TableQuery).
  #
  #   require "infotable/test_helpers"
  #   class ActiveSupport::TestCase
  #     include Infotable::TestHelpers
  #   end
  #   # RSpec: config.include Infotable::TestHelpers
  #
  #   result = run_infotable(UsersTable, search: "ann", filters: { status: "active" }, sort: { name: :asc }, as: user)
  #   result.records, result.ids, result.total, result.cell(user, :name), result.footer, result.scope_counts
  module TestHelpers
    # The table's `authorize` refused (the engine answers 403)
    class Forbidden < Infotable::Error; end

    # What the table's blocks get as the controller when `as:` is a user (or nil): the user as
    # current_user, and the run's params
    Context = Struct.new(:current_user, :params)

    # `table`: the class, or its name as the URL has it (:users_table). The keywords are the request's
    # params, as in the URL: search:, filters:, sort: ("name:asc,age:desc", or { name: :asc, age: :desc }),
    # scope:, page:, per_page:, and any param the table's blocks read. They are encoded into a query
    # string and parsed back, so the table gets the strings and nesting a browser's request gives it.
    #
    # `as:`: what the table's blocks get as the controller. An object that responds to current_user
    # (a controller, a stub) is passed as it is; anything else, a user or nil, becomes a Context.
    # The table's `authorize` runs on it, Forbidden when it refuses.
    def run_infotable(table, as: nil, **params)
      table_class = table.is_a?(Class) ? table : Infotable::TableResolver.resolve(table)
      params = TestHelpers.request_params(params)
      context = as.respond_to?(:current_user) ? as : Context.new(as, params)
      raise Forbidden, "#{table_class.name} does not authorize #{as.inspect}" unless table_class.authorized?(context)

      Result.new(Infotable::TableQuery.new(table_class, params, context))
    end

    # Each record is on the result's page
    def assert_infotable_includes(result, *records)
      records.flatten.each do |record|
        assert_includes result.records, record, "Expected #{result.table_class.name} to list #{record.inspect}"
      end
    end

    # No record is on the result's page (refute_: Minitest's own, which rspec-rails' adapter has too)
    def assert_infotable_excludes(result, *records)
      records.flatten.each do |record|
        refute_includes result.records, record, "Expected #{result.table_class.name} not to list #{record.inspect}"
      end
    end

    # The params a request with this query string gives the controller
    def self.request_params(params)
      sort = params[:sort]
      params = params.merge(sort: sort.map { |name, direction| "#{name}:#{direction}" }.join(",")) if sort.is_a?(Hash)
      env = Rack::MockRequest.env_for("/?#{params.to_query}")
      ActionController::Parameters.new(ActionDispatch::Request.new(env).query_parameters)
    end

    # One run of a table: its page of rows, and what the page shows around them
    class Result
      attr_reader :records

      def initialize(table_query)
        @table_query = table_query
        @relation = table_query.relation
        @pagy, @records = table_query.paginate(@relation)
      end

      def table_class
        @table_query.table_class
      end

      # Primary keys of the page's rows, in order
      def ids
        records.map(&:id)
      end

      # Rows over every page (nil for a `countless` table, which does not count them)
      def total
        @pagy.count
      end

      # The page shown: the one asked for, or the first when it is past the end
      def page
        @pagy.page
      end

      # Names of the columns shown by default (`visible: false` ones left out), in table order
      def column_names
        table_class.visible_columns.map { _1[:name] }
      end

      # A cell as the user reads it: the column's formatted value, as text
      def cell(record, column_name)
        Nokogiri::HTML5.fragment(cell_html(record, column_name)).text.squish
      end

      # A cell's HTML, as the table renders it
      def cell_html(record, column_name)
        column = table_class.columns.find { _1[:name].to_s == column_name.to_s } ||
          raise(ArgumentError, "#{table_class.name} has no column #{column_name.inspect}")
        view.format_cell_value(record, column, table_class).to_s
      end

      # The footer's `aggregate:` values over every row the run matches, column name => value;
      # nil when the table shows no footer (no aggregate columns, or no rows)
      def footer
        return @footer if defined?(@footer)

        @footer = (table_class.aggregate_values(@relation) if records.any? && table_class.aggregate_columns.any?)
      end

      # Rows in each scope tab under the run's search and filters, scope name => count; nil when the
      # tabs show no counts (no scopes, `scope_counts false` or `countless`)
      def scope_counts
        return @scope_counts if defined?(@scope_counts)

        @scope_counts = (@table_query.scope_counts(total) if table_class.scope_counts?)
      end

      private

      # The engine's view context: its helpers and formatters, as the table's cells are rendered with
      def view
        @view ||= Infotable::TablesController.new.tap { _1.request = ActionDispatch::TestRequest.create }.view_context
      end
    end
  end
end
