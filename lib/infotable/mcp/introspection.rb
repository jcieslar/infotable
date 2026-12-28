require "generators/infotable/table/table_generator"
require "infotable/test_helpers"

module Infotable
  module Mcp
    # What the host app looks like: models and their columns, tables that exist, the DSL of this gem version.
    module Introspection
      module_function

      def models
        Rails.application.eager_load!
        ActiveRecord::Base.descendants.reject { _1.abstract_class? || _1.name.nil? || !_1.table_exists? }.sort_by(&:name).map { describe_model(_1) }
      end

      def describe_model(model)
        {
          name: model.name,
          table: model.table_name,
          columns: model.columns.to_h { [ _1.name, _1.type.to_s ] },
          enums: model.defined_enums.transform_values(&:keys),
          associations: model.reflect_on_all_associations.map { { name: _1.name, kind: _1.macro, model: _1.options[:class_name] || _1.name.to_s.classify } }
        }
      end

      def tables
        Rails.application.eager_load!
        Infotable::Base.descendants.reject { _1.name.nil? }.sort_by(&:name).map { describe_table(_1) }
      end

      def describe_table(table)
        {
          class: table.name,
          model: (table.base_query.model.name rescue nil),
          columns: table.columns.map { |col| col.slice(:name, :type, :sortable, :searchable, :filterable, :filter_type, :association, :visible, :pinned, :partial).compact },
          per_page: table.pagination_settings[:per_page],
          default_sort: table.sort_settings.presence,
          toolbar: table.toolbar_mode,
          theme: table.table_theme.name,
          theme_switcher: table.theme_switcher_themes,
          batch_actions: table.batch_action_list.map { |action| { name: action.name, runs: action.handled? ? :handler : action.url, if: action.conditional?, fields: action.fields.map(&:name) } },
          row_click: table.row_click?,
          row_detail: table.row_detail?,
          live_updates: table.live_updates?,
          editable: table.editable_columns.map { _1[:name] },
          aggregates: table.aggregate_columns.to_h { [ _1[:name], _1[:aggregate] ] },
          scopes: table.scopes.map(&:name),
          edit_mode: table.edit_mode_value,
          infinite_scroll: table.infinite_scroll_enabled?,
          countless: table.countless?,
          export_formats: table.export_format_list.map(&:name),
          max_export_rows: table.max_export_rows_value,
          no_authorize_block: table.table_authorize.nil?
        }
      end

      # The DSL as this gem version knows it, read from the code so it cannot drift from the docs
      def dsl
        {
          version: Infotable::VERSION,
          column_options: Infotable::Base::COLUMN_OPTIONS,
          column_types: Infotable::Generators::TableGenerator::TYPE_MAP.values.map { _1[:type] }.uniq + %i[badge currency percent link avatar action],
          filter_types: %i[text boolean number date select],
          select_filter_ops: %w[in not_in], # filters[col][op]; blank is in
          date_presets: Infotable::DatePresets.names, # filters[col][op] of a date filter, resolved in Time.zone per request
          association: { value: "true, or a Hash of options", options: Infotable::Association::OPTIONS, label_guess: Infotable::Association::LABELS },
          formatters: Infotable::Formatters.built_in.keys,
          toolbar_modes: %i[header rail],
          table_settings: %i[query query_sql per_page per_page_options default_sort infinite_scroll countless url_state resizable_columns
                             toolbar row_click row_link row_class row_data row_size theme checkbox_column batch_actions batch_action authorize export_columns
                             table_title table_subtitle table_height table_min_height table_max_height show_filters_button nil_value empty_value edit_mode authorize_edit on_update
                             scope scope_counts theme_switcher row_detail live_updates export_formats max_export_rows on_export],
          themes: Infotable::Themes.names,
          theme_slots: Infotable::Themes::SLOTS,
          editable_options: { keys: Infotable::Editor::KEYS, as: Infotable::Editor::AS, edit_modes: Infotable::Base::EDIT_MODES },
          aggregates: Infotable::Base::AGGREGATES,
          cell_partial: { option: "partial: \"orders/status\"", locals: %i[record value column], not_with: :formatter },
          live_updates: { broadcasts: %w[Infotable.broadcast_row_update(TableClass,record,to:) Infotable.broadcast_row_remove(TableClass,record,to:) Infotable.broadcast_refresh(TableClass,to:)],
                          note: "call from after_commit; to: is what the live_updates block returns. A broadcast names the row, each page re-reads it through authorize and the query" },
          export_formats: Infotable::Export::FORMATS.transform_values { { available: _1.available?, needs_gem: _1.gem }.compact },
          batch_action_options: {
            one_of: %i[url handler], optional: Infotable::BatchAction::OPTIONS - %i[url handler],
            methods: Infotable::BatchAction::METHODS, colors: Infotable::BatchAction::COLORS,
            handler: "->(records, fields, controller) { } run by the engine: records is a relation of the selected rows; a String it returns is the message",
            if: "->(record, controller) { } per row: the action applies to the rows it accepts",
            fields: { types: Infotable::Editor::AS, options: Infotable::BatchAction::Field::KEYS }
          },
          generate_table_options: Infotable::Generators::TableGenerator.class_options.keys,
          test_helpers: {
            require: "infotable/test_helpers", include: "Infotable::TestHelpers",
            run: "run_infotable(TableClass, search:, filters:, sort:, scope:, page:, per_page:, as: user)",
            assertions: Infotable::TestHelpers.public_instance_methods.grep(/\Aassert_/),
            result: Infotable::TestHelpers::Result.public_instance_methods(false)
          }
        }
      end

      # Questions to put to the user before generating a table, each with a default proposed from the model
      def table_options(model_name)
        model = model_name.to_s.safe_constantize
        return nil unless model.is_a?(Class) && model < ActiveRecord::Base

        columns = model.column_names.reject { Infotable::Generators::TableGenerator::SENSITIVE.match?(_1) }
        enums = model.defined_enums.keys
        sort = columns.include?("created_at") ? "created_at:desc" : "#{model.primary_key}:asc"
        belongs_to, polymorphic = model.reflect_on_all_associations(:belongs_to).partition { !_1.polymorphic? }.map { |list| list.map(&:name) }
        numeric = model.columns.select { %i[integer bigint float decimal].include?(_1.type) }.map(&:name) - [ model.primary_key ] - columns.grep(/_id\z/)
        formats, missing = Infotable::Export::FORMATS.values.partition(&:available?)

        {
          model: model.name,
          notes: [
            ("enum columns (#{enums.join(', ')}) become badges with a select filter" if enums.any?),
            ("belongs_to #{belongs_to.join(', ')}: generated as `association: true` columns (the associated record's name, a select filter of the records the rows point at)" if belongs_to.any?),
            ("polymorphic belongs_to #{polymorphic.join(', ')}: generated as a commented hint" if polymorphic.any?),
            "sensitive columns (password, token...) are left out",
            *missing.map { "#{_1.name} export needs the #{_1.gem} gem in the Gemfile" }
          ].compact,
          questions: [
            { param: "only", ask: "Which columns?", choices: columns, default: "all of the choices" },
            { param: "sort", ask: "Default sort (column:direction)?", choices: columns, default: sort },
            { param: "per_page", ask: "Rows per page?", choices: [ 10, 25, 50, 100 ], default: 25 },
            { param: "toolbar", ask: "Toolbar: header bar or slim rail?", choices: %w[header rail], default: "header" },
            { param: "theme", ask: "Look: default, compact (dense grid) or comfortable (larger text, zebra rows)?", choices: Infotable::Themes.names, default: "default" },
            { param: "theme_switcher", ask: "Let users switch between compact, default and comfortable?", default: false },
            { param: "checkbox", ask: "Row selection column?", default: false },
            { param: "batch_actions", ask: "Bulk actions on the selected rows (names, e.g. archive publish), run by the engine?", default: "none" },
            { param: "row_click", ask: "Clicking a row opens it (needs row_link)?", default: false },
            { param: "infinite_scroll", ask: "Infinite scroll instead of pages?", default: false },
            { param: "editable", ask: "Which columns can users edit in the table?", choices: columns - [ model.primary_key ], default: "none" },
            { param: "edit_mode", ask: "Edit in the cell (inline), in a form per row (modal), or both?", choices: Infotable::Base::EDIT_MODES.map(&:to_s), default: "inline" },
            ({ param: "scopes", ask: "Tabs above the rows, one per value of an enum?", choices: enums, default: "none" } if enums.any?),
            { param: "row_detail", ask: "Expandable rows? A Ruby expression over `record` for the URL a row's detail loads", default: "none, e.g. main_app.#{model.model_name.singular_route_key}_path(record)" },
            { param: "live_updates", ask: "Should open pages follow changes the app broadcasts (Action Cable)?", default: false },
            { param: "aggregate", ask: "Footer totals over all rows? column:function (#{Infotable::Base::AGGREGATES.join(', ')})", choices: numeric, default: "none" },
            { param: "countless", ask: "Skip the total count (tables over ~1M rows)?", default: false },
            { param: "export_formats", ask: "Export formats (more than one makes the export button a menu)?", choices: formats.map { _1.name.to_s }, default: "csv" },
            { param: "max_export_rows", ask: "Refuse exports of more rows than (the user narrows the search or filters instead)?", default: "none" },
            { param: "authorize", ask: "Who may see the table? A Ruby expression over `controller`", default: "controller.current_user.present?" }
          ].compact
        }
      end
    end
  end
end
