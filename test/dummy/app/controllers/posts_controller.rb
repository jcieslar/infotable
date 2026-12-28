class PostsController < ApplicationController
  SHOWN = 100 # ids put back in the redirect's URL; a longer list is shown by its size

  def index
    # The infotable helper will handle rendering the table
  end

  # Demo endpoint for the table's batch actions: shows what the app receives
  def batch
    ids = Array(params[:ids])
    # Turbo only follows redirects after non-GET form submissions, like a real app would do
    unless request.get?
      return redirect_to(batch_posts_path(ids: ids.first(SHOWN), count: ids.size, via: request.request_method, fields: params[:fields]&.to_unsafe_h), status: :see_other)
    end

    count = (params[:count] || ids.size).to_i
    text = "#{params[:via] || request.request_method} ids=#{ids.join(',')}"
    text += " (#{count} ids)" if count > ids.size
    text += " fields=#{params[:fields].to_unsafe_h.to_query}" if params[:fields].present?
    render html: helpers.tag.p(text, id: "batch-result"), layout: "application"
  end
end
