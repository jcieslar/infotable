require "test_helper"
require "infotable/mcp"

class McpTest < ActiveSupport::TestCase
  setup { @dir = Dir.mktmpdir }
  teardown { FileUtils.rm_rf(@dir) }

  def payload(response)
    JSON.parse(response.content.first[:text])
  end

  def call(tool, **args)
    tool.call(server_context: nil, **args)
  end

  test "list_models describes models with columns and enums" do
    user = payload(call(Infotable::Mcp::ListModels)).find { _1["name"] == "User" }

    assert_equal "string", user["columns"]["name"]
    assert_equal "users", user["table"]
  end

  test "list_tables describes existing tables" do
    posts = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "PostsTable" }

    assert_equal "Post", posts["model"]
    assert posts["columns"].any? { _1["name"] == "title" }
    assert_includes posts.keys, "no_authorize_block"
    assert_equal "default", posts["theme"]
    assert_equal "compact", payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "CompactUsersTable" }["theme"]
  end

  test "describe_dsl lists column options from the code" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))

    assert_equal Infotable::VERSION, dsl["version"]
    assert_equal Infotable::Base::COLUMN_OPTIONS.map(&:to_s), dsl["column_options"]
    assert_includes dsl["generate_table_options"], "per_page"
  end

  test "describe_dsl lists the test helpers" do
    helpers = payload(call(Infotable::Mcp::DescribeDsl))["test_helpers"]

    assert_equal "infotable/test_helpers", helpers["require"]
    assert_equal %w[assert_infotable_includes assert_infotable_excludes].sort, helpers["assertions"].sort
    assert_includes helpers["result"], "scope_counts"
  end

  test "describe_dsl lists the themes and their slots" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))

    assert_includes dsl["table_settings"], "theme"
    assert_equal %w[default compact comfortable], dsl["themes"]
    assert_equal Infotable::Themes::SLOTS.map(&:to_s), dsl["theme_slots"]
  end

  test "table_options asks for a theme and generate_table writes it" do
    question = payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].find { _1["param"] == "theme" }
    assert_equal "default", question["default"]
    assert_equal %w[default compact comfortable], question["choices"]

    code = payload(call(Infotable::Mcp::GenerateTable, model: "Post", theme: "comfortable"))["code"]
    assert_match(/^  theme :comfortable$/, code)
  end

  test "describe_dsl, list_tables, table_options and generate_table cover footer totals" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))
    assert_includes dsl["column_options"], "aggregate"
    assert_equal %w[sum avg min max count], dsl["aggregates"]

    products = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "ProductsTable" }
    assert_equal({ "name" => "count", "price" => "avg", "cost" => "sum" }, products["aggregates"])

    question = payload(call(Infotable::Mcp::TableOptions, model: "Product"))["questions"].find { _1["param"] == "aggregate" }
    assert_includes question["choices"], "price"
    assert_not_includes question["choices"], "name"

    code = payload(call(Infotable::Mcp::GenerateTable, model: "Product", only: %w[name price], aggregate: %w[price:sum]))["code"]
    assert_match(/column :price,.*?aggregate: :sum\n/m, code)
  end

  test "describe_dsl, list_tables, table_options and generate_table cover cell partials, row_detail and live_updates" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))
    assert_includes dsl["column_options"], "partial"
    assert_equal %w[record value column], dsl["cell_partial"]["locals"]
    assert_includes dsl["table_settings"], "row_detail"
    assert_includes dsl["table_settings"], "live_updates"
    assert_equal 3, dsl["live_updates"]["broadcasts"].size

    detailed = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "DetailedUsersTable" }
    assert_equal [ true, true ], detailed.values_at("row_detail", "live_updates")
    assert_equal "users/status_pill", detailed["columns"].find { _1["name"] == "status" }["partial"]

    params = payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].map { _1["param"] }
    assert_includes params, "row_detail"
    assert_includes params, "live_updates"

    code = payload(call(Infotable::Mcp::GenerateTable, model: "Post", only: %w[title status], partial: %w[status:posts/status],
                                                       row_detail: "main_app.post_path(record)", live_updates: true))["code"]
    assert_match(/column :status,.*?partial: "posts\/status"\n/m, code)
    assert_match(/^  row_detail \{ \|record\| main_app\.post_path\(record\) \}$/, code)
    assert_match(/^  live_updates$/, code)
  end

  test "describe_dsl, list_tables, table_options and generate_table cover the theme switcher" do
    assert_includes payload(call(Infotable::Mcp::DescribeDsl))["table_settings"], "theme_switcher"
    tables = payload(call(Infotable::Mcp::ListTables)).index_by { _1["class"] }
    assert_equal %w[compact default comfortable], tables["SwitchableUsersTable"]["theme_switcher"]
    assert_equal [], tables["UsersTable"]["theme_switcher"]
    assert payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].any? { _1["param"] == "theme_switcher" }
    assert_match(/^  theme_switcher$/, payload(call(Infotable::Mcp::GenerateTable, model: "Post", only: %w[title], theme_switcher: true))["code"])
  end

  test "describe_dsl and list_tables cover scope tabs" do
    assert_includes payload(call(Infotable::Mcp::DescribeDsl))["table_settings"], "scope"
    users = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "UsersTable" }
    assert_equal %w[all active inactive pending], users["scopes"]
    assert_not payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].any? { _1["param"] == "scopes" } # Post has no enum
  end

  test "describe_dsl, list_tables, table_options and generate_table cover editing" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))
    assert_includes dsl["column_options"], "editable"
    assert_includes dsl["table_settings"], "authorize_edit"
    assert_equal %w[inline modal both], dsl["editable_options"]["edit_modes"]
    assert_equal Infotable::Editor::AS.map(&:to_s), dsl["editable_options"]["as"]

    users = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "EditableUsersTable" }
    assert_includes users["editable"], "name"
    assert_equal "inline", users["edit_mode"]

    questions = payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].index_by { _1["param"] }
    assert_includes questions["editable"]["choices"], "title"
    assert_not_includes questions["editable"]["choices"], "id"
    assert_equal "inline", questions["edit_mode"]["default"]

    code = payload(call(Infotable::Mcp::GenerateTable, model: "Post", editable: %w[title], edit_mode: "modal"))["code"]
    assert_match(/column :title,.*?editable: true\n/m, code)
    assert_match(/^  edit_mode :modal$/, code)
  end

  test "describe_dsl, list_tables, table_options and generate_table cover exports" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))
    assert_includes dsl["table_settings"], "export_formats"
    assert_includes dsl["table_settings"], "on_export"
    assert_equal({ "available" => true, "needs_gem" => "caxlsx" }, dsl["export_formats"]["xlsx"])

    tables = payload(call(Infotable::Mcp::ListTables)).index_by { _1["class"] }
    assert_equal %w[csv xlsx json], tables["ProductsTable"]["export_formats"]
    assert_equal %w[csv], tables["UsersTable"]["export_formats"]

    questions = payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].index_by { _1["param"] }
    assert_equal %w[csv xlsx json], questions["export_formats"]["choices"]
    assert_equal "none", questions["max_export_rows"]["default"]

    code = payload(call(Infotable::Mcp::GenerateTable, model: "Post", only: %w[title], export_formats: %w[csv json], max_export_rows: 10_000))["code"]
    assert_match(/^  export_formats :csv, :json$/, code)
    assert_match(/^  max_export_rows 10_000$/, code)
  end

  test "without caxlsx, table_options leaves xlsx out and says which gem it needs" do
    Infotable::Export.stub(:gem_available?, false) do
      options = payload(call(Infotable::Mcp::TableOptions, model: "Post"))

      assert_equal %w[csv json], options["questions"].find { _1["param"] == "export_formats" }["choices"]
      assert_includes options["notes"], "xlsx export needs the caxlsx gem in the Gemfile"
    end
  end

  test "describe_dsl, list_tables, table_options and generate_table cover batch actions" do
    options = payload(call(Infotable::Mcp::DescribeDsl))["batch_action_options"]
    assert_equal %w[url handler], options["one_of"]
    assert_includes options["optional"], "if"
    assert_includes options["optional"], "fields"
    assert_includes options["fields"]["types"], "select"

    moderation = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "ModerationPostsTable" }
    by_name = moderation["batch_actions"].index_by { _1["name"] }
    assert_equal [ "handler", true ], by_name["publish"].values_at("runs", "if")
    assert_equal [ "/posts/batch", true ], by_name["archive"].values_at("runs", "if")
    assert_equal %w[category note], by_name["move"]["fields"]

    questions = payload(call(Infotable::Mcp::TableOptions, model: "Post"))["questions"].map { _1["param"] }
    assert_includes questions, "batch_actions"

    code = payload(call(Infotable::Mcp::GenerateTable, model: "Post", only: %w[title], batch_actions: %w[archive]))["code"]
    assert_match(/batch_actions do\n\s+action :archive, confirm: "Archive %\{count\} rows\?",\n\s+handler: ->\(records, fields, controller\)/, code)
  end

  test "table_options proposes defaults from the model" do
    options = payload(call(Infotable::Mcp::TableOptions, model: "Post"))
    questions = options["questions"].index_by { _1["param"] }

    assert_equal "created_at:desc", questions["sort"]["default"]
    assert_includes questions["only"]["choices"], "title"
    assert_includes questions.keys, "authorize"
  end

  test "table_options rejects things that are not models" do
    assert_match(/not an ActiveRecord model/, call(Infotable::Mcp::TableOptions, model: "String").content.first[:text])
  end

  test "generate_table only shows the code unless write is set" do
    result = payload(call(Infotable::Mcp::GenerateTable, model: "Post", per_page: 50, sort: "title:asc", toolbar: "rail",
                                                         checkbox: true, authorize: "controller.current_user.present?"))

    assert_equal false, result["written"]
    assert_equal "app/infotable/posts_table.rb", result["path"]
    assert_match(/per_page 50/, result["code"])
    assert_match(/default_sort :title, :asc/, result["code"])
    assert_match(/toolbar :rail/, result["code"])
    assert_match(/checkbox_column/, result["code"])
    assert_match(/authorize \{ \|controller\| controller\.current_user\.present\? \}/, result["code"])
  end

  test "generate_table honors only" do
    code = payload(call(Infotable::Mcp::GenerateTable, model: "Post", only: %w[title status]))["code"]

    assert_match(/column :title/, code)
    assert_match(/column :status/, code)
    assert_no_match(/column :body/, code)
  end

  test "generate_table rejects code that does not parse" do
    response = call(Infotable::Mcp::GenerateTable, model: "Post", authorize: "controller.(")

    assert response.error?
    assert_match(/does not parse/, response.content.first[:text])
  end

  test "generate_table rejects an unknown model" do
    assert call(Infotable::Mcp::GenerateTable, model: "Nope").error?
  end

  test "TableWriter writes into the app and refuses to replace a file without overwrite" do
    Rails.stub(:root, Pathname.new(@dir)) do
      writer = Infotable::Mcp::TableWriter.new("Post")
      writer.write

      assert File.exist?(File.join(@dir, "app/infotable/posts_table.rb"))
      assert_raises(Infotable::Mcp::TableWriter::Error) { writer.write }
      assert writer.write(overwrite: true)
    end
  end

  test "validate_table passes a table and previews rows" do
    create_users
    report = payload(call(Infotable::Mcp::ValidateTable, name: "users_table", preview: 2))

    assert report["ok"]
    assert_equal 2, report["preview"].size
  end

  test "validate_table reports columns the model lacks and a bad default sort" do
    source = <<~RUBY
      class X < Infotable::Base
        query { User.all }
        column :name, type: :string
        column :nonexistent, type: :string
        default_sort :ghost
      end
    RUBY
    report = payload(call(Infotable::Mcp::ValidateTable, source: source))

    assert_equal false, report["ok"]
    assert report["problems"].any? { _1.include?(":nonexistent is not an attribute of User") }
    assert report["problems"].any? { _1.include?("default_sort :ghost") }
  end

  test "validate_table reports a failing query" do
    source = "class X < Infotable::Base\n  query { raise 'boom' }\nend"

    assert_match(/boom/, payload(call(Infotable::Mcp::ValidateTable, source: source))["problems"].first)
  end

  test "validate_table warns about a missing authorize" do
    source = "class X < Infotable::Base\n  query { User.all }\n  column :name\nend"
    report = payload(call(Infotable::Mcp::ValidateTable, source: source))

    assert report["ok"]
    assert report["problems"].any? { _1.start_with?("no authorize") }
  end

  test "the MCP tools know association columns, select not_in and date presets" do
    dsl = payload(call(Infotable::Mcp::DescribeDsl))
    assert_includes dsl["column_options"], "association"
    assert_equal %w[name label], dsl["association"]["options"]
    assert_equal %w[in not_in], dsl["select_filter_ops"]
    assert_includes dsl["date_presets"], "last_7_days"

    posts = payload(call(Infotable::Mcp::ListTables)).find { _1["class"] == "PostsTable" }
    assert_equal({ "name" => "author", "label" => nil }, posts["columns"].find { _1["name"] == "author" }["association"])

    assert payload(call(Infotable::Mcp::TableOptions, model: "Comment"))["notes"].any? { _1.include?("association: true") }
    assert_match(/column :author,\n\s+association: true/, payload(call(Infotable::Mcp::GenerateTable, model: "Comment"))["code"])
  end

  test "validate_table checks an association column against the model" do
    source = "class X < Infotable::Base\n  query { Post.all }\n  column :author, association: true\n  column :comments, association: true\n  column :writer, association: { name: :author, label: :nickname }\nend"
    problems = payload(call(Infotable::Mcp::ValidateTable, source: source))["problems"]

    assert problems.none? { _1.include?(":author") && !_1.include?("nickname") }, problems.inspect
    assert problems.any? { _1.include?("column :comments") && _1.include?("belongs_to") }, problems.inspect
    assert problems.any? { _1.include?("nickname") }, problems.inspect
  end

  test "an unknown table is an error, not a crash" do
    assert call(Infotable::Mcp::ValidateTable, name: "nothing_table").error?
  end

  test "the server exposes tools, the prompt and the readme" do
    server = Infotable::Mcp::Server.build
    handle = ->(method, params = {}) { JSON.parse(server.handle_json({ jsonrpc: "2.0", id: 1, method: method, params: params }.to_json))["result"] }

    assert_equal %w[describe_dsl generate_table list_models list_tables table_options validate_table], handle.("tools/list")["tools"].map { _1["name"] }.sort
    assert_equal [ "new_table" ], handle.("prompts/list")["prompts"].map { _1["name"] }
    assert_match(/Post/, handle.("prompts/get", { name: "new_table", arguments: { model: "Post" } })["messages"].first["content"]["text"])
    assert_match(/InfoTable/, handle.("resources/read", { uri: "infotable://readme" })["contents"].first["text"])
  end
end
