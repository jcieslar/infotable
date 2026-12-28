module Infotable
  # Global search: every whitespace-separated term must match (case-insensitively) at least one
  # searchable column. Non-text columns are matched on their text representation.
  class SearchProcessor
    MAX_TERMS = 5
    MAX_TERM_LENGTH = 100

    attr_reader :query, :table_class, :term

    def initialize(query, table_class, term)
      @query = query
      @table_class = table_class
      @term = term.to_s.delete("\u0000") # PostgreSQL rejects NUL bytes
    end

    def apply
      columns = searchable_columns
      return query if columns.empty?

      terms.reduce(query) do |relation, word|
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(word)}%"
        conditions = columns.map { condition(_1) }
        relation.where(conditions.join(" OR "), *[ pattern ] * columns.size)
      end
    end

    private

    def terms
      term.split.first(MAX_TERMS).map { _1.first(MAX_TERM_LENGTH) }
    end

    # Aggregate (HAVING) columns can't be searched with WHERE
    def searchable_columns
      table_class.searchable_columns.reject { |col| col[:virtual] && col[:sql].blank? }
    end

    # One `?` for the pattern: the column's text, or the label of an association column's record
    def condition(column)
      return Infotable::Association.new(query.model, column).search_condition if column[:association] && column[:sql].blank?

      ref = column[:sql].presence || "#{query.model.table_name}.#{column[:name]}"
      Infotable::Sql.like(query.model.connection, "CAST(#{ref} AS text)")
    end
  end
end
