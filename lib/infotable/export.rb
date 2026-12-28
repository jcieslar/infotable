module Infotable
  # File exports of a table (GET tables/:table_name/export.<format>). FORMATS is the registry that the
  # table DSL (`export_formats`), the endpoint and the export button read. A format's writer turns
  # batches of records into the file chunk by chunk, so CSV and JSON stream from one run of the query
  # (see Infotable::Batches); XLSX is built in memory.
  module Export
    autoload :Csv, "infotable/export/csv"
    autoload :Json, "infotable/export/json"
    autoload :Xlsx, "infotable/export/xlsx"

    BATCH_SIZE = 1000

    # writer: the class that writes the file (`new(table, columns).write(batches) { |chunk| }`).
    # gem: the optional gem the format needs (nil: none). max_rows: the most rows a file of the
    # format can hold (nil: no limit), on top of `max_export_rows`.
    Format = Data.define(:name, :mime, :writer, :gem, :max_rows) do
      def available?
        gem.nil? || Export.gem_available?(gem)
      end
    end

    FORMATS = {
      csv: Format.new(name: :csv, mime: "text/csv; charset=utf-8", writer: Csv, gem: nil, max_rows: nil),
      # An Excel sheet holds 1,048,576 rows, one of them the header
      xlsx: Format.new(name: :xlsx, mime: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", writer: Xlsx, gem: "caxlsx", max_rows: 1_048_575),
      json: Format.new(name: :json, mime: "application/json; charset=utf-8", writer: Json, gem: nil, max_rows: nil)
    }.freeze

    # What an `on_export` block gets, before the file is sent. rows: the rows in the file. columns:
    # their names, in file order. filters, search, sort ([[column, direction], ...]) and scope (a
    # scope name or nil) as the export applies them.
    Context = Data.define(:table, :controller, :format, :rows, :columns, :filters, :search, :sort, :scope)

    module_function

    # The formats `names` stand for. Unknown names raise ArgumentError, a format whose gem is not in
    # the bundle raises Infotable::Error.
    def formats(names)
      names = Array(names).flatten.map(&:to_sym).uniq
      raise ArgumentError, "export_formats needs at least one of #{FORMATS.keys.join(', ')}" if names.empty?

      names.map do |name|
        format = FORMATS[name] or raise ArgumentError, "Unknown export format #{name.inspect}. Must be one of #{FORMATS.keys.join(', ')}"
        raise Infotable::Error, "export format :#{name} needs the #{format.gem} gem: add `gem \"#{format.gem}\"` to your Gemfile" unless format.available?

        format
      end
    end

    # Whether an optional gem can be required (asked once per gem)
    def gem_available?(name)
      @gems ||= {}
      return @gems[name] if @gems.key?(name)

      @gems[name] = begin
        require name
        true
      rescue LoadError
        false
      end
    end

    # The response body: the format's file, written while the server sends it, with at most `limit`
    # rows. Instrumented as export.infotable (payload: table, format, rows written).
    def body(format, table:, columns:, query:, limit: nil)
      Enumerator.new do |out|
        ActiveSupport::Notifications.instrument("export.infotable", table: table.name, format: format.name, rows: 0) do |payload|
          batches = Enumerator.new do |batch_out|
            each_batch(query, limit) do |batch|
              payload[:rows] += batch.size
              batch_out << batch
            end
          end
          format.writer.new(table, columns).write(batches) { |chunk| out << chunk }
        end
      end
    end

    # The query's records in batches, in its ORDER BY, cut at `limit` rows
    def each_batch(query, limit)
      left = limit
      Batches.each(query, of: BATCH_SIZE) do |batch|
        batch = batch.first(left) if left
        yield batch if batch.any?
        next unless left

        left -= batch.size
        break if left <= 0
      end
    end
  end
end
