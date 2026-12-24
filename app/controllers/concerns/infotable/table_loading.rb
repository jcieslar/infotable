module Infotable
  # Resolves params[:table_name] to its table class (404 when there is none) and runs the
  # table's `authorize` block (403 when it refuses)
  module TableLoading
    extend ActiveSupport::Concern

    included do
      before_action :load_table_class
      before_action :authorize_table
    end

    private

    def load_table_class
      @table_class = Infotable::TableResolver.resolve(params[:table_name])
    rescue Infotable::TableResolver::NotFound => e
      render plain: e.message, status: :not_found
    end

    def authorize_table
      head :forbidden unless @table_class.authorized?(self)
    end
  end
end
