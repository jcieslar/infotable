module Infotable
  # A bulk action of a table's action bar, parsed from its definition when the table is defined:
  #
  #   batch_actions do
  #     action :feature, url: "/posts/feature", method: :patch           # your endpoint gets params[:ids]
  #     action :archive, handler: ->(posts) { posts.update_all(archived: true) }
  #     action :publish, if: ->(post) { post.draft? }, handler: ->(posts) { posts.update_all(status: "published") }
  #     action :move, fields: { category: { as: :select, options: %w[news blog] }, note: :textarea },
  #                   confirm: "Move %{count} posts?", handler: ->(posts, fields) { posts.update_all(category: fields[:category]) }
  #   end
  #
  # A `url:` action sends the ids to the app's own endpoint. A `handler:` action is run by the engine
  # (POST tables/:table_name/batch_actions/:name) on the selected rows of the table's query. `if:`
  # decides per row whether the action applies; `fields:` are inputs of a dialog, sent with the ids.
  class BatchAction < Data.define(:name, :label, :url, :http_method, :handler, :condition, :fields, :confirm, :color)
    METHODS = %i[get post put patch delete].freeze
    COLORS = %i[default primary success warning danger].freeze
    OPTIONS = %i[label url method handler if fields confirm color].freeze

    # An input of the action's dialog. `as` is the kind of input (the editing inputs), `options` the
    # choices of a select: an Array, or a Proc run in the view like `filter_options`.
    class Field < Data.define(:name, :as, :label, :options, :required)
      KEYS = %i[as label options required].freeze

      def self.build(action, name, spec)
        spec = { as: spec } if spec.is_a?(Symbol) || spec.is_a?(String)
        where = "batch action :#{action} field :#{name}"
        raise ArgumentError, "#{where}: takes an input type (#{Editor::AS.join(', ')}) or a Hash" unless spec.is_a?(Hash)

        unknown = spec.keys - KEYS
        raise ArgumentError, "#{where}: unknown option(s) #{unknown.map(&:inspect).join(', ')}. Options: #{KEYS.join(', ')}" if unknown.any?

        options = spec[:options]
        as = (spec[:as] || (options ? :select : :text)).to_sym
        raise ArgumentError, "#{where}: as: must be one of #{Editor::AS.join(', ')} (got #{as.inspect})" unless Editor::AS.include?(as)
        raise ArgumentError, "#{where}: a select needs options:" if as == :select && options.nil?
        raise ArgumentError, "#{where}: options: takes an Array or a Proc" unless options.nil? || options.is_a?(Array) || options.respond_to?(:call)

        new(name: name.to_sym, as: as, label: spec[:label] || name.to_s.humanize, options: options, required: spec[:required] ? true : false)
      end

      # Why a submitted value is refused (:blank or :inclusion), nil when it is fine. `choices`: the
      # values a select offers. A required checkbox has to be ticked.
      def error(value, choices = nil)
        blank = as == :checkbox ? value != "1" : value.blank?
        return :blank if required && blank
        return :inclusion if as == :select && value.present? && !choices.include?(value)

        nil
      end
    end

    # The rows a handler runs on: `records`, a relation of the model by primary key, holds `size` of
    # the `selected` rows (those the action applies to)
    Target = Data.define(:records, :size, :selected)

    def self.build(name, options)
      where = "batch action :#{name}"
      unknown = options.keys - OPTIONS
      raise ArgumentError, "#{where}: unknown option(s) #{unknown.map(&:inspect).join(', ')}. Options: #{OPTIONS.join(', ')}" if unknown.any?

      url, handler, condition = options.values_at(:url, :handler, :if)
      raise ArgumentError, "#{where}: takes url: (your endpoint) or handler: (run by the engine), not both" if url && handler
      raise ArgumentError, "#{where}: needs url: (your endpoint) or handler: (run by the engine)" if url.nil? && handler.nil?
      raise ArgumentError, "#{where}: url must be a String" if handler.nil? && !(url.is_a?(String) && url.present?)
      raise ArgumentError, "#{where}: handler: takes a Proc" unless handler.nil? || handler.respond_to?(:call)
      raise ArgumentError, "#{where}: method: is for url: actions (the engine's endpoint is a POST)" if handler && options.key?(:method)
      raise ArgumentError, "#{where}: if: takes a Proc that receives the record" unless condition.nil? || condition.respond_to?(:call)

      method = options.fetch(:method, :post).to_s.downcase.to_sym
      color = options.fetch(:color, :default).to_s.to_sym
      fields = options.fetch(:fields, {})
      raise ArgumentError, "#{where}: method must be one of #{METHODS.inspect}" unless METHODS.include?(method)
      raise ArgumentError, "#{where}: color must be one of #{COLORS.inspect}" unless COLORS.include?(color)
      raise ArgumentError, "#{where}: fields: takes a Hash of name => input type or options" unless fields.is_a?(Hash)

      new(name: name.to_sym, label: options[:label] || name.to_s.humanize, url: url, http_method: handler ? :post : method,
          handler: handler, condition: condition, fields: fields.map { |field, spec| Field.build(name, field, spec) }.freeze,
          confirm: options[:confirm], color: color)
    end

    # Run by the engine (handler:), not by the app's endpoint (url:)
    def handled?
      !handler.nil?
    end

    def conditional?
      !condition.nil?
    end

    def dialog?
      fields.any?
    end

    # The `if:` Proc gets the record, and the controller when it takes two arguments
    def applies_to?(record, controller = nil)
      condition.nil? || call_with(condition, record, controller) ? true : false
    end

    # The submitted values of the fields, by field name: strings, an unticked checkbox "0", anything
    # not a field (or not a plain value) dropped
    def field_values(params)
      params = params.to_unsafe_h if params.respond_to?(:to_unsafe_h)
      params = params.is_a?(Hash) ? params.stringify_keys : {}
      fields.to_h do |field|
        value = params[field.name.to_s]
        value = value.to_s if value.is_a?(Numeric) || value == true || value == false
        value = nil unless value.is_a?(String)
        [ field.name, field.as == :checkbox && value.nil? ? "0" : value ]
      end.with_indifferent_access
    end

    # The rows of `query` (the table's rows under the request's scope, filters and search) that the
    # selection names and the action applies to. Rows are picked in SQL when the table's id method
    # is a column; `if:` (and an id method that is not one) runs over the named rows in Ruby.
    def target(table, query, selection, controller = nil)
      model = query.model
      key = model.primary_key
      column = table.checkbox_id_column(model)
      named = column ? selection.narrow(query, column) : query

      if column && condition.nil? && named.group_values.empty?
        keys = named.unscope(:order).pluck(model.arel_table[key])
        return Target.new(records: model.unscoped.where(key => keys), size: keys.size, selected: keys.size)
      end

      keys = []
      selected = 0
      Batches.each(named, of: 1000) do |records|
        records.each do |record|
          next unless column || selection.include?(table.checkbox_value(record).to_s)

          selected += 1
          keys << record[key] if applies_to?(record, controller)
        end
      end
      keys.compact!
      Target.new(records: model.unscoped.where(key => keys), size: keys.size, selected: selected)
    end

    # The handler gets the records, the fields' values and the controller, as many as it takes
    def call(records, values, controller)
      call_with(handler, records, values, controller)
    end

    # Builds the list of `batch_actions do ... end`
    class Builder
      attr_reader :actions

      def initialize
        @actions = []
      end

      def action(name, **options)
        raise ArgumentError, "batch action :#{name} is defined twice" if @actions.any? { _1.name == name.to_sym }

        @actions << BatchAction.build(name, options)
      end
    end

    private

    def call_with(callable, *args)
      arity = callable.respond_to?(:arity) ? callable.arity : -1
      callable.call(*(callable.respond_to?(:lambda?) && callable.lambda? && arity >= 0 ? args.first(arity) : args))
    end
  end

  # The rows a batch request names: `ids` (the checkbox values of the rows the user ticked, a Set),
  # or, with `ids` nil, every row matching the table's scope, filters and search except `except`
  class BatchSelection < Data.define(:ids, :except)
    # From a request: { ids: [...] } (or "1,2,3"), or { all: true, except: [...] }
    def self.parse(params)
      if params[:all] == true || params[:all] == "true"
        new(ids: nil, except: strings(params[:except]))
      else
        new(ids: strings(params[:ids]), except: Set.new.freeze)
      end
    end

    def self.strings(value)
      value = value.split(",") if value.is_a?(String)
      Array(value).filter_map { _1.to_s.strip.presence if _1.is_a?(String) || _1.is_a?(Integer) }.to_set.freeze
    end
    private_class_method :strings

    def all?
      ids.nil?
    end

    # `query` cut to the selection by `column` (the table's id column)
    def narrow(query, column)
      if all?
        except.empty? ? query : query.where.not(column => except)
      else
        query.where(column => ids)
      end
    end

    def include?(id)
      all? ? !except.include?(id) : ids.include?(id)
    end
  end
end
