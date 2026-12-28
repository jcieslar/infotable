module Infotable
  # Live updates of tables with `live_updates`. The table's wrapper subscribes the page to a signed
  # Turbo stream (`turbo_stream_from`) named after the table class, plus what its block returns.
  # A broadcast carries no row data: it names the row (dom id and id) and what happened to it, and
  # the page reads the row again through the engine with that user's `authorize`, query and theme.
  # A broadcast cannot show anyone a row the table would not show them; the stream only says which
  # rows changed. Needs Action Cable (turbo-rails' Turbo::StreamsChannel).
  module LiveUpdates
    module_function

    def streamables(table, to = nil)
      [ "infotable", table.name, *Array.wrap(to) ]
    end

    # action: :update (re-read the row if it is on the page), :remove, :refresh (reload the rows)
    def broadcast(table, action, record = nil, to: nil)
      table = Infotable::TableResolver.resolve(table) unless table.is_a?(Class)
      raise ArgumentError, "#{table.name || table} has no live_updates" unless table.live_updates?

      Turbo::StreamsChannel.broadcast_append_to(*streamables(table, to), targets: %([data-infotable-live="#{table.name}"]), html: signal(action, record))
    end

    # What the table controller reacts to (its `live` target); it removes the element as it arrives
    def signal(action, record = nil)
      data = { "infotable--table-target": "live", live_action: action }
      data.update(live_row: ActionView::RecordIdentifier.dom_id(record), live_id: record.id) if record
      ActionController::Base.helpers.tag.template(data: data)
    end
  end
end
