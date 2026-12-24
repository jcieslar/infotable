module Infotable
  # Resolves params[:table_name] to its table class (404 when there is none) and runs the
  # table's `authorize` block (403 when it refuses)
  module TableLoading
    extend ActiveSupport::Concern

    included do
      before_action :load_table_class
      before_action :authorize_table
      before_action :load_theme_name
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

    # ?theme= renders this request with another registered theme (the theme switcher, `infotable theme:`);
    # anything else is ignored. The views read it through `infotable_theme` and keep it in their links.
    def load_theme_name
      requested = params[:theme]
      @infotable_theme_name = Infotable::Themes.names.find { _1.to_s == requested } if requested.is_a?(String)
    end
  end
end
