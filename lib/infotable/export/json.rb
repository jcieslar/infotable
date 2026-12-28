module Infotable
  module Export
    # JSON: an array with an object per row, keyed by column name, streamed one chunk per batch of
    # records. Values keep their type (numbers, booleans, null, arrays); times and dates are ISO 8601
    # strings and decimals strings, as Rails encodes them. Formatters and placeholders do not apply.
    class Json
      def initialize(table, columns)
        @table = table
        @columns = columns
      end

      def write(batches)
        yield "["
        separator = "\n"
        batches.each do |batch|
          yield separator + batch.map { |record| ActiveSupport::JSON.encode(row(record)) }.join(",\n")
          separator = ",\n"
        end
        yield "\n]\n"
      end

      private

      def row(record)
        @columns.to_h { |column| [ column[:name].to_s, @table.cell_value(record, column) ] }
      end
    end
  end
end
