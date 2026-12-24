module Infotable
  # How a column is edited, parsed from its `editable:` option when the table is defined:
  #   column :title,  editable: true                                       # editor from the column's type
  #   column :status, editable: { as: :select, options: %w[draft published] }
  #   column :title,  editable: { attribute: :title, required: true, input: { maxlength: 120 } }
  # `attribute` is the record attribute the editor writes, `as` the kind of input, `options` the
  # choices of a select (an Array, or a Proc run in the view like `filter_options`), `input` extra
  # HTML attributes of the input.
  class Editor < Data.define(:attribute, :as, :options, :input)
    AS = %i[text textarea number select checkbox date datetime].freeze
    KEYS = %i[as attribute options input required].freeze

    # `editable: true` without as: (and without select options) picks the input from the column's type
    AS_BY_TYPE = {
      text: :textarea, boolean: :checkbox, date: :date, datetime: :datetime,
      integer: :number, float: :number, decimal: :number, number: :number, currency: :number, percent: :number
    }.freeze

    def self.build(column, spec)
      spec = parse_spec(column, spec)
      options = spec.fetch(:options, column[:filter_options])
      as = (spec[:as] || (options ? :select : AS_BY_TYPE.fetch(column[:type], :text))).to_sym
      input = spec.fetch(:input, {})

      raise ArgumentError, "#{where(column)}: as: must be one of #{AS.join(', ')} (got #{as.inspect})" unless AS.include?(as)
      raise ArgumentError, "#{where(column)}: a select needs options: (or the column's filter_options)" if as == :select && options.nil?
      raise ArgumentError, "#{where(column)}: options: takes an Array or a Proc" unless options.nil? || options.is_a?(Array) || options.respond_to?(:call)
      raise ArgumentError, "#{where(column)}: input: takes a Hash of HTML attributes" unless input.is_a?(Hash)
      if spec[:attribute].nil? && (column[:virtual] || column[:value] || %i[action actions].include?(column[:type]))
        raise ArgumentError, "#{where(column)}: a virtual, value: or action column needs attribute: (the record attribute to write)"
      end

      input = input.merge(required: true) if spec[:required]
      new(attribute: (spec[:attribute] || column[:name]).to_sym, as: as, options: options, input: input.freeze)
    end

    def self.parse_spec(column, spec)
      return {} if spec == true
      raise ArgumentError, "#{where(column)}: editable takes true or a Hash" unless spec.is_a?(Hash)

      unknown = spec.keys - KEYS
      raise ArgumentError, "#{where(column)}: unknown editable option(s) #{unknown.map(&:inspect).join(', ')}. Options: #{KEYS.join(', ')}" if unknown.any?

      spec
    end

    def self.where(column)
      "editable column :#{column[:name]}"
    end
    private_class_method :parse_spec, :where
  end
end
