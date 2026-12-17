# frozen_string_literal: true

class TabPanelComponent < ApplicationComponent
  Panel = Data.define(:name, :id, :slug, :index, :url, :active, :classes)
  MenuItem = Data.define(:id, :classes, :content, :active)
  Spacer = Data.define(:active)

  attr_reader :tabs, :classes, :tab_list_classes, :index, :html, :param, :active

  renders_many :panels

  # @param param [Symbol, nil] The URL param to keep the active tab in, so that tabs can be linked to (e.g. /settings?tab=advanced).
  # @param active [String, nil] The value of the URL param. Falls back to the default tab if it doesn't match a tab.
  def initialize(classes: "horizontal-tab-panel", tab_list_classes: nil, html: {}, param: nil, active: nil)
    @tabs = []
    @classes = classes
    @tab_list_classes = tab_list_classes
    @index = 0
    @html = html
    @param = param
    @active = active
    yield self
  end

  def panel(name, id: "#{name.parameterize}-tab", index: @index, url: "#", active: false, classes: nil, &block)
    tabs << Panel.new(name:, id:, slug: name.parameterize, index:, url:, active:, classes:)
    with_panel(&block)
    @index += 1
  end

  def menu_item(id: nil, classes: nil, &block)
    tabs << MenuItem.new(id:, classes:, active: false, content: block)
  end

  def spacer
    tabs << Spacer.new(active: false)
  end

  def default_tab
    @default_tab ||= param_tab || tabs.find(&:active)
  end

  # @return [Panel, nil] The tab named by the URL param, if there is one.
  def param_tab
    return nil unless param.present? && active.is_a?(String)

    tabs.grep(Panel).find do |tab|
      tab.slug == active.downcase
    end
  end

  def tab_url(tab)
    if param.present?
      current_path_with(param => tab.slug)
    else
      tab.url
    end
  end
end
