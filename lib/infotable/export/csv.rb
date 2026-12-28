require "csv"

module Infotable
  module Export
    # CSV: the header row, then one chunk per batch of records. Cells hold the raw values (formatters
    # are for the screen), nil and empty strings as the table's placeholders, and text a spreadsheet
    # would run as a formula is quoted.
    class Csv
      PLAIN_NUMBER = /\A[+-]?\d+([.,]\d+)?\z/

      def initialize(table, columns)
        @table = table
        @columns = columns
      end

      def write(batches)
        yield CSV.generate_line(@columns.map { |column| column[:label] })

        # One CSV writer per batch: CSV.generate_line builds a writer for every line
        batches.each do |batch|
          yield(CSV.generate { |csv| batch.each { |record| csv << @columns.map { |column| formula_safe(cell(record, column)) } } })
        end
      end

      private

      def cell(record, column)
        value = @table.cell_value(record, column)
        return @table.nil_value_placeholder if value.nil?
        return @table.empty_value_placeholder if value.is_a?(String) && value.empty?

        case column[:type]
        when :datetime, :date then value.iso8601
        when :boolean then value ? "true" : "false"
        else value.is_a?(Array) ? value.join(", ") : value.to_s
        end
      end

      # Guard against spreadsheet formula injection. Plain numbers ("-5", "+48123456789") are not
      # formulas and are left alone.
      def formula_safe(value)
        return value unless value.is_a?(String) && value.match?(/\A[=+\-@\t\r]/)
        return value if value.match?(PLAIN_NUMBER)

        "'#{value}"
      end
    end
  end
end
