module Infotable
  module Export
    # XLSX (needs the caxlsx gem): one sheet named after the table, with a bold header row that stays
    # in view. Cells keep their type: numbers, booleans, dates and times are Excel values, text stays
    # text (a "00123" or "=1+1" is never read as a number or run as a formula). Formatters do not
    # apply, nil is an empty cell. The workbook is built in memory and sent in one chunk.
    class Xlsx
      FORBIDDEN_IN_SHEET_NAME = %r{[\[\]*/\\?:]}

      def initialize(table, columns)
        @table = table
        @columns = columns
      end

      def write(batches)
        package = Axlsx::Package.new
        styles = package.workbook.styles
        header = styles.add_style(b: true)
        time = styles.add_style(num_fmt: 22) # the reader's locale date and time

        package.workbook.add_worksheet(name: sheet_name) do |sheet|
          sheet.add_row(@columns.map { |column| column[:label].to_s }, style: header, types: :string, escape_formulas: true)
          sheet.sheet_view.pane do |pane|
            pane.state = :frozen
            pane.y_split = 1
            pane.top_left_cell = "A2"
          end

          batches.each do |batch|
            batch.each do |record|
              values = @columns.map { |column| cell(record, column) }
              sheet.add_row(values, types: values.map { _1.is_a?(String) ? :string : nil },
                                    style: values.map { _1.is_a?(Time) ? time : nil }, escape_formulas: true)
            end
          end
        end

        yield package.to_stream.read
      end

      private

      def cell(record, column)
        value = @table.cell_value(record, column)
        case value
        when nil, true, false, Numeric, Date, Time, String then value
        when Array then value.join(", ")
        else value.to_s
        end
      end

      # Excel's rules: at most 31 characters, none of []*/\?:
      def sheet_name
        name = @table.title.presence || @table.name.to_s.demodulize.titleize
        name.gsub(FORBIDDEN_IN_SHEET_NAME, " ").strip.first(31).presence || "Export"
      end
    end
  end
end
