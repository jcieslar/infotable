require "test_helper"

class BatchActionsRenderTest < ActionDispatch::IntegrationTest
  setup do
    author = Author.create!(name: "A")
    @posts = 3.times.map { |i| Post.create!(author: author, title: "p#{i}") }
  end

  test "frame renders a select-all header and a checkbox per row with the record id" do
    get "/infotable/tables/posts_table", params: { per_page: 50 }
    doc = Nokogiri::HTML(response.body)
    assert doc.at_css('thead input[type=checkbox][data-infotable--table-target="selectAll"]')
    values = doc.css('tbody input[data-infotable--table-target="rowCheckbox"]').map { _1["value"].to_i }
    assert_equal @posts.map(&:id).sort, values.sort
  end

  test "tables without batch actions render no checkboxes" do
    User.create!(name: "u", email: "u@x.io")
    get "/infotable/tables/users_table"
    assert_select "input[type=checkbox]", 0
  end

  test "host page renders the action bar with data attributes" do
    get "/posts"
    doc = Nokogiri::HTML(response.body)
    buttons = doc.css("[data-infotable--table-target=batchBar] button[data-batch-url]")
    assert_equal %w[export feature delete], buttons.map { _1["data-batch-name"] }
    delete = buttons.last
    assert_equal "delete", delete["data-batch-method"]
    assert_equal "Delete %{count} posts?", delete["data-batch-confirm"]
    assert_match(/bg-red-600/, delete["class"])
    assert_equal "%{count} selected".sub("%{count}", "__COUNT__"), doc.at_css("[data-infotable--table-target=batchCount]")["data-template"]
  end

  test "action bar is absent for tables without batch actions" do
    get "/users"
    assert_select "[data-infotable--table-target=batchBar]", 0
  end

  test "dummy endpoint receives ids[] with the verbs the JS uses" do
    get "/posts/batch", params: { ids: [ "1", "2" ] }
    assert_select "#batch-result", "GET ids=1,2"

    # non-GET submissions are answered with a redirect, as Turbo expects
    delete "/posts/batch", params: { ids: [ "3" ] }
    assert_redirected_to "/posts/batch?count=1&ids%5B%5D=3&via=DELETE"
    follow_redirect!
    assert_select "#batch-result", "DELETE ids=3"

    post "/posts/batch", params: { ids: [ "4" ], _method: "patch" }
    follow_redirect!
    assert_select "#batch-result", "PATCH ids=4"
  end

  test "the JS sends a url: action's ids as JSON, past Rack's 4096 form fields, with the verb in X-HTTP-Method-Override" do
    ids = (1..5000).map(&:to_s)
    post "/posts/batch", params: { ids: ids, fields: { reason: "spam" } }.to_json,
                         headers: { "Content-Type" => "application/json", "X-HTTP-Method-Override" => "PATCH" }

    assert_redirected_to "/posts/batch?#{{ count: 5000, fields: { reason: "spam" }, ids: ids.first(100), via: "PATCH" }.to_query}"
    follow_redirect!
    assert_select "#batch-result", "PATCH ids=#{ids.first(100).join(',')} (5000 ids) fields=reason=spam"
  end

  test "an action with an if: marks each row's checkbox with the actions that apply to it" do
    author = Author.first
    draft = Post.create!(author: author, title: "d", status: "draft")
    archived = Post.create!(author: author, title: "a", status: "archived")
    get "/infotable/tables/moderation_posts_table", params: { per_page: 50 }

    boxes = Nokogiri::HTML(response.body).css("tbody input[data-infotable--table-target=rowCheckbox]").index_by { _1["value"].to_i }
    assert_equal "publish archive", boxes[draft.id]["data-batch-actions"]
    assert_equal "", boxes[archived.id]["data-batch-actions"]
    assert_equal "archive", boxes[@posts.first.id]["data-batch-actions"], "a post without status is not a draft"

    get "/infotable/tables/posts_table"
    assert_nil Nokogiri::HTML(response.body).at_css("tbody input[data-batch-actions]"), "no if:, no list"
  end

  test "handler: actions post to the engine; an action with fields renders its dialog in the table's theme" do
    get "/moderation"
    doc = Nokogiri::HTML(response.body)
    buttons = doc.css("[data-infotable--table-target=batchBar] button[data-batch-name]").index_by { _1["data-batch-name"] }

    assert_equal %w[feature publish move archive], buttons.keys
    assert_equal [ "/infotable/tables/moderation_posts_table/batch_actions/feature", "post", "true" ], %w[data-batch-url data-batch-method data-batch-handled].map { buttons["feature"][_1] }
    assert_equal "true", buttons["publish"]["data-batch-conditional"]
    assert buttons["publish"].at_css("[data-batch-applies][hidden]")
    assert_equal [ "/posts/batch", "patch", nil ], %w[data-batch-url data-batch-method data-batch-handled].map { buttons["archive"][_1] }
    assert_equal "moderation_posts_table_batch_move", buttons["move"]["data-batch-dialog"]

    theme = Infotable::Themes.fetch(:default)
    dialog = doc.at_css("dialog#moderation_posts_table_batch_move")
    assert_equal theme[:dialog], dialog["class"].split(" ", 4).last
    assert_equal "Move %{count} posts to another category?", dialog.at_css("[data-batch-confirm-text]")["data-template"]
    category = dialog.at_css("select[name=category][required]")
    assert_equal [ "", *ModerationPostsTable::CATEGORIES ], category.css("option").map { _1["value"].to_s }
    assert_includes category["class"], theme[:form_input]
    assert dialog.at_css("textarea[name=note]:not([required])")
    assert_equal "Move", dialog.at_css("button[type=submit]").text
    assert doc.at_css("#moderation_posts_table_batch_flash")
  end

  test "pl and en have the batch strings" do
    %i[en pl].each do |loc|
      %w[selected clear select_all select_row].each { assert I18n.exists?("infotable.batch.#{_1}", loc), "#{loc} #{_1}" }
    end
  end
end
