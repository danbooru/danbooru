require "test_helper"

class TimeSeriesComponentTest < ViewComponent::TestCase
  context "The TimeSeriesComponent" do
    should "render tabular results by default" do
      TimeSeriesComponent.any_instance.stubs(:current_page_path).returns("/reports")
      TimeSeriesComponent.any_instance.stubs(:search_params).returns({})

      dataframe = Danbooru::DataFrame.new([
        { date: Date.new(2024, 1, 1), posts: 5 },
      ])

      render_inline(TimeSeriesComponent.new(dataframe, x_axis: "date"))

      assert_css("table.striped")
      assert_css("th", text: "Date")
      assert_css("td", text: "5")
    end

    should "say when there are no results" do
      TimeSeriesComponent.any_instance.stubs(:current_page_path).returns("/reports")
      TimeSeriesComponent.any_instance.stubs(:search_params).returns({})

      render_inline(TimeSeriesComponent.new(Danbooru::DataFrame.new([]), x_axis: "date", mode: :chart))

      assert_text("No results found.")
      assert_no_css(".line-chart")
    end

    should "render a stacked area chart for date x-axis" do
      TimeSeriesComponent.any_instance.stubs(:current_page_path).returns("/reports")
      TimeSeriesComponent.any_instance.stubs(:search_params).returns({})

      dataframe = Danbooru::DataFrame.new([
        { date: Date.new(2024, 1, 1), posts: 5, comments: 2 },
        { date: Date.new(2024, 1, 2), posts: 7, comments: 3 },
      ])

      render_inline(TimeSeriesComponent.new(dataframe, x_axis: "date", mode: :chart))

      assert_css(".line-chart")
      assert_css("a", text: "Table")
      assert_equal(["line", "line"], JSON.parse(page.find(".line-chart")["data-options"])["series"].pluck("type"))
    end

    should "render a horizontal bar chart for non-date x-axis" do
      TimeSeriesComponent.any_instance.stubs(:current_page_path).returns("/reports")
      TimeSeriesComponent.any_instance.stubs(:search_params).returns({})

      dataframe = Danbooru::DataFrame.new([
        { tag: "blue_hair", posts: 5, comments: 2 },
        { tag: "red_hair", posts: 7, comments: 3 },
      ])

      render_inline(TimeSeriesComponent.new(dataframe, x_axis: "tag", mode: :chart))

      assert_css(".line-chart")
      assert_css("a", text: "Table")
      assert_equal(["bar", "bar"], JSON.parse(page.find(".line-chart")["data-options"])["series"].pluck("type"))
      assert_equal(["posts", "comments"], JSON.parse(page.find(".line-chart")["data-options"])["series"].pluck("name"))
      assert_match(/max\(90vh, 60px\)/, page.find(".line-chart")["style"])
    end
  end
end
