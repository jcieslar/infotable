module Infotable
  # A column that shows a belongs_to association of the table's model:
  #
  #   column :author, association: true                     # labelled by name, title, label or email
  #   column :author, association: { label: :full_name }
  #   column :editor_email, association: { name: :editor, label: :email }
  #
  # The cell shows the associated record's label (the association is preloaded). The select filter
  # lists the associated records the table's rows point at and compares the foreign key. Sort and
  # search read the label through a sub-select on the foreign key, so the table's query needs no join
  # and may join the same table itself. Built per model, when a request needs it.
  class Association
    OPTIONS = %i[name label].freeze
    LABELS = %w[name title label email].freeze
    INNER = "infotable_association".freeze # the associated table inside a sub-select (it may be the table's own)

    # The column's `association:` option as { name:, label: }; raises on anything else
    def self.parse(column_name, value)
      spec = value == true ? {} : value
      raise ArgumentError, "column :#{column_name}: association: takes true or a Hash (#{OPTIONS.join(', ')})" unless spec.is_a?(Hash)

      unknown = spec.keys - OPTIONS
      raise ArgumentError, "column :#{column_name}: association: does not know #{unknown.map(&:inspect).join(', ')}" if unknown.any?

      { name: (spec[:name] || column_name).to_sym, label: spec[:label]&.to_sym }.freeze
    end

    def initialize(model, column)
      spec = column[:association]
      @model = model
      @reflection = model.reflect_on_association(spec[:name])
      unless @reflection&.belongs_to? && !@reflection.polymorphic? && @reflection.foreign_key.is_a?(String)
        raise ArgumentError, "column :#{column[:name]}: association: needs a belongs_to :#{spec[:name]} of #{model.name} " \
                             "(not polymorphic, one foreign key)"
      end

      @klass = @reflection.klass
      @label = (spec[:label] || LABELS.find { @klass.column_names.include?(_1) } || @klass.primary_key).to_s
      raise ArgumentError, "column :#{column[:name]}: #{@klass.name} has no column #{@label} to label the association with" unless @klass.column_names.include?(@label)
    end

    # The foreign key in the table's rows, e.g. "posts"."author_id"
    def foreign_key_sql
      "#{quote_table(@model.table_name)}.#{quote_column(@reflection.foreign_key)}"
    end

    # Attribute type of the foreign key, to cast filter values
    def foreign_key_type
      @model.type_for_attribute(@reflection.foreign_key).type
    end

    # The label of a row's associated record, as SQL (sorting)
    def label_sql
      "(SELECT #{inner(@label)} FROM #{quote_table(@klass.table_name)} #{INNER} WHERE #{inner(primary_key)} = #{foreign_key_sql})"
    end

    # The row's associated record has a label like the one bind (`?`), e.g. "%ann%" (searching)
    def search_condition
      like = Infotable::Sql.like(@klass.connection, "CAST(#{inner(@label)} AS text)")
      "#{foreign_key_sql} IN (SELECT #{inner(primary_key)} FROM #{quote_table(@klass.table_name)} #{INNER} WHERE #{like})"
    end

    # The cell: the label of the record's associated record (nil without one)
    def label_of(record)
      record.public_send(@reflection.name)&.public_send(@label)
    end

    # [label, id] of the associated records that `rows` point at, by label, at most `limit` (nil: all)
    def options(rows, limit = nil)
      scope = in_rows(rows).order(@label => :asc, primary_key => :asc)
      scope = scope.limit(limit) if limit
      scope.pluck(@label, primary_key)
    end

    # { "id" => "label" } of the given ids, only those `rows` point at (a URL cannot read other records)
    def labels(rows, ids)
      in_rows(rows).where(primary_key => ids).pluck(primary_key, @label).to_h { |id, label| [ id.to_s, label.to_s ] }
    end

    private

    def in_rows(rows)
      @klass.where(primary_key => rows.unscope(:order).reselect(Arel.sql(foreign_key_sql)))
    end

    def primary_key
      @reflection.association_primary_key
    end

    def inner(column)
      "#{INNER}.#{quote_column(column)}"
    end

    def quote_table(name)
      @klass.connection.quote_table_name(name)
    end

    def quote_column(name)
      @klass.connection.quote_column_name(name)
    end
  end
end
