require "test_helper"

class TagEditorComponentTest < ViewComponent::TestCase
  context "The TagEditorComponent" do
    should "render the tag box with its tags" do
      vc_test_view_context.simple_form_for(build(:post), url: "/posts") do |form|
        render_inline(TagEditorComponent.new(form: form, value: "1girl solo", input_html: { "data-shortcut": "e" }))

        assert_css(".tag-editor label[for='post_tag_string']", text: "Tags")
        assert_css(".tag-editor textarea[name='post[tag_string]'][data-autocomplete='tag-edit'][data-shortcut='e']")
        assert_field "post[tag_string]", type: :textarea, with: "1girl solo"
      end
    end

    should "render an empty tag box" do
      vc_test_view_context.simple_form_for(:post, url: "/posts") do |form|
        render_inline(TagEditorComponent.new(form: form))

        assert_field "post[tag_string]", type: :textarea, with: ""
      end
    end

    should "render the header next to the label" do
      vc_test_view_context.simple_form_for(build(:post), url: "/posts") do |form|
        render_inline(TagEditorComponent.new(form: form)) { |editor| editor.with_header { "<a id='open-edit-dialog'></a>".html_safe } }

        assert_css(".tag-editor label + #open-edit-dialog")
      end
    end
  end
end
