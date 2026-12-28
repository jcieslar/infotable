module Infotable
  # Runs a table's `handler:` batch actions. In order: the table's `authorize` (403), the action (404
  # for an unknown name or a `url:` action), the values of its fields (422, the errors go into the
  # action's dialog), then the rows: the selection of the JSON body (ids, or all + except) among the
  # table's rows under the scope, filters and search of the query string, and the action's `if:` per
  # row. Answers with a Turbo Stream: a message above the table, and the table reloaded.
  class BatchActionsController < ApplicationController
    include TableLoading

    # An id PostgreSQL cannot represent (10**40) is a bad request, not a crash
    rescue_from ActiveRecord::RangeError do
      render plain: "Parameter out of range", status: :bad_request
    end

    before_action :load_batch_action

    def create
      values = @action.field_values(params[:fields])
      errors = field_errors(values)
      return render(turbo_stream: errors_stream(errors), status: :unprocessable_entity) if errors.any?

      query = Infotable::TableQuery.new(@table_class, params, self).relation
      target = @action.target(@table_class, query, Infotable::BatchSelection.parse(params), self)
      kind, message = target.size.zero? ? [ :alert, t("infotable.batch.none", label: @action.label) ] : run(target, values)

      render turbo_stream: [
        turbo_stream.update("#{params[:table_name]}_batch_flash", partial: "infotable/tables/batch_flash", locals: { kind: kind, message: message }),
        # A fresh frame that loads the table's state again (the query string is the frame's)
        turbo_stream.replace("#{params[:table_name]}_content", partial: "infotable/tables/frame",
                             locals: { table_name: params[:table_name], src: [ table_path(params[:table_name]), request.query_parameters.to_query.presence ].compact.join("?") })
      ]
    end

    private

    def load_batch_action
      @action = @table_class.find_batch_action(params[:batch_action])
      head :not_found unless @action&.handled?
    end

    # A handler's String is the message, { alert: "..." } (or notice:) picks its kind too; anything
    # else gives "Label: N rows". Rows the action's `if:` refused are counted after it.
    # Instrumented as batch.infotable (payload: table, action, rows (the handler's), selected).
    def run(target, values)
      payload = { table: @table_class.name, action: @action.name, rows: target.size, selected: target.selected }
      result = ActiveSupport::Notifications.instrument("batch.infotable", payload) { @action.call(target.records, values, self) }
      kind, message = result.symbolize_keys.slice(:notice, :alert).first if result.is_a?(Hash)
      message = result if result.is_a?(String)
      message ||= t("infotable.batch.done", label: @action.label, count: target.size)

      skipped = target.selected - target.size
      message = "#{message} #{t('infotable.batch.skipped', count: skipped)}" if skipped.positive?
      [ kind || :notice, message ]
    end

    # A select takes only one of the options its dialog shows
    def field_errors(values)
      @action.fields.filter_map do |field|
        choices = helpers.infotable_editor_option_values(field) if field.as == :select
        error = field.error(values[field.name], choices)
        t("infotable.batch.field_#{error}", field: field.label) if error
      end
    end

    def errors_stream(errors)
      turbo_stream.update("#{helpers.infotable_batch_dialog_id(params[:table_name], @action)}_error", errors.to_sentence)
    end
  end
end
