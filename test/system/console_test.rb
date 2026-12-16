require "application_system_test_case"

class ConsoleTest < ApplicationSystemTestCase
  setup do
    create_users
    @messages = messages = []
    page.driver.browser.page.command("Log.enable")
    page.driver.browser.page.on("Runtime.consoleAPICalled") do |params|
      messages << params["args"].first&.dig("value") if %w[warning error].include?(params["type"])
    end
    page.driver.browser.page.on("Log.entryAdded") { |params| messages << params.dig("entry", "text") }
  end

  test "a plain table logs no warnings while it loads, changes and has no rows" do
    visit "/users"
    wait_for_table("users_table")
    find("turbo-frame#users_table_content th a", text: "Name", exact_text: true).click
    assert_selector "th a[aria-sort='ascending']"

    fill_in "search", with: "nobody has this name"
    assert_selector "turbo-frame#users_table_content [data-empty-clear-filters]"
    find("button[data-action*='infotable--drawer#open']").click
    assert_selector "[data-infotable--drawer-target='drawer']:not([aria-hidden])"

    assert_empty @messages
  end
end
