require "test_helper"

class TableMarkupTest < ActionDispatch::IntegrationTest
  test "the table closes every element it opens, so the page around it keeps its structure" do
    get "/themes"
    doc = Nokogiri::HTML5(response.body)
    sections = doc.css("section[data-theme-demo]")

    assert_equal 4, sections.size
    assert_equal 1, sections.map(&:parent).uniq.size, "content after a table escaped its container"
    sections.each do |section|
      assert section.at_css("[data-controller~='infotable--table'] [role=dialog]"), "#{section['data-theme-demo']}: table or drawer outside its section"
    end
  end
end
