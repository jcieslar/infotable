require "test_helper"
require "csv"

class LargeExportTest < ActionDispatch::IntegrationTest
  test "an export longer than one batch has every row once, in the requested order" do
    now = Time.current
    User.insert_all(Array.new(2_100) { |i| { name: "User #{i}", email: "u#{i}@example.com", age: i % 50, created_at: now, updated_at: now } })

    get "/infotable/tables/users_table/export", params: { visible_columns: "email,age", sort: "age:desc,email:asc" }

    assert_response :success
    expected = User.order(age: :desc, email: :asc).pluck(:email, :age).map { |email, age| [ email, age.to_s ] }
    assert_equal expected, CSV.parse(response.body).drop(1)
  end
end
