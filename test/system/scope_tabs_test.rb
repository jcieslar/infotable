require "application_system_test_case"

# The /users table has tabs: All users, Active, Inactive, Pending
class ScopeTabsTest < ApplicationSystemTestCase
  setup do
    create_users # Alice active, Bob inactive, Carol pending
    User.create!(name: "Dave Active", email: "dave@example.com", status: "active")
  end

  def query
    Rack::Utils.parse_nested_query(URI.parse(current_url).query.to_s)
  end

  def names(expected_count)
    page.document.synchronize do
      list = all("turbo-frame#users_table_content tbody tr td strong").map(&:text)
      raise Capybara::ExpectationNotMet, "expected #{expected_count} names, got #{list.inspect}" unless list.size == expected_count

      list
    end
  end

  def tab(label)
    find("turbo-frame#users_table_content nav[aria-label=Views] a", text: label)
  end

  test "a tab narrows the rows, is remembered in the address bar and survives a reload" do
    visit "/users"
    wait_for_table("users_table")
    names(4)
    assert_equal "true", tab("All users")["aria-current"]
    assert_equal "All users 4", tab("All users").text.squish

    tab("Active").click
    assert_equal [ "Alice Smith", "Dave Active" ], names(2).sort
    assert_selector "nav[aria-label=Views] a[aria-current=true]", text: "Active"
    Timeout.timeout(5) { sleep 0.05 until query.dig("users_table", "scope") == "active" }

    visit current_url
    wait_for_table("users_table")
    assert_equal [ "Alice Smith", "Dave Active" ], names(2).sort
    assert_selector "nav[aria-label=Views] a[aria-current=true]", text: "Active"
  end

  test "switching tabs keeps the search; the counts follow it" do
    visit "/users"
    wait_for_table("users_table")
    fill_in "search", with: "jones"
    assert_selector "nav[aria-label=Views] a", text: /All users\s+1/
    assert_equal [ "Active 0", "Inactive 0", "Pending 1" ], %w[Active Inactive Pending].map { tab(_1).text.squish }

    tab("Pending").click
    assert_equal [ "Carol Jones" ], names(1)
    assert_equal "jones", find("input[name=search]").value

    tab("Active").click
    assert_selector "turbo-frame#users_table_content", text: "No rows match your filters"
    assert_selector "nav[aria-label=Views] a[aria-current=true]", text: "Active"
  end
end
