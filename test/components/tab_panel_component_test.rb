require "test_helper"

class TabPanelComponentTest < ViewComponent::TestCase
  context "The TabPanelComponent" do
    should "render tabs and panels" do
      render_inline(TabPanelComponent.new do |tabs|
        tabs.panel("First", active: true) { "First panel" }
        tabs.panel("Second") { "Second panel" }
      end)

      assert_css(".tab-panel-component")
      assert_css(".tab-list .tab", count: 2)
      assert_css(".tab-panels .tab-panel.active-tab", text: "First panel")
    end

    should "link each tab to its URL param and open the tab named by the param" do
      with_request_url "/settings" do
        render_inline(TabPanelComponent.new(param: :tab, active: "Second-Tab") do |tabs|
          tabs.panel("First", active: true) { "First panel" }
          tabs.panel("Second Tab") { "Second panel" }
        end)
      end

      assert_css(".tab-list a.tab[href='/settings?tab=first']", text: "First")
      assert_css(".tab-list a.tab.active-tab[href='/settings?tab=second-tab']", text: "Second Tab")
      assert_css(".tab-panels .tab-panel.active-tab", text: "Second panel")
    end

    should "open the default tab when the URL param does not name a tab" do
      with_request_url "/settings" do
        render_inline(TabPanelComponent.new(param: :tab, active: ["second-tab"]) do |tabs|
          tabs.panel("First", active: true) { "First panel" }
          tabs.panel("Second Tab") { "Second panel" }
        end)
      end

      assert_css(".tab-panels .tab-panel.active-tab", text: "First panel")
    end
  end
end
