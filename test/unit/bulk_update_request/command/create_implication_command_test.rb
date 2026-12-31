require "test_helper"

class CreateImplicationCommandTest < ActiveSupport::TestCase
  setup do
    @admin = create(:admin_user)
    CurrentUser.user = @admin
  end

  teardown do
    CurrentUser.user = nil
  end

  context "the create implication command" do
    context "on creation" do
      should "succeed for an empty tag without a wiki" do
        @bur = create(:bulk_update_request, script: "imply a -> b")
        assert_equal(true, @bur.valid?)
      end

      should "not advance tag_implications_id_seq during validation" do
        create(:tag_implication, antecedent_name: "existing_a", consequent_name: "existing_b")
        create(:tag, name: "aaa", post_count: 0)
        create(:tag, name: "bbb", post_count: 0)
        create(:tag, name: "ccc", post_count: 0)
        seq_before = TagImplication.connection.select_value("SELECT last_value FROM tag_implications_id_seq")

        bur = build(:bulk_update_request, script: "imply aaa -> bbb\nimply bbb -> ccc")
        assert_equal(true, bur.valid?, bur.errors.full_messages.join(", "))
        assert_equal(seq_before, TagImplication.connection.select_value("SELECT last_value FROM tag_implications_id_seq"))
      end

      should "fail for a populated tag without a wiki" do
        create(:tag, name: "a", post_count: 10)
        create(:tag, name: "b", post_count: 100)

        assert_invalid_bur(
          script: "imply a -> b",
          errors: ["Can't create implication [[a]] -> [[b]] ([[a]] must have a wiki page; [[b]] must have a wiki page)"],
        )
      end

      should "fail for an implication that is redundant with an existing implication" do
        create(:tag_implication, antecedent_name: "a", consequent_name: "b")
        create(:tag_implication, antecedent_name: "b", consequent_name: "c")

        assert_invalid_bur(
          script: "imply a -> c",
          errors: ["Can't create implication [[a]] -> [[c]] (a already implies c through another implication)"],
        )
      end

      should "fail for an implication that is a duplicate of an existing implication" do
        create(:tag_implication, antecedent_name: "a", consequent_name: "b")

        assert_invalid_bur(
          script: "imply a -> b",
          errors: ["Can't create implication [[a]] -> [[b]] (Implication already exists)"],
        )
      end

      should "fail for an implication that is redundant with another implication in the same BUR" do
        create(:tag_implication, antecedent_name: "b", consequent_name: "c")

        assert_invalid_bur(
          script: "imply a -> b\nimply a -> c",
          errors: ["Can't create implication [[a]] -> [[c]] (a already implies c through another implication)"],
        )
      end

      should "fail if attempting to create a circular relation" do
        assert_invalid_bur(
          script: "imply a -> b\nimply b -> a\n",
          errors: ["Can't create implication [[b]] -> [[a]] (Tag implication can not create a circular relation with another tag implication)"],
        )
      end

      should "fail for an implication between tags of different categories" do
        create(:tag, name: "hatsune_miku", category: Tag.categories.character)
        create(:tag, name: "vocaloid", category: Tag.categories.copyright)
        create(:wiki_page, title: "hatsune_miku")
        create(:wiki_page, title: "vocaloid")

        assert_invalid_bur(
          script: "imply hatsune_miku -> vocaloid",
          errors: ["Can't create implication [[hatsune_miku]] -> [[vocaloid]] (Can't imply a character tag to a copyright tag)"],
        )
      end

      should "succeed for tags that changed category in the same BUR" do
        create(:tag, name: "voiceroid", category: Tag.categories.general)
        create(:tag, name: "vocaloid", category: Tag.categories.copyright)
        create(:wiki_page, title: "voiceroid")
        create(:wiki_page, title: "vocaloid")

        @bur = build(:bulk_update_request, script: "category voiceroid -> copyright\nimply voiceroid -> vocaloid")
        assert_equal(true, @bur.valid?)
      end

      should "fail for a non-artist tag implying an empty artist tag with an artist entry" do
        create(:tag, name: "hatsune_miku", category: Tag.categories.character, post_count: 1)
        create(:wiki_page, title: "hatsune_miku")
        create(:artist, name: "crypton")

        assert_invalid_bur(
          script: "imply hatsune_miku -> crypton",
          errors: ["Can't create implication [[hatsune_miku]] -> [[crypton]] (Can't imply a character tag to a artist tag)"],
        )
      end

      should "fail for implying an empty artist tag with an artist entry after the child is changed to a non-artist tag" do
        create(:tag, name: "aaa", category: Tag.categories.artist, post_count: 10)
        create(:wiki_page, title: "aaa")
        create(:artist, name: "crypton")

        assert_invalid_bur(
          script: "category aaa -> general\nimply aaa -> crypton",
          errors: ["Can't create implication [[aaa]] -> [[crypton]] (Can't imply a general tag to a artist tag)"],
        )
      end

      should "succeed for implying an empty tag of the same category with an old artist entry" do
        create(:tag, name: "aaa", post_count: 10)
        create(:wiki_page, title: "aaa")
        create(:tag, name: "bbb", post_count: 0)
        create(:artist, name: "bbb", is_deleted: true)

        @bur = build(:bulk_update_request, script: "imply aaa -> bbb")
        assert_equal(true, @bur.valid?)
      end

      should "succeed for implying an empty artist tag with an artist entry after the child is renamed from an artist tag" do
        create(:tag, name: "aaa", category: Tag.categories.artist)
        create(:artist, name: "crypton")

        @bur = build(:bulk_update_request, script: "rename aaa -> bbb\nimply bbb -> crypton")
        assert_equal(true, @bur.valid?)
      end

      should "fail for a child tag that is too small" do
        @t1 = create(:tag, name: "white_shirt", post_count: 9)
        create(:tag, name: "shirt", post_count: 1_000_000)
        create(:wiki_page, title: "white_shirt")
        create(:wiki_page, title: "shirt")

        assert_invalid_bur(
          script: "imply white_shirt -> shirt",
          errors: ["Can't create implication [[white_shirt]] -> [[shirt]] ([[white_shirt]] must have at least 10 posts)"],
        )

        @t1.update!(post_count: 99)
        assert_invalid_bur(
          script: "imply white_shirt -> shirt",
          errors: ["Can't create implication [[white_shirt]] -> [[shirt]] ([[white_shirt]] must have at least 100 posts)"],
        )
      end

      should "fail for a child tag that makes up more than 90% of the parent tag" do
        create_list(:post, 10, tag_string: "white_shirt shirt")
        create(:post, tag_string: "shirt")
        create(:wiki_page, title: "white_shirt")
        create(:wiki_page, title: "shirt")

        assert_invalid_bur(
          script: "imply white_shirt -> shirt",
          errors: ["Can't create implication [[white_shirt]] -> [[shirt]] ([[white_shirt]] can't make up more than 90% of [[shirt]])"],
        )
      end

      should "allow a child tag that makes up less than 90% of the parent tag" do
        create_list(:post, 10, tag_string: "white_shirt shirt")
        create_list(:post, 2, tag_string: "shirt")
        create(:wiki_page, title: "white_shirt")
        create(:wiki_page, title: "shirt")

        assert_equal(true, build(:bulk_update_request, script: "imply white_shirt -> shirt").valid?)
      end

      should "display the correct amount of required posts" do
        create(:tag, name: "speech_bubble_censor", post_count: 20)
        create(:wiki_page, title: "speech_bubble_censor")
        create(:tag, name: "speech_bubble", post_count: 202_174)
        create(:wiki_page, title: "speech_bubble")

        assert_invalid_bur(
          script: "imply speech_bubble_censor -> speech_bubble",
          errors: ["Can't create implication [[speech_bubble_censor]] -> [[speech_bubble]] ([[speech_bubble_censor]] must have at least 21 posts)"],
        )
      end

      should "fail if the antecedent name is invalid" do
        assert_invalid_bur(
          script: "imply tag_ -> tag",
          errors: ["Can't create implication [[tag_]] -> [[tag]] ('tag_' cannot end with an underscore)"],
        )
      end

      should "fail if the consequent name is invalid" do
        assert_invalid_bur(
          script: "imply tag -> tag_",
          errors: ["Can't create implication [[tag]] -> [[tag_]] ('tag_' cannot end with an underscore)"],
        )
      end
    end

    context "on approval" do
      should "create an implication" do
        create_bur!("create implication foo -> bar", @admin)

        @implication = TagImplication.find_by(antecedent_name: "foo", consequent_name: "bar")
        assert_equal(true, @implication.present?)
        assert_equal(true, @implication.active?)
      end

      should "assign the right category to a new umbrella tag" do
        create(:tag, name: "daniel_booru_(bald)", category: Tag.categories.character)
        create(:wiki_page, title: "daniel_booru_(bald)")
        create(:wiki_page, title: "daniel_booru")
        create_bur!("create implication daniel_booru_(bald) -> daniel_booru", @admin)

        @implication = TagImplication.find_by(antecedent_name: "daniel_booru_(bald)", consequent_name: "daniel_booru")
        assert_equal(true, @implication.present?)
        assert_equal(true, @implication.active?)
        assert_equal(Tag.categories.character, Tag.find_by_name("daniel_booru").category)
      end

      should "let later lines remove and reverse a new implication" do
        create_bur!("imply aaa -> bbb\nremove implication aaa -> bbb\nimply bbb -> aaa", @admin)

        assert_equal([%w[bbb aaa]], TagImplication.active.pluck(:antecedent_name, :consequent_name))
      end
    end
  end
end
