module Infotable
  # Reads a relation's records in batches from one run of its query, so the batches keep its
  # ORDER BY and the rows are sorted once. LIMIT/OFFSET batches (still the fallback) re-run the
  # query for every batch and skip all the rows before it, which makes an export of N rows
  # O(N^2 / batch size): minutes for a million rows. PostgreSQL reads through a cursor, SQLite
  # steps one prepared statement.
  module Batches
    module_function

    def each(relation, of:, &block)
      relation.model.with_connection do |connection|
        if relation.eager_loading?
          offset_batches(relation, of, &block) # eager_load's aliased columns need Active Record's own loading
        elsif Sql.postgresql?(connection)
          cursor_batches(relation, of, connection, &block)
        elsif Sql.sqlite?(connection)
          statement_batches(relation, of, connection, &block)
        else
          offset_batches(relation, of, &block)
        end
      end
    end

    # A cursor lives in a transaction; FETCH must not be answered from the query cache, which
    # would hand back the first batch forever. The transaction is open for the whole download and
    # idle while a slow client reads a batch, so a server's idle_in_transaction_session_timeout
    # is lifted for it (SET LOCAL ends with the transaction).
    def cursor_batches(relation, size, connection)
      model = relation.model
      cursor = connection.quote_column_name("infotable_batches_#{SecureRandom.hex(6)}")
      model.uncached do
        connection.transaction do
          connection.execute("SET LOCAL idle_in_transaction_session_timeout = 0")
          connection.execute("DECLARE #{cursor} NO SCROLL CURSOR FOR #{relation.to_sql}")
          loop do
            records = model.find_by_sql("FETCH FORWARD #{size} FROM #{cursor}")
            yield preload(relation, records) if records.any?
            break if records.size < size
          end
          connection.execute("CLOSE #{cursor}")
        end
      end
    end

    def statement_batches(relation, size, connection)
      model = relation.model
      sql = relation.to_sql
      statement = connection.raw_connection.prepare(sql)
      columns = statement.columns
      loop do
        rows = []
        ActiveSupport::Notifications.instrument("sql.active_record", sql: sql, name: "#{model.name} Load", binds: [], type_casted_binds: [], connection: connection) do
          while rows.size < size && (row = statement.step)
            rows << row
          end
        end
        records = ActiveRecord::Result.new(columns, rows).map { |attributes| model.instantiate(attributes) }
        yield preload(relation, records) if records.any?
        break if rows.size < size
      end
    ensure
      statement&.close
    end

    def offset_batches(relation, size)
      offset = 0
      loop do
        records = relation.limit(size).offset(offset).to_a
        yield records if records.any?
        break if records.size < size

        offset += size
      end
    end

    # The same preloading as Relation#to_a (one Preloader per preload value)
    def preload(relation, records)
      (relation.preload_values + relation.includes_values).each do |associations|
        ActiveRecord::Associations::Preloader.new(records: records, associations: associations).call
      end
      records
    end
  end
end
