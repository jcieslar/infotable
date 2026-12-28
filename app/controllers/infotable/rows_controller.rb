module Infotable
  # Editing of a table's `editable:` columns. In order: the table's `authorize` (403), the row is
  # looked up through the table's own query, so a row the user cannot see is a 404, then
  # `authorize_edit` (403). Only the editable attributes are accepted, anything else in the request
  # is dropped. A save answers with a Turbo Stream that re-renders the row with the table's partial.
  # `show` renders one row (live updates re-read a broadcast row with it): `authorize` and the
  # query's lookup apply, `authorize_edit` only decides whether the row gets edit controls.
  class RowsController < ApplicationController
    include TableLoading
    include ActionView::RecordIdentifier

    before_action :load_editor_columns, except: :show
    before_action :load_record
    before_action :authorize_record, except: :show

    def show
      render partial: "infotable/tables/table_rows", locals: { records: [ @record ], table_class: @table_class }
    end

    # ?column=name: the editor of that one cell (inline); without it a form with every editable column (modal)
    def edit
      render :edit
    end

    # Instrumented as update.infotable (payload: table, id, attributes (names), saved)
    def update
      attributes = row_params
      saved = ActiveSupport::Notifications.instrument("update.infotable", table: @table_class.name, id: @record.id, attributes: attributes.keys) do |payload|
        payload[:saved] = options_valid?(attributes) && save(attributes)
      end

      if saved
        render turbo_stream: row_stream
      else
        @record.errors.add(:base, t("infotable.editing.not_saved")) if @record.errors.empty?
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def load_editor_columns
      @columns = @table_class.editable_columns
      name = params[:column]

      if name.nil?
        head :not_found unless @table_class.modal_editing?
      else
        @column = @columns.find { |column| column[:name].to_s == name.to_s } if @table_class.inline_editing?
        head :not_found unless @column
      end
    end

    def load_record
      @record = find_row(params[:id])
      head :not_found unless @record
    end

    def authorize_record
      head :forbidden unless @table_class.edit_authorized?(self, @record)
    end

    # The table's query with its preloads: the same rows, scoped the same way, as the table shows
    # (a LIMIT or OFFSET of the query bounds them, see Base.rows_of)
    def find_row(id)
      query = @table_class.base_query(self)
      query = query.preload(*@table_class.preloads) if @table_class.preloads.any?
      query.find_by(query.model.primary_key => id)
    end

    # The editable attributes (only the edited cell's one for an inline edit); anything else is dropped
    def row_params
      attributes = (@column ? [ @column ] : @columns).map { |column| column[:editor].attribute }
      params.expect(row: attributes).to_h
    end

    # A select takes only one of the options its form shows, and blank only where the form offers a
    # blank and does not require a value. Anything else is an error on the attribute and nothing is
    # saved; the form comes back with the other fields as they were sent.
    def options_valid?(attributes)
      (@column ? [ @column ] : @columns).each do |column|
        editor = column[:editor]
        next unless editor.as == :select && attributes.key?(editor.attribute)

        value = attributes[editor.attribute].to_s
        next if helpers.infotable_editor_option_values(editor).include?(value)
        next if value.empty? && !editor.input[:required] && helpers.infotable_editor_blank?(editor, @record)

        @record.errors.add(editor.attribute, :inclusion, value: value)
      end
      return true if @record.errors.empty?

      @record.assign_attributes(attributes.except(*@record.errors.attribute_names))
      false
    end

    # A number too large for its column fails the save with an error on that attribute: Active Model
    # refuses an integer past the column's size (age=1e30), the database a decimal past its precision
    # (numeric(8,2) holds less than 10^6). Nothing is saved; an attribute neither explains (an
    # on_update that sets other columns) leaves the form's general error.
    def save(attributes)
      @table_class.update_record(@record, attributes, self)
    rescue ActiveModel::RangeError, ActiveRecord::RangeError
      attributes.each_key { |name| @record.errors.add(name, :invalid) if out_of_range?(name) }
      false
    end

    def out_of_range?(name)
      value = @record.read_attribute(name)
      return true unless @record.class.type_for_attribute(name).serializable?(value)

      column = @record.class.columns_hash[name.to_s]
      return false unless column&.type == :decimal && column.precision && value.is_a?(Numeric)

      value.abs >= BigDecimal(10)**(column.precision - column.scale.to_i)
    end

    # The row re-read through the table's query (computed columns change too), or removed when
    # the edit took it out of the query. Scoped to this table's tbody: another table on the page
    # may show the same record under the same dom id.
    def row_stream
      target = %([id="#{params[:table_name]}_tbody"] > [id="#{dom_id(@record)}"])
      row = find_row(@record.id)
      return turbo_stream.remove_all(target) unless row

      turbo_stream.replace_all(target, partial: "infotable/tables/table_rows",
                                       locals: { records: [ row ], table_class: @table_class, updated: true })
    end
  end
end
