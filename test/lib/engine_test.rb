require "test_helper"
require "open3"

class EngineTest < ActiveSupport::TestCase
  test "Pagy is not mixed into host controllers or views" do
    assert_not_includes ApplicationController.ancestors, Pagy::Method
    assert_not_includes ActionView::Base.ancestors, Pagy::Method
    assert_includes Infotable::TablesController.ancestors, Pagy::Method
  end

  test "engine JS path is registered once" do
    path = Infotable::Engine.root.join("app/assets/javascripts")
    assert_equal 1, Rails.application.config.assets.paths.count { _1.to_s == path.to_s }
  end

  test "host app/infotable tables are autoloadable" do
    assert_equal UsersTable, Object.const_get(:UsersTable)
  end

  test "the Infotable deprecator is registered with the host app" do
    assert_same Infotable.deprecator, Rails.application.deprecators[:infotable]
  end

  test "engine helpers available in host views" do
    assert_includes ApplicationController._helpers.ancestors, Infotable::TablesHelper
  end

  test "the app boots when ActionController::Base is loaded before the initializers run" do
    script = <<~RUBY
      require "./test/dummy/config/application"
      ActionController::Base
      Rails.application.initialize!
      print ApplicationController._helpers.include?(Infotable::TablesHelper)
    RUBY
    output, error, status = Open3.capture3({ "RAILS_ENV" => "test" }, RbConfig.ruby, "-e", script, chdir: Infotable::Engine.root.to_s)

    assert status.success?, error
    assert_equal "true", output
  end
end
