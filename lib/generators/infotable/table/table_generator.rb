module Infotable
  module Generators
    # rails generate infotable:table User
    # rails generate infotable:table Admin::Order --only=id number status   (or --skip=notes)
    class TableGenerator < Rails::Generators::NamedBase
      source_root File.expand_path("templates", __dir__)

      desc "Create an InfoTable definition in app/infotable from a model's columns"

      class_option :only, type: :array, default: [], desc: "Only these columns"
      class_option :skip, type: :array, default: [], desc: "Leave these columns out"
      class_option :per_page, type: :numeric, default: 25, desc: "Rows per page"
      class_option :sort, type: :string, desc: "Default sort as column:direction, e.g. created_at:desc"
      class_option :toolbar, type: :string, desc: "Toolbar mode: header or rail"
      class_option :theme, type: :string, desc: "Theme: default, compact, comfortable or a registered one"
      class_option :theme_switcher, type: :boolean, default: false, desc: "Users pick compact, default or comfortable in the drawer"
      class_option :row_click, type: :boolean, default: false, desc: "Clicking a row opens its row_link"
      class_option :infinite_scroll, type: :boolean, default: false, desc: "Infinite scroll instead of pages"
      class_option :countless, type: :boolean, default: false, desc: "Skip the total count (big tables)"
      class_option :checkbox, type: :boolean, default: false, desc: "Row selection column"
      class_option :batch_actions, type: :array, default: [], desc: "Bulk actions on the selected rows, a handler: stub each (run by the engine)"
      class_option :authorize, type: :string, desc: "Ruby expression over `controller` that decides who sees the table"
      class_option :editable, type: :array, default: [], desc: "Columns users can edit in the table"
      class_option :edit_mode, type: :string, enum: Infotable::Base::EDIT_MODES.map(&:to_s), desc: "How editable columns are edited: inline (default), modal or both"
      class_option :scopes, type: :string, desc: "An enum column: a scope tab for each of its values, plus All"
      class_option :aggregate, type: :array, default: [], desc: "Footer totals as column:function (#{Infotable::Base::AGGREGATES.join(', ')}), e.g. price:sum"
      class_option :partial, type: :array, default: [], desc: "Cells rendered by the app's partial as column:partial, e.g. status:orders/status"
      class_option :row_detail, type: :string, desc: "Ruby expression over `record` for the URL an expandable row loads, e.g. main_app.order_path(record)"
      class_option :live_updates, type: :boolean, default: false, desc: "Rows follow Infotable.broadcast_row_update and friends"
      class_option :export_formats, type: :array, default: [], desc: "Formats of the export button (#{Infotable::Export::FORMATS.keys.join(', ')}); xlsx needs the caxlsx gem"
      class_option :max_export_rows, type: :numeric, desc: "Refuse exports of more rows than this"

      # Attributes that must never end up in a table by accident
      SENSITIVE = /password|digest|token|secret|otp|encrypted/

      TYPE_MAP = {
        string: { type: :string, filter: :text },
        text: { type: :text, filter: :text },
        integer: { type: :integer, filter: :number },
        bigint: { type: :integer, filter: :number },
        float: { type: :float, filter: :number },
        decimal: { type: :decimal, filter: :number },
        boolean: { type: :boolean, filter: :boolean },
        date: { type: :date, filter: :date },
        datetime: { type: :datetime, filter: :date },
        timestamp: { type: :datetime, filter: :date },
        time: { type: :string, filter: :text }
      }.freeze

      def create_table_file
        @model = model_class
        say_status :warning, "#{class_name} not found; generating an empty table to fill in", :yellow unless @model

        template "table.rb.tt", File.join("app/infotable", class_path, "#{table_file_name}.rb")
      end

      private

      def table_file_name
        "#{file_name.pluralize}_table"
      end

      def table_class_name
        (class_path.map(&:camelize) + [ "#{file_name.pluralize.camelize}Table" ]).join("::")
      end

      def model_class
        class_name.safe_constantize
      end

      # Column definitions as hashes: name, type, filter, searchable, select options. A belongs_to's
      # foreign key becomes an `association: true` column named after the association.
      def column_specs
        return [] unless @model.respond_to?(:columns)

        @model.columns.filter_map do |column|
          name = column.name
          next if SENSITIVE.match?(name)
          next if polymorphic_associations.any? { _1.foreign_key.to_s == name }

          association = belongs_to_associations.find { _1.foreign_key.to_s == name }
          next unless wanted?(name, association&.name.to_s)
          next { name: association.name.to_s, association: true, partial: partials[association.name.to_s] } if association

          spec = TYPE_MAP[column.type] || { type: :string, filter: :text }
          enum_values = @model.respond_to?(:defined_enums) ? @model.defined_enums[name]&.keys : nil

          {
            name: name,
            type: enum_values ? :badge : spec[:type],
            filter: enum_values ? :select : spec[:filter],
            enum_values: enum_values,
            searchable: %i[string text].include?(column.type) && enum_values.nil?,
            primary_key: name == @model.primary_key.to_s,
            editable: options[:editable].include?(name) && name != @model.primary_key.to_s,
            aggregate: aggregates[name],
            partial: partials[name]
          }
        end
      end

      # --only / --skip name a column, or for an association column its association or foreign key
      def wanted?(*names)
        names = names.compact_blank
        return false if names.intersect?(options[:skip])

        options[:only].empty? || names.intersect?(options[:only])
      end

      def belongs_to_associations
        return [] unless @model.respond_to?(:reflect_on_all_associations)

        @model.reflect_on_all_associations(:belongs_to).reject(&:polymorphic?)
      end

      def polymorphic_associations
        return [] unless @model.respond_to?(:reflect_on_all_associations)

        @model.reflect_on_all_associations(:belongs_to).select(&:polymorphic?)
      end

      # --aggregate=price:sum quantity:avg => { "price" => :sum, "quantity" => :avg }; unknown functions are skipped
      def aggregates
        @aggregates ||= options[:aggregate].each_with_object({}) do |pair, totals|
          column, function = pair.to_s.split(":", 2)
          if Infotable::Base::AGGREGATES.map(&:to_s).include?(function)
            totals[column] = function.to_sym
          else
            say_status :skip, "--aggregate #{pair}: use column:function with one of #{Infotable::Base::AGGREGATES.join(', ')}", :yellow
          end
        end
      end

      # --partial=status:orders/status => { "status" => "orders/status" }
      def partials
        @partials ||= options[:partial].each_with_object({}) do |pair, cells|
          column, partial = pair.to_s.split(":", 2)
          partial.present? ? cells[column] = partial : say_status(:skip, "--partial #{pair}: use column:partial, e.g. status:orders/status", :yellow)
        end
      end

      # --scopes=status: `scope :all` and a tab per value of the enum
      def scope_lines
        column = options[:scopes].to_s
        return [] if column.empty?

        values = @model.respond_to?(:defined_enums) ? @model.defined_enums[column]&.keys : nil
        return say_status(:skip, "--scopes #{column}: not an enum of #{class_name}", :yellow) && [] unless values

        [ "scope :all", *values.map { "scope #{_1.to_sym.inspect} do |query| query.where(#{column}: #{_1.inspect}) end" } ]
      end

      # --batch-actions=archive publish: an action each that the engine runs on the selected rows,
      # its handler left to write
      def batch_action_names
        options[:batch_actions].map { _1.to_s.parameterize(separator: "_") }.reject(&:empty?).uniq
      end

      # A polymorphic belongs_to has no one table to label, sort or filter it by: a commented hint
      def association_hints
        polymorphic_associations.map(&:name)
      end

      # Table-level settings chosen with the options above, one DSL line each
      def setting_lines
        lines = []
        lines << "toolbar :#{options[:toolbar]}" if options[:toolbar].present?
        lines << "theme #{options[:theme].to_sym.inspect}" if options[:theme].present? && options[:theme] != "default"
        lines << "theme_switcher" if options[:theme_switcher]
        lines << "infinite_scroll true" if options[:infinite_scroll]
        lines << "countless" if options[:countless]
        lines << "checkbox_column" if options[:checkbox]
        lines << "row_click" if options[:row_click]
        lines << "edit_mode :#{options[:edit_mode]}" if options[:edit_mode].present? && options[:edit_mode] != "inline"
        lines << "row_detail { |record| #{options[:row_detail]} }" if options[:row_detail].present?
        lines << "live_updates" if options[:live_updates]
        lines << "export_formats #{export_formats.map(&:inspect).join(', ')}" if export_formats.any? && export_formats != [ :csv ]
        lines << "max_export_rows #{ActiveSupport::NumberHelper.number_to_delimited(options[:max_export_rows].to_i, delimiter: '_')}" if options[:max_export_rows].to_i.positive?
        lines
      end

      # --export-formats=csv xlsx => [:csv, :xlsx]; unknown formats are skipped, xlsx without caxlsx is kept with a warning
      def export_formats
        @export_formats ||= options[:export_formats].map(&:to_sym).uniq.select do |name|
          format = Infotable::Export::FORMATS[name]
          say_status :skip, "--export-formats #{name}: use #{Infotable::Export::FORMATS.keys.join(', ')}", :yellow unless format
          say_status :warning, "--export-formats #{name}: add `gem \"#{format.gem}\"` to your Gemfile", :yellow if format && !format.available?
          format
        end
      end

      def default_sort_line
        names = column_specs.map { _1[:name] }
        if options[:sort].present?
          column, direction = options[:sort].split(":")
          "default_sort :#{column}, :#{direction == 'desc' ? 'desc' : 'asc'}"
        elsif names.include?("created_at")
          "default_sort :created_at, :desc"
        elsif names.any?
          "default_sort :#{names.first}, :asc"
        end
      end
    end
  end
end
