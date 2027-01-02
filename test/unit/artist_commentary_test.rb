require "test_helper"

class ArtistCommentaryTest < ActiveSupport::TestCase
  context "An artist commentary" do
    context "when searched" do
      setup do
        @post1 = create(:post, tag_string: "artcomm1")
        @post2 = create(:post, tag_string: "artcomm2")
        @artcomm1 = create(:artist_commentary, post_id: @post1.id, original_title: "foo", translated_title: "bar")
        @artcomm2 = create(:artist_commentary, post_id: @post2.id, original_title: "", original_description: "", translated_title: "", translated_description: "")
      end

      should "find the correct match" do
        assert_search_equals(@artcomm1, post_id: @post1.id.to_s)
        assert_search_equals(@artcomm1, text_matches: "foo")
        assert_search_equals(@artcomm1, text_matches: "f*")
        assert_search_equals(@artcomm1, post_tags_match: "artcomm1")

        assert_search_equals(@artcomm1, original_present: "yes")
        assert_search_equals(@artcomm2, original_present: "no")

        assert_search_equals(@artcomm1, translated_present: "yes")
        assert_search_equals(@artcomm2, translated_present: "no")
      end
    end

    context "when searched by its state" do
      setup do
        @translated = create(:artist_commentary)
        @untranslated = create(:artist_commentary, translated_title: "", translated_description: "")
        @deleted = create(:artist_commentary, original_title: "", original_description: "", translated_title: "", translated_description: "")
      end

      should "find deleted commentaries" do
        assert_search_equals([@deleted], is_deleted: "true")
        assert_search_equals([@untranslated, @translated], is_deleted: "false")
      end

      should "find translated and untranslated commentaries" do
        assert_search_equals([@translated], translated_present: "true")
        assert_search_equals([@untranslated], original_present: "true", translated_present: "false")
      end

      should "sort by the given order" do
        @translated.update_columns(updated_at: 1.hour.from_now) # rubocop:disable Rails/SkipsModelValidations

        assert_search_equals([@translated, @untranslated, @deleted], order: "id_asc")
        assert_search_equals([@deleted, @untranslated, @translated], order: "post_id")
        assert_search_equals([@translated, @untranslated, @deleted], order: "post_id_asc")
        assert_search_equals([@translated, @deleted, @untranslated], order: "updated_at")
        assert_search_equals([@untranslated, @deleted, @translated], order: "updated_at_asc")
      end
    end

    context "#current_commentary_tag" do
      should "return the commentary tag on the post" do
        post = create(:post, tag_string: "commentary_request touhou")

        assert_equal("commentary_request", build(:artist_commentary, post: post).current_commentary_tag)
      end

      should "prefer untranslatable_commentary when the post is also tagged commentary" do
        post = create(:post, tag_string: "commentary untranslatable_commentary")

        assert_equal("untranslatable_commentary", build(:artist_commentary, post: post).current_commentary_tag)
      end

      should "return none when the post doesn't have a commentary tag" do
        assert_equal("none", build(:artist_commentary, post: create(:post, tag_string: "touhou")).current_commentary_tag)
      end
    end

    context "during validation" do
      should allow_values(nil, "none", *ArtistCommentary::COMMENTARY_TAGS).for(:commentary_tag)
      should_not allow_values("", "foo", false).for(:commentary_tag).with_message("must be commentary, check_commentary, partial_commentary, commentary_request, untranslatable_commentary, or none")
    end

    context "when created" do
      should "create a new version" do
        @artcomm = create(:artist_commentary, original_title: "foo")

        assert_equal(1, @artcomm.versions.size)
        assert_equal("foo", @artcomm.versions.last.original_title)
      end
    end

    context "when updated" do
      setup do
        @user = create(:user)
        @artcomm = as(@user) { create(:artist_commentary).reload }
      end

      should "add tags if requested" do
        as(@user) { @artcomm.update(translated_title: "bar", commentary_tag: "commentary") }
        assert_equal(true, @artcomm.post.reload.has_tag?("commentary"))

        as(@user) { @artcomm.update(commentary_tag: "partial_commentary") }
        assert_equal(false, @artcomm.post.reload.has_tag?("commentary"))
        assert_equal(true, @artcomm.post.has_tag?("partial_commentary"))
      end

      should "remove tags if requested" do
        @artcomm.post.update!(tag_string: "partial_commentary commentary")
        as(@user) { @artcomm.update!(commentary_tag: "none") }

        assert_not(@artcomm.post.reload.has_tag?("commentary"))
        assert_not(@artcomm.post.has_tag?("partial_commentary"))
      end

      should "remove the other commentary tags when the selected tag is already on the post" do
        @artcomm.post.update!(tag_string: "check_commentary commentary")
        as(@user) { @artcomm.update!(commentary_tag: "commentary") }

        assert_equal(true, @artcomm.post.reload.has_tag?("commentary"))
        assert_equal(false, @artcomm.post.has_tag?("check_commentary"))
      end

      should "not create new version if nothing changed" do
        as(@user) { @artcomm.save }
        assert_equal(1, @artcomm.versions.size)
      end

      should "create a new version if outside merge window" do
        travel(2.hours) do
          as(@user) { @artcomm.update!(original_title: "bar") }

          assert_equal(2, @artcomm.reload.versions.size)
          assert_equal("bar", @artcomm.versions.last.original_title)
        end
      end

      should "merge with the previous version if inside merge window" do
        as(@user) { @artcomm.update!(original_title: "bar") }

        assert_equal(1, @artcomm.reload.versions.size)
        assert_equal("bar", @artcomm.versions.last.original_title)
      end

      should "create a new version if another user makes an edit inside the merge window" do
        other_user = create(:user)
        as(other_user) { @artcomm.update!(original_title: "bar") }

        assert_equal([@user, other_user], @artcomm.reload.versions.order(:id).map(&:updater))
        assert_equal("bar", @artcomm.versions.last.original_title)
      end

      context "during normalization" do
        subject { build(:artist_commentary) }

        # \u00A0 - nonbreaking space.
        should normalize_attribute(:original_title).from("  foo\u00A0\t\n").to("foo")
        should normalize_attribute(:original_description).from("  foo\u00A0\t\n").to("foo")
        should normalize_attribute(:translated_title).from("  foo\u00A0\t\n").to("foo")
        should normalize_attribute(:translated_description).from("  foo\u00A0\t\n").to("foo")

        should normalize_attribute(:original_description).from(" ").to("")
        should normalize_attribute(:original_title).from(nil).to("")
        should normalize_attribute(:original_description).from(nil).to("")
        should normalize_attribute(:translated_title).from(nil).to("")
        should normalize_attribute(:translated_description).from(nil).to("")
        should normalize_attribute(:original_description).from("  \u200B  ").to("")
        should normalize_attribute(:original_description).from(" foo ").to("foo")
        should normalize_attribute(:original_description).from("foo\tbar").to("foo bar")
        should normalize_attribute(:original_description).from("foo\nbar").to("foo\r\nbar")
        should normalize_attribute(:original_description).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))
      end
    end

    context "during validation" do
      subject { create(:artist_commentary) }

      should validate_uniqueness_of(:post_id)
      should validate_length_of(:original_title).is_at_most(600)
      should validate_length_of(:translated_title).is_at_most(300)
      should validate_length_of(:original_description).is_at_most(55_000)
      should validate_length_of(:translated_description).is_at_most(55_000)
    end
  end
end
