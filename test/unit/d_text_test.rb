require "test_helper"

class DTextTest < ActiveSupport::TestCase
  def assert_excerpt(expected, dtext, **options)
    assert_equal(expected, DText.new(dtext).excerpt(**options))
  end

  def assert_line_count(expected, dtext)
    assert_equal(false, DText.new(dtext).more_lines_than?(expected))
    assert_equal(true, DText.new(dtext).more_lines_than?(expected - 1)) if expected > 0
  end

  def assert_rewrite_wiki_links(expected, dtext, old, new)
    assert_equal(expected, DText.new(dtext).rewrite_wiki_links(old, new).to_s)
  end

  def format_text(dtext, **options)
    DText.new(dtext, **options).format_text
  end

  def assert_parse(expected, dtext, **options)
    assert_equal(expected, format_text(dtext, **options))
  end

  context "DText" do
    context "#initialize" do
      should "raise an error if the input is longer than max_length" do
        assert_raises(DText::Error) { DText.new("abcd", max_length: 3) }
        assert_nothing_raised { DText.new("abc", max_length: 3) }
        assert_nothing_raised { DText.new("a" * 1_000_000) }
      end
    end

    context ".parse_html" do
      should "parse the most deeply nested HTML that DText can produce" do
        assert_nothing_raised { format_text("#{"[expand]" * 200}\n#{"*" * 200} a") }
        assert_nothing_raised { DText.new("#{"[quote]" * 200}\n#{"*" * 200} #{"[b]" * 200}a").excerpt }
        assert_nothing_raised { format_text(%{#{"[expand]" * 200}\n#{"*" * 200} "#{"[b]" * 200}a":[http://example.com]}) }
      end

      should "raise an error for HTML nested more deeply than DText can produce" do
        error = assert_raises(DText::Error) { DText.parse_html("<div>" * 1_000) }
        assert_equal("HTML is nested too deeply", error.message)
      end

      should "raise an error for HTML with too many attributes on one element" do
        html = "<p #{(1..401).map { |n| "a#{n}" }.join(" ")}>x</p>"

        error = assert_raises(DText::Error) { DText.parse_html(html) }
        assert_equal("HTML element has too many attributes", error.message)
        assert_equal("", DText.from_html(html))
      end

      should "not raise an error when formatting DText that produces HTML nested too deeply" do
        dtext = DText.new("x")
        dtext.stubs(:to_html).returns("<div>" * 1_000)

        assert_equal("", dtext.format_text)
      end
    end

    context "#more_lines_than?" do
      should "count the number of visible lines" do
        assert_line_count(0, "")
        assert_line_count(1, "a")
        assert_line_count(2, "a\nb")
        assert_line_count(3, "a\r\n\r\nb\r\nc")
        assert_line_count(3, "h1. title\n\n* a\n* b")
        assert_line_count(3, "[quote]a\n\n[quote]b\nc[/quote][/quote]")
        assert_line_count(2, "[spoiler]a\n\nb[/spoiler]")
        assert_line_count(3, "a\n\n[hr]\n\nb")
        assert_line_count(3, "[code]a\nb\nc[/code]")
        assert_line_count(1, "[code][/code]")
      end

      should "count the tallest cell in each table row" do
        assert_line_count(3, "[table][thead][tr][th]a[/th][th]b[/th][/tr][/thead][tbody][tr][td]a\nb[/td][td]c[/td][/tr][/tbody][/table]")
        assert_line_count(2, "[table][tr][td][/td][/tr][tr][td]a[/td][/tr][/table]")
      end

      should "count the lines inside [expand] blocks" do
        assert_line_count(3, "[expand]a\n\nb[/expand]")
        assert_line_count(5, "a\n\n[expand=title][code]a\nb\nc[/code][/expand]")
      end
    end

    context "#excerpt" do
      should "strip dtext markup from the input" do
        assert_excerpt("x", "[b]x[/b]")
        assert_excerpt("x", "[i]x[/i]")
        assert_excerpt("x", "[tn]x[/tn]")
        assert_excerpt("x", "[spoilers]x[/spoilers]")

        assert_excerpt("post #123", "post #123")
        assert_excerpt("pixiv #123", "pixiv #123")

        assert_excerpt("bkub", "{{bkub}}")
        assert_excerpt("bkub", "[[bkub]]")
        assert_excerpt("Bkub", "[[bkub|Bkub]]")

        assert_excerpt("http://www.example.com", "http://www.example.com")
        assert_excerpt("http://www.example.com", "<http://www.example.com>")
        assert_excerpt("x", '"x":/posts')
        assert_excerpt("x", '"x":[/posts]')

        assert_excerpt("@bkub", "@bkub")
        assert_excerpt("@bkub", "<@bkub>")

        assert_excerpt("x", "h1. x")
        assert_excerpt("x", "h2. [i]x[/i]")

        assert_excerpt("* one", "* [b]one[/b]\n* [[two]]")
        assert_excerpt("okay", "[expand][u]okay[/u][/expand]")
        assert_excerpt("> chen said:", "[quote]chen said:\n\nhonk honk[/quote]")
        assert_excerpt("> > c", "[quote][quote]c[/quote][/quote]")
      end

      should "return only the first line" do
        assert_excerpt("one two three", "one [b]two[/b] three\nfour\n\nfive six")
      end

      should "return the first N lines if the lines argument is given" do
        assert_excerpt("a\nb", "a\nb\nc\nd", lines: 2)
        assert_excerpt("a\n\nb", "a\n\nb\n\nc\n\nd", lines: 3)
        assert_excerpt("> a\n> \n> b", "[quote]a\n\nb\n\nc[/quote]", lines: 3)
        assert_excerpt("* one\n* two", "* one\n* two\n* three", lines: 2)
        assert_excerpt("a", "a", lines: 5)
      end

      should "truncate the output to the given length" do
        assert_excerpt("alpha beta gamma ...", "alpha beta gamma delta epsilon zeta", length: 20)
        assert_excerpt("alpha beta gamma...", "alpha beta gamma delta epsilon zeta", length: 20, separator: /[[:space:]]/)
      end

      should "not duplicate text from nested [expand] tags" do
        assert_excerpt("x", "[expand][expand][expand]x[/expand][/expand][/expand]")

        dtext = "#{"[expand]" * 9}x#{"[/expand]" * 9}"
        assert_excerpt("x", dtext)
      end

      should "return an empty string if the nesting is too deep" do
        dtext = "#{"[expand]" * 50}x#{"[/expand]" * 50}"
        assert_excerpt("", dtext)
      end

      should "skip embedded tag requests" do
        bur = create(:bulk_update_request, script: "create alias foo -> bar")

        assert_excerpt("They're the same thing.", "[bur:#{bur.id}]\n\nThey're the same thing.")
        assert_excerpt("", "[bur:#{bur.id}]")
      end

      should "leave emoji as plain text codes" do
        assert_excerpt(":smile: hi", ":smile: hi")
        assert_excerpt(":smile:", ":smile:")
        assert_excerpt("hi :smile:", "hi :SMILE:")
        assert_excerpt(":smile:", ":smile:\n\nhi")
        assert_excerpt("hi\n\n:smile:\n\nyo", "hi\n\n:smile:\n\nyo", lines: 5)
        assert_excerpt(":smile:...", ":smile: :smile: :smile:", length: 12, separator: /[[:space:]]/)
      end

      should "return an empty string for nil or for HTML that is nested too deeply" do
        assert_excerpt("", nil)

        dtext = DText.new("x")
        dtext.stubs(:to_html).returns("<div>" * 1_000)
        assert_equal("", dtext.excerpt)
      end
    end

    context ".preprocess" do
      should "index the referenced records by name or id" do
        tag = create(:tag, name: "bkub", category: Tag.categories.artist)
        wiki_page = create(:wiki_page, title: "bkub")
        artist = create(:artist, name: "bkub")
        post = create(:post)
        media_asset = create(:media_asset)
        tag_alias = create(:tag_alias)
        tag_implication = create(:tag_implication)
        bur = create(:bulk_update_request)

        references = DText.preprocess(["[[bkub]]\n\n!post ##{post.id}", "!asset ##{media_asset.id}\n\n[ta:#{tag_alias.id}]", "[ti:#{tag_implication.id}]\n\n[bur:#{bur.id}]"])

        assert_equal({ "bkub" => tag }, references[:tags].slice("bkub"))
        assert_equal({ "bkub" => wiki_page }, references[:wiki_pages].slice("bkub"))
        assert_equal({ "bkub" => artist }, references[:artists])
        assert_equal({ post.id => post }, references[:posts])
        assert_equal({ media_asset.id => media_asset }, references[:media_assets])
        assert_equal({ tag_alias.id => tag_alias }, references[:tag_aliases])
        assert_equal({ tag_implication.id => tag_implication }, references[:tag_implications])
        assert_equal({ bur.id => bur }, references[:bulk_update_requests])
      end

      should "limit the number of tag request embeds loaded per message" do
        burs = create_list(:bulk_update_request, DText::MAX_TAG_REQUEST_EMBEDS + 2)
        message = burs.map { |bur| "[bur:#{bur.id}]" }.join("\n")

        references = DText.preprocess([message])
        assert_equal(burs.first(DText::MAX_TAG_REQUEST_EMBEDS).map(&:id).sort, references[:bulk_update_requests].keys.sort)

        # The limit is shared across [ta:], [ti:], and [bur:] embeds in a message.
        tas = create_list(:tag_alias, DText::MAX_TAG_REQUEST_EMBEDS)
        mixed_message = (tas.map { |ta| "[ta:#{ta.id}]" } + ["[bur:#{burs.first.id}]"]).join("\n")
        mixed_references = DText.preprocess([mixed_message])
        assert_equal(tas.map(&:id).sort, mixed_references[:tag_aliases].keys.sort)
        assert_empty(mixed_references[:bulk_update_requests])

        # Each message gets its own limit, so embeds across separate messages are all loaded.
        batch_references = DText.preprocess(burs.map { |bur| "[bur:#{bur.id}]" })
        assert_equal(burs.map(&:id).sort, batch_references[:bulk_update_requests].keys.sort)
      end
    end

    context "#embedded_bur_ids" do
      should "return all embedded BUR IDs without truncating" do
        ids = (1..(DText::MAX_TAG_REQUEST_EMBEDS + 5)).to_a
        message = ids.map { |id| "[bur:#{id}]" }.join("\n")

        assert_equal(ids, DText.new(message).embedded_bur_ids)
      end
    end

    context "#format_text" do
      should "render each message correctly when given references shared between messages" do
        create(:tag, name: "bkub", category: Tag.categories.artist)
        create(:artist, name: "bkub")
        create(:tag, name: "cat", post_count: 42)
        create(:wiki_page, title: "cat")
        post = create(:post)
        media_asset = create(:media_asset)
        tag_alias = create(:tag_alias)

        messages = ["[[bkub]]", "[[cat]] [[no tag]]", "!post ##{post.id}", "!asset ##{media_asset.id}", "[ta:#{tag_alias.id}]"]
        references = DText.preprocess(messages)
        html = messages.map { |message| DText.new(message, media_embeds: true).format_text(references:) }

        assert_equal(messages.map { |message| format_text(message, media_embeds: true) }, html)
        assert_match(%r{href="/artists/show_or_new\?name=bkub"}, html[0])
        assert_match(/tag-type-0.*dtext-wiki-does-not-exist/, html[1])
        assert_match(/<img src=/, html[2])
        assert_match(/<img src=/, html[3])
        assert_match(/alias ##{tag_alias.id}/, html[4])
      end

      should "not embed the old asset of a replacement on a post the user can't see" do
        replacement = create(:post_replacement)
        replacement.post.update!(is_banned: true)
        old_asset = replacement.old_media_asset
        assert_nil(old_asset.post)

        assert_no_match(/<img src=/, format_text("!asset ##{old_asset.id}", media_embeds: true))
        assert_match(/<img src=/, DText.new("!asset ##{old_asset.id}", media_embeds: true).format_text(current_user: create(:approver)))
      end

      should "embed images, videos, and ugoiras" do
        image = create(:media_asset, file_ext: "jpg")
        video = create(:media_asset, file_ext: "mp4")
        ugoira = create(:media_asset, file_ext: "zip", duration: 2)

        html = Nokogiri::HTML5.fragment(format_text("!asset ##{image.id}: [b]caption[/b]", media_embeds: true))
        assert_equal("/media_assets/#{image.id}", html.at(".media-embed-image a")["href"])
        assert_equal("/danbooru/media_assets/#{image.id}", Nokogiri::HTML5.fragment(format_text("!asset ##{image.id}", media_embeds: true, base_url: "/danbooru")).at(".media-embed-image a")["href"])
        assert_equal(image.variant(:"720x720").file_url, html.at(".media-embed-image img")["src"])
        assert_equal("<strong>caption</strong>", html.at(".media-embed-caption").inner_html.strip)

        html = Nokogiri::HTML5.fragment(format_text("!asset ##{video.id}", media_embeds: true))
        assert_equal(video.variant(:original).file_url, html.at(".media-embed-image video")["src"])
        assert_nil(html.at(".media-embed-caption"))

        html = Nokogiri::HTML5.fragment(format_text("!asset ##{ugoira.id}", media_embeds: true))
        assert_equal(ugoira.variant(:sample).file_url, html.at(".media-embed-image video")["src"])
      end

      should "show a placeholder for embeds that are missing, deleted, or not images or videos" do
        deleted = create(:media_asset, status: "deleted")
        flash = create(:media_asset, file_ext: "swf")

        html = Nokogiri::HTML5.fragment(format_text("!asset #0\n\n!asset ##{deleted.id}\n\n!asset ##{flash.id}\n\n!post #0: my caption", media_embeds: true))

        assert_nil(html.at("img, video"))
        assert_equal(["This asset is unavailable.", "This asset is unavailable.", "This asset is unavailable.", "my caption"], html.css(".media-embed-caption").map { |caption| caption.text.strip })
      end

      should "add tag types to wiki links" do
        create(:tag, name: "bkub", category: Tag.categories.artist, post_count: 42)
        assert_match(/tag-type-#{Tag.categories.artist}/, format_text("[[bkub]]"))
        assert_match(/tag-type-#{Tag.categories.artist}/, DText.format_inline("[[bkub]]"))
      end

      should "find mentions, external links, and emoji in inline DText" do
        dtext = DText.new("@bob https://a.test :smile:", inline: true)
        assert_equal(["bob"], dtext.mentions)
        assert_equal(["https://a.test"], dtext.external_links)
        assert_equal(["smile"], dtext.emoji_names)
      end

      should "parse wiki links correctly when using an absolute base_url" do
        create(:tag, name: "bkub", category: Tag.categories.artist, post_count: 42)
        assert_match(/tag-type-#{Tag.categories.artist}/, format_text("[[bkub]]", base_url: "http://www.example.com"))
      end

      should "parse wiki links correctly when using an absolute base_url with a subdirectory" do
        create(:tag, name: "bkub", category: Tag.categories.artist, post_count: 42)
        assert_match(/tag-type-#{Tag.categories.artist}/, format_text("[[bkub]]", base_url: "http://www.example.com/danbooru"))
      end

      should "parse wiki links correctly when using a relative base_url" do
        create(:tag, name: "bkub", category: Tag.categories.artist, post_count: 42)
        assert_match(/tag-type-#{Tag.categories.artist}/, format_text("[[bkub]]", base_url: "/danbooru"))
      end

      should "colorize direct links to wiki pages like wiki links" do
        Danbooru.config.stubs(:canonical_url).returns("https://danbooru.donmai.us")
        create(:tag, name: "cat_(animal)", category: Tag.categories.copyright, post_count: 42)
        create(:wiki_page, title: "cat_(animal)")

        html = format_text("[[cat (animal)]]")
        assert_match(/tag-type-#{Tag.categories.copyright}/, html)
        assert_no_match(/does-not-exist/, html)
        assert_equal(html.sub("cat (animal)", "cat_(animal)"), format_text("https://danbooru.donmai.us/wiki_pages/cat_%28animal%29"))
      end

      should "convert direct links to short links" do
        assert_equal('<p><a class="dtext-link dtext-id-link dtext-post-id-link" href="/posts/1234">post #1234</a></p>', format_text("https://danbooru.donmai.us/posts/1234", domain: "danbooru.donmai.us"))
        assert_equal('<p><a class="dtext-link dtext-id-link dtext-post-id-link" href="/posts/1234">post #1234</a></p>', format_text("https://danbooru.donmai.us/posts/1234", domain: "danbooru.donmai.us", alternate_domains: ["betabooru.donmai.us"]))
        assert_equal('<p><a class="dtext-link dtext-id-link dtext-post-id-link" href="/posts/1234">post #1234</a></p>', format_text("https://danbooru.donmai.us/posts/1234", domain: "betabooru.donmai.us", alternate_domains: ["danbooru.donmai.us"]))

        assert_equal('<p><a rel="external nofollow noreferrer" class="dtext-link dtext-external-link" href="https://danbooru.donmai.us/posts/1234">https://danbooru.donmai.us/posts/1234</a></p>', format_text("https://danbooru.donmai.us/posts/1234", domain: "betabooru.donmai.us"))
      end

      should "parse emojis" do
        emoji_map = { "smile" => "😀", "sob" => "😭" }
        emoji_list = emoji_map.keys

        assert_parse('<p><emoji data-name="smile" data-mode="inline" title=":smile:">😀</emoji> <emoji data-name="sob" data-mode="inline" title=":sob:">😭</emoji></p>', ":smile: :sob:", emoji_list:, emoji_map:)
      end

      should "mark links to nonexistent tags or wikis" do
        create(:tag, name: "no_wiki", post_count: 42)
        create(:tag, name: "empty_tag", post_count: 0)

        assert_match(/dtext-wiki-does-not-exist/, format_text("[[no wiki]]"))
        assert_match(/dtext-tag-does-not-exist/, format_text("[[no tag]]"))
        assert_match(/dtext-tag-empty/, format_text("[[empty tag]]"))
      end

      should "title links to wikis of empty tags as having no posts" do
        create(:tag, name: "empty_tag", post_count: 0)
        create(:wiki_page, title: "empty_tag")

        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-0 dtext-tag-empty" href="/wiki_pages/empty_tag" title="This tag has no posts">empty tag</a></p>', format_text("[[empty tag]]"))
      end

      should "mark links to wikis without a tag as missing a tag, without a title" do
        create(:wiki_page, title: "tagless_wiki")
        create(:wiki_page, title: "help:tagless")

        assert_equal('<p><a class="dtext-link dtext-wiki-link dtext-tag-does-not-exist" href="/wiki_pages/tagless_wiki">tagless wiki</a></p>', format_text("[[tagless wiki]]"))
        assert_equal('<p><a class="dtext-link dtext-wiki-link" href="/wiki_pages/help%3Atagless">help:tagless</a></p>', format_text("[[help:tagless]]"))
      end

      should "mark links to deleted wikis as deleted" do
        create(:wiki_page, title: "deleted_wiki", is_deleted: true)
        create(:tag, name: "deleted_tagged_wiki", post_count: 1)
        create(:wiki_page, title: "deleted_tagged_wiki", is_deleted: true)

        assert_equal('<p><a class="dtext-link dtext-wiki-link dtext-wiki-does-not-exist dtext-tag-does-not-exist" href="/wiki_pages/deleted_wiki" title="This wiki page has been deleted">deleted wiki</a></p>', format_text("[[deleted wiki]]"))
        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-0 dtext-wiki-does-not-exist" href="/wiki_pages/deleted_tagged_wiki" title="This wiki page has been deleted">deleted tagged wiki</a></p>', format_text("[[deleted tagged wiki]]"))
      end

      should "say a missing wiki page doesn't exist, even if it doesn't have a tag" do
        create(:tag, name: "empty_tag", post_count: 0)

        assert_equal('<p><a class="dtext-link dtext-wiki-link dtext-wiki-does-not-exist dtext-tag-does-not-exist" href="/wiki_pages/no_tag" title="This wiki page does not exist">no tag</a></p>', format_text("[[no tag]]"))
        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-0 dtext-wiki-does-not-exist dtext-tag-empty" href="/wiki_pages/empty_tag" title="This wiki page does not exist">empty tag</a></p>', format_text("[[empty tag]]"))
      end

      should "show the URL of wiki links with invisible text" do
        assert_equal("/wiki_pages/_", DText.parse_html(format_text("https://danbooru.donmai.us/wiki_pages/%20", domain: "danbooru.donmai.us")).text)
        assert_equal("/wiki_pages/%E3%80%80", DText.parse_html(format_text("https://danbooru.donmai.us/wiki_pages/%E3%80%80", domain: "danbooru.donmai.us")).text)
        assert_equal("/wiki_pages/%E2%80%8B", DText.parse_html(format_text("https://danbooru.donmai.us/wiki_pages/%E2%80%8B", domain: "danbooru.donmai.us")).text)
        assert_equal("/wiki_pages/touhou", DText.parse_html(format_text("[[touhou|\u200B]]")).text)
      end

      should "not mark links to a section of an existing wiki page as broken" do
        create(:tag, name: "foo_bar", post_count: 1)
        create(:wiki_page, title: "foo_bar")

        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-0" href="/wiki_pages/foo_bar#dtext-see-also">Foo bar</a></p>', format_text("[[Foo bar#See also]]"))
      end

      should "keep the section in links to artist tags" do
        create(:artist_tag, name: "bkub", post_count: 1)
        create(:artist, name: "bkub")

        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-1" href="/artists/show_or_new?name=bkub#dtext-history">bkub</a></p>', format_text("[[bkub#History]]"))
      end

      should "mark links to deleted artists as deleted" do
        create(:artist_tag, name: "deleted_artist", post_count: 1)
        create(:artist, name: "deleted_artist", is_deleted: true)

        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-1 dtext-artist-does-not-exist" href="/artists/show_or_new?name=deleted_artist" title="This artist page has been deleted">deleted artist</a></p>', format_text("[[deleted artist]]"))
      end

      should "parse [ta:<id>], [ti:<id>], [bur:<id>] pseudo tags" do
        @bur = create(:bulk_update_request, approver: create(:admin_user))
        @ti = create(:tag_implication)
        @ta = create(:tag_alias)

        @bur.update!(status: "pending")
        assert_match(/BUR ##{@bur.id}.* is pending approval\./, format_text("[bur:#{@bur.id}]"))
        @bur.update!(status: "processing")
        assert_match(/BUR ##{@bur.id}.* is being processed\./, format_text("[bur:#{@bur.id}]"))
        @bur.update!(status: "approved")
        assert_match(/BUR ##{@bur.id}.* has been approved by .*@#{@bur.approver.name}/, format_text("[bur:#{@bur.id}]"))
        @bur.update!(status: "rejected")
        assert_match(/BUR ##{@bur.id}.* has been rejected\./, format_text("[bur:#{@bur.id}]"))
        @bur.update!(status: "failed")
        assert_match(/BUR ##{@bur.id}.* has failed\./, format_text("[bur:#{@bur.id}]"))

        assert_match(/alias ##{@ta.id}.* has been approved\./, format_text("[ta:#{@ta.id}]"))
        assert_match(/implication ##{@ti.id}.* has been approved\./, format_text("[ti:#{@ti.id}]"))
        @ta.update!(status: "retired")
        @ti.update!(status: "retired")
        assert_match(/alias ##{@ta.id}.* has been retired\./, format_text("[ta:#{@ta.id}]"))
        assert_match(/implication ##{@ti.id}.* has been retired\./, format_text("[ti:#{@ti.id}]"))
        @ta.update!(status: "deleted")
        @ti.update!(status: "deleted")
        assert_match(/alias ##{@ta.id}.* has been rejected\./, format_text("[ta:#{@ta.id}]"))
        assert_match(/implication ##{@ti.id}.* has been rejected\./, format_text("[ti:#{@ti.id}]"))
      end

      should "not parse [bur:<id>] tags inside [code] blocks" do
        assert_equal("<pre>[bur:1]</pre>", format_text("[code][bur:1][/code]"))
      end

      should "not fail if the [bur:<id>] tag has a bad id" do
        assert_equal("<p>bulk update request #0 does not exist.</p>", format_text("[bur:0]"))
        assert_equal('<p>tag <a class="dtext-link dtext-id-link dtext-tag-alias-id-link" href="/tag_aliases/0">alias #0</a> does not exist.</p>', format_text("[ta:0]"))
        assert_equal('<p>tag <a class="dtext-link dtext-id-link dtext-tag-implication-id-link" href="/tag_implications/0">implication #0</a> does not exist.</p>', format_text("[ti:0]"))
      end

      should "only expand each tag request embed once per document" do
        bur = create(:bulk_update_request, script: "alias foo -> bar")
        ta = create(:tag_alias, antecedent_name: "a1", consequent_name: "b1")
        ti = create(:tag_implication, antecedent_name: "a2", consequent_name: "b2")

        bur_html = format_text("[bur:#{bur.id}]\n[bur:#{bur.id}]\n[bur:0#{bur.id}]")
        assert_equal(1, bur_html.scan("is pending approval.").size)
        assert_equal(2, bur_html.scan(%{<p><a class="dtext-link dtext-id-link dtext-bulk-update-request-id-link" href="/bulk_update_requests/#{bur.id}">BUR ##{bur.id}</a></p>}).size)

        ta_html = format_text("[ta:#{ta.id}]\n[ta:#{ta.id}]")
        assert_equal(1, ta_html.scan("has been approved.").size)
        assert_equal(1, ta_html.scan(%{<p><a class="dtext-link dtext-id-link dtext-tag-alias-id-link" href="/tag_aliases/#{ta.id}">alias ##{ta.id}</a></p>}).size)

        ti_html = format_text("[ti:#{ti.id}]\n[ti:#{ti.id}]")
        assert_equal(1, ti_html.scan("has been approved.").size)
        assert_equal(1, ti_html.scan(%{<p><a class="dtext-link dtext-id-link dtext-tag-implication-id-link" href="/tag_implications/#{ti.id}">implication ##{ti.id}</a></p>}).size)
      end

      should "not let leading-zero variants of the same embed ID crowd out other embeds" do
        bur1, bur2 = create_list(:bulk_update_request, 2, script: "alias foo -> bar")
        dtext = (1..DText::MAX_TAG_REQUEST_EMBEDS).map { |n| "[bur:#{"0" * n}#{bur1.id}]" }.join("\n") + "\n[bur:#{bur2.id}]"

        html = format_text(dtext)
        assert_equal(2, html.scan("is pending approval.").size)
        assert_no_match(/bulk update request #\d+ does not exist/, html)
      end

      should "limit the number of tag request embeds expanded per document" do
        burs = create_list(:bulk_update_request, DText::MAX_TAG_REQUEST_EMBEDS + 2, script: "alias foo -> bar")
        dtext = burs.map { |bur| "[bur:#{bur.id}]" }.join("\n")

        html = format_text(dtext)
        assert_equal(DText::MAX_TAG_REQUEST_EMBEDS, html.scan("is pending approval.").size)
        burs.drop(DText::MAX_TAG_REQUEST_EMBEDS).each do |bur|
          assert_includes(html, %{<p><a class="dtext-link dtext-id-link dtext-bulk-update-request-id-link" href="/bulk_update_requests/#{bur.id}">BUR ##{bur.id}</a></p>})
        end
      end

      should "not limit tag request embeds across separate messages sharing references" do
        burs = create_list(:bulk_update_request, DText::MAX_TAG_REQUEST_EMBEDS + 2, script: "alias foo -> bar")
        first_message = burs.map { |bur| "[bur:#{bur.id}]" }.join("\n")
        messages = [first_message, *burs.map { |bur| "[bur:#{bur.id}]" }]
        references = DText.preprocess(messages)

        htmls = messages.map { |message| DText.new(message).format_text(references:) }
        assert_equal(DText::MAX_TAG_REQUEST_EMBEDS, htmls.first.scan("is pending approval.").size)
        htmls.drop(1).each do |html|
          assert_includes(html, "is pending approval.")
          assert_no_match(/bulk update request #\d+ does not exist/, html)
        end
      end

      should "link artist tags to the artist page instead of the wiki page" do
        create(:tag, name: "m&m", category: Tag.categories.artist)
        create(:artist, name: "m&m")

        assert_equal('<p><a class="dtext-link dtext-wiki-link tag-type-1" href="/artists/show_or_new?name=m%26m">m&amp;m</a></p>', format_text("[[m&m]]"))
      end

      should_when_fixed "not drop the text after block markup in a table cell (#7011)" do
        html = format_text("[table][tr][td]x\n[hr]\nafter[/td][/tr][/table]\nvisible")

        assert_match(/after/, html)
        assert_match(/visible/, html)
      end

      should_when_fixed "show the names of pools made of pipes (#6021)" do
        assert_equal("pool:||||", Nokogiri::HTML5.fragment(format_text("{{pool:||||}}")).text)
      end

      should "not link general tags to artist pages" do
        create(:tag, name: "cat")
        create(:artist, name: "cat", is_deleted: true)

        assert_match(%r{/wiki_pages/cat}, format_text("[[cat]]"))
      end

      should "hide inline spoilers in the middle of a commentary's title" do
        html = format_text("foo [spoiler]secret[/spoiler]", inline: true)
        assert_equal(["secret"], DText.parse_html(html).css(".spoiler").map(&:text))
      end

      context "DText links to the site" do
        should "be shortened when the URL has the site's own port" do
          Danbooru.config.stubs(:canonical_url).returns("http://localhost:3000")

          html = DText.new("<http://localhost:3000/posts/1>").format_text
          assert_equal('<p><a class="dtext-link dtext-id-link dtext-post-id-link" href="/posts/1">post #1</a></p>', html)
        end

        should "be shortened when they use the old /post/show URL with tags" do
          html = DText.new("https://danbooru.donmai.us/post/show/1234/touhou", domain: "danbooru.donmai.us").format_text
          assert_equal('<p><a class="dtext-link dtext-id-link dtext-post-id-link" href="/posts/1234">post #1234</a></p>', html)
        end

        should "go to the right wiki when the title has an escaped `#`, `|`, or `]`" do
          hash = DText.new("https://danbooru.donmai.us/wiki_pages/evo_moment_%2337", domain: "danbooru.donmai.us")
          link = DText.parse_html(hash.format_text).at_css("a.dtext-wiki-link")
          assert_equal("/wiki_pages/evo_moment_%2337", link["href"])
          assert_equal("evo_moment_#37", link.text)
          assert_equal(["evo_moment_#37"], hash.wiki_titles)

          pipe = DText.new("https://danbooru.donmai.us/wiki_pages/a%7Cb", domain: "danbooru.donmai.us")
          link = DText.parse_html(pipe.format_text).at_css("a.dtext-wiki-link")
          assert_equal("/wiki_pages/a%7Cb", link["href"])
          assert_equal("a|b", link.text)
          assert_equal(["a|b"], pipe.wiki_titles)

          bracket = DText.new("https://danbooru.donmai.us/wiki_pages/00_qan%5Bt%5D", domain: "danbooru.donmai.us")
          link = DText.parse_html(bracket.format_text).at_css("a.dtext-wiki-link")
          assert_equal("/wiki_pages/00_qan%5Bt%5D", link["href"])
          assert_equal("00_qan[t]", link.text)
          assert_equal(["00_qan[t]"], bracket.wiki_titles)
        end

        should "go to the right wiki when the title has an escaped percent sign" do
          dtext = DText.new("https://danbooru.donmai.us/wiki_pages/a%2523b", domain: "danbooru.donmai.us")
          link = DText.parse_html(dtext.format_text).at_css("a.dtext-wiki-link")

          assert_equal("/wiki_pages/a%2523b", link["href"])
          assert_equal("a%23b", link.text)
          assert_equal(["a%23b"], dtext.wiki_titles)
        end

        should "go to the right wiki when the title is a number" do
          dtext = DText.new("https://danbooru.donmai.us/wiki_pages/~2019 [[2019]]", domain: "danbooru.donmai.us")
          links = DText.parse_html(dtext.format_text).css("a.dtext-wiki-link")

          assert_equal(["/wiki_pages/~2019", "/wiki_pages/~2019"], links.pluck("href"))
          assert_equal(["2019"], dtext.wiki_titles)
        end

        should "be external when the site's name and port are only the URL's username and password" do
          html = DText.new("<https://danbooru.donmai.us:443@evil.com/posts/1>", domain: "danbooru.donmai.us").format_text
          assert_equal('<p><a rel="external nofollow noreferrer" class="dtext-link dtext-external-link" href="https://danbooru.donmai.us:443@evil.com/posts/1">https://danbooru.donmai.us:443@evil.com/posts/1</a></p>', html)

          html = DText.new("<https://danbooru.donmai.us:@evil.com/posts/1>", domain: "danbooru.donmai.us").format_text
          assert_equal('<p><a rel="external nofollow noreferrer" class="dtext-link dtext-external-link" href="https://danbooru.donmai.us:@evil.com/posts/1">https://danbooru.donmai.us:@evil.com/posts/1</a></p>', html)
        end

        should "keep the comment when a post URL has both a search and a comment" do
          html = DText.new("https://danbooru.donmai.us/posts/1234?q=touhou#comment_5678", domain: "danbooru.donmai.us").format_text
          assert_equal('<p><a class="dtext-link" href="https://danbooru.donmai.us/posts/1234?q=touhou#comment_5678">https://danbooru.donmai.us/posts/1234?q=touhou#comment_5678</a></p>', html)
        end

        should "be shortened when the site is hosted on an IPv6 address" do
          Danbooru.config.stubs(:canonical_url).returns("http://[::1]:3000")

          html = DText.new("<http://[::1]:3000/posts/1>").format_text
          assert_equal('<p><a class="dtext-link dtext-id-link dtext-post-id-link" href="/posts/1">post #1</a></p>', html)

          html = DText.new("<http://[::2]:3000/posts/1>").format_text
          assert_equal('<p><a rel="external nofollow noreferrer" class="dtext-link dtext-external-link" href="http://[::2]:3000/posts/1">http://[::2]:3000/posts/1</a></p>', html)
        end
      end
    end

    context "#wiki_titles" do
      should "not include the anchor in links to a section of a wiki page" do
        assert_equal(["foo_bar"], DText.new("[[Foo bar#See also]] [[foo bar#History|history]]").wiki_titles)
      end

      should "keep a # that is part of the title" do
        assert_equal(["foo#bar"], DText.new("[[foo#bar]]").wiki_titles)
      end

      should "parse wiki links in dtext" do
        assert_equal(["foo"], DText.new("[[foo]] [[FOO]").wiki_titles)
      end

      should "ignore links to blank titles" do
        assert_equal([], DText.new("[[_]]").wiki_titles)
        assert_equal([], DText.new("[[~~]]").wiki_titles)
        assert_equal([], DText.new("[[_~]]").wiki_titles)
        assert_equal([], DText.new("[[\u200B]]").wiki_titles)
        assert_equal([], DText.new("https://danbooru.donmai.us/wiki_pages/%20", domain: "danbooru.donmai.us").wiki_titles)
        assert_equal([], DText.new("https://danbooru.donmai.us/wiki_pages/%E3%80%80", domain: "danbooru.donmai.us").wiki_titles)
        assert_equal([], DText.new("https://danbooru.donmai.us/wiki_pages/%E2%80%8B", domain: "danbooru.donmai.us").wiki_titles)
        assert_equal([], DText.new("https://danbooru.donmai.us/wiki_pages/%7E%7E", domain: "danbooru.donmai.us").wiki_titles)
      end

      should "parse wiki links correctly when using a relative base url" do
        create(:tag, name: "bkub", category: Tag.categories.artist)

        assert_equal(["foo", "bkub"], DText.new("[[foo]] [[bkub]]", base_url: "/danbooru").wiki_titles)
      end

      should "parse wiki links inside [bur:id] tags" do
        create(:tag, name: "artist", category: Tag.categories.artist)
        @bur = create(:bulk_update_request, script: "alias bkubb -> bkub\nalias kitten -> cat\n\nalias kitty -> cat")

        assert_equal(%w[bkubb bkub kitten cat kitty], DText.new("[bur:#{@bur.id}]").wiki_titles)
      end
    end

    context "#external_links" do
      should "parse external links in dtext" do
        dtext = <<~EOS
          * https://test1.com
          * <https://test2.com>
          * "test":https://test3.com
          * "test":[https://test4.com]
          * [https://test5.com](test)
          * <a href="https://test6.com">test</a>
        EOS

        links = %w[
          https://test1.com https://test2.com https://test3.com
          https://test4.com https://test5.com https://test6.com
        ]

        assert_equal(links, DText.new(dtext).external_links)
      end

      should "add the site's protocol to links without one" do
        Danbooru.config.stubs(:canonical_url).returns("https://danbooru.donmai.us")
        assert_equal(["https://test1.com", "https://test2.com"], DText.new('"test"://test1.com [url]//test2.com[/url]').external_links)

        Danbooru.config.stubs(:canonical_url).returns("http://danbooru.test")
        assert_equal(["http://test1.com", "http://test2.com"], DText.new('"test"://test1.com [url]//test2.com[/url]').external_links)
      end
    end

    context "#linked_forum_post_ids" do
      should "parse forum post shortlinks and bare URLs" do
        dtext = <<~EOS
          [quote]
          user said in forum #123:

          hello
          [/quote]

          See forum #456, forum #123, forum #0, and https://danbooru.donmai.us/forum_posts/789.
        EOS

        assert_equal([123, 456, 789], DText.new(dtext, domain: "danbooru.donmai.us").linked_forum_post_ids)
      end

      should "parse forum post links when using a relative base url" do
        assert_equal([42], DText.new("forum #42", base_url: "/danbooru").linked_forum_post_ids)
      end

      should "not parse links that aren't displayed as forum post shortlinks" do
        dtext = <<~EOS
          "text":/forum_posts/1 [url=/forum_posts/2]text[/url] "text":https://danbooru.donmai.us/forum_posts/3
          https://danbooru.donmai.us/forum_topics/100#forum_post_4 https://example.com/forum_posts/5 [code]forum #6[/code]
        EOS

        assert_equal([], DText.new(dtext, domain: "danbooru.donmai.us").linked_forum_post_ids)
      end
    end

    context "#linked_forum_topic_ids" do
      should "parse forum topic shortlinks and bare URLs" do
        dtext = "See topic #123, topic #456, topic #123, topic #0, and https://danbooru.donmai.us/forum_topics/789."

        assert_equal([123, 456, 789], DText.new(dtext, domain: "danbooru.donmai.us").linked_forum_topic_ids)
      end

      should "parse forum topic links when using a relative base url" do
        assert_equal([42], DText.new("topic #42", base_url: "/danbooru").linked_forum_topic_ids)
        assert_equal([43], DText.new("topic #43/p2", base_url: "/danbooru").linked_forum_topic_ids)
      end

      should "parse paged forum topic shortlinks" do
        assert_equal([123, 456], DText.new("topic #123/p2, topic #456/p10, topic #123/p3, and topic #0/p2").linked_forum_topic_ids)
      end

      should "not parse links that aren't displayed as forum topic shortlinks" do
        dtext = <<~EOS
          "text":/forum_topics/1 [url=/forum_topics/2]text[/url] "text":https://danbooru.donmai.us/forum_topics/3
          https://danbooru.donmai.us/forum_topics/4?page=2 https://example.com/forum_topics/5 [code]topic #6[/code]
        EOS

        assert_equal([], DText.new(dtext, domain: "danbooru.donmai.us").linked_forum_topic_ids)
      end
    end

    context "#links" do
      should "return the type and target of each link and embed" do
        dtext = "[[Foo Bar]] [[foo_bar#History]] https://www.example.com forum #1 forum #1 topic #2/p3\n\n!post #4\n\n!asset #5"

        assert_equal([
          [:wiki_link, "foo_bar"],
          [:external_link, "https://www.example.com"],
          [:embedded_post, "4"],
          [:embedded_media_asset, "5"],
          [:forum_post_link, "1"],
          [:forum_topic_link, "2"],
        ], DText.new(dtext, media_embeds: true).links)
      end

      should "return nothing for text without links" do
        assert_equal([], DText.new("hello").links)
      end
    end

    context "#links_differ?" do
      should "detect changes to forum post and topic links" do
        assert_equal(true, DText.new("forum #1").links_differ?(DText.new("forum #2")))
        assert_equal(true, DText.new("hello").links_differ?(DText.new("forum #1")))
        assert_equal(false, DText.new("forum #1").links_differ?(DText.new("see forum #1")))
        assert_equal(true, DText.new("topic #1").links_differ?(DText.new("topic #2")))
        assert_equal(true, DText.new("hello").links_differ?(DText.new("topic #1")))
        assert_equal(false, DText.new("topic #1").links_differ?(DText.new("see topic #1")))
      end
    end

    context "#rewrite_wiki_links" do
      should "replace links to the old title with the new title" do
        assert_rewrite_wiki_links("[[rabbit]]", "[[bunny]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[rabbit|bun]]", "[[bunny|bun]]", "bunny", "rabbit")

        assert_rewrite_wiki_links("[[cat]] [[rabbit]]", "[[cat]] [[rabbit]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("I like [[cat]]s and [[bunny]]s", "I like [[cat]]s and [[rabbit]]s", "rabbit", "bunny")

        assert_rewrite_wiki_links("[[miku hatsune (cosplay)|]]", "[[hatsune miku (cosplay)]]", "hatsune_miku_(cosplay)", "miku_hatsune_(cosplay)")
        assert_rewrite_wiki_links("[[Miku hatsune (cosplay)|]]", "[[Hatsune miku (cosplay)]]", "hatsune_miku_(cosplay)", "miku_hatsune_(cosplay)")
        assert_rewrite_wiki_links("[[Miku Hatsune (cosplay)|]]", "[[Hatsune Miku (cosplay)]]", "hatsune_miku_(cosplay)", "miku_hatsune_(cosplay)")
        assert_rewrite_wiki_links("[[miku hatsune (cosplay)|miku]]", "[[hatsune miku (cosplay)|miku]]", "hatsune_miku_(cosplay)", "miku_hatsune_(cosplay)")

        assert_rewrite_wiki_links("[[the legend of zelda]]", "[[zelda no densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")
        assert_rewrite_wiki_links("[[The legend of zelda]]", "[[Zelda no densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")
        assert_rewrite_wiki_links("[[The Legend Of Zelda]]", "[[Zelda No Densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")
        assert_rewrite_wiki_links("[[the legend of zelda]]", "[[zelda_no_densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")
        assert_rewrite_wiki_links("[[The legend of zelda]]", "[[Zelda_no_densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")
        assert_rewrite_wiki_links("[[The Legend Of Zelda]]", "[[Zelda_No_Densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")

        assert_rewrite_wiki_links("[[Zelda no Densetsu]]", "[[Zelda no Densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")
        assert_rewrite_wiki_links("[[Zelda_no_Densetsu]]", "[[Zelda_no_Densetsu]]", "zelda_no_densetsu", "the_legend_of_zelda")

        assert_rewrite_wiki_links("[[Mario (series)|]]", "[[Mario]]", "mario", "mario_(series)")

        assert_rewrite_wiki_links("[[Sakura Kyoko (swimsuit costume)|]]", "[[Sakura Kyouko (swimsuit costume)]]", "sakura kyouko (swimsuit costume)", "sakura kyoko (swimsuit costume)")

        assert_rewrite_wiki_links("[[:(]]", "[[:)]]", ":)", ":(")

        assert_rewrite_wiki_links("[[A~Chan]]", "[[Test Tag]]", "test_tag", "a~chan")
        assert_rewrite_wiki_links("[[a~chan]]", "[[test tag]]", "test_tag", "a~chan")

        assert_rewrite_wiki_links("[[Copyright: ~Long Test Subtitle~]]", "[[Test Tag]]", "test_tag", "copyright:_~long_test_subtitle~")
        assert_rewrite_wiki_links("[[Copyright: ~long test subtitle~]]", "[[Test tag]]", "test_tag", "copyright:_~long_test_subtitle~")

        assert_rewrite_wiki_links("[[Shin(())code]]", "[[Test Tag]]", "test_tag", "shin(())code")
      end

      should "keep the anchor in links to a section of a wiki page" do
        assert_rewrite_wiki_links("[[rabbit#See also]]", "[[bunny#See also]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[Rabbit#History|bun]]", "[[Bunny#History|bun]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[mario (series)#History|]]", "[[mario#History]]", "mario", "mario_(series)")
        assert_rewrite_wiki_links("[[rabbit#History\t]]", "[[bunny#History\t]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[cat#History]]", "[[cat#History]]", "bunny", "rabbit")
      end

      should "not turn a # in the new name into a link to a section" do
        assert_rewrite_wiki_links("[[Tokyo Mirage Sessions #fe]]", "[[Foo Bar]]", "foo_bar", "tokyo_mirage_sessions_#fe")
        assert_rewrite_wiki_links("[[Htol#niq: Hotaru No Nikki]]", "[[Foo Bar]]", "foo_bar", "htol#niq:_hotaru_no_nikki")
        assert_rewrite_wiki_links("[[#Compass]]", "[[Foo Bar]]", "foo_bar", "#compass")
      end

      should "keep punctuation in the new name when titlecasing it" do
        assert_rewrite_wiki_links("[[Foo-Baz]]", "[[Foo Bar]]", "foo_bar", "foo-baz")
        assert_rewrite_wiki_links("[[Jack-O'-Lantern (cosplay)|]]", "[[Foo Bar]]", "foo_bar", "jack-o'-lantern_(cosplay)")
        assert_rewrite_wiki_links("[[Fate/Kaleid Liner - Prisma Illya]]", "[[Foo Bar]]", "foo_bar", "fate/kaleid_liner_-_prisma_illya")
        assert_rewrite_wiki_links("[[Foo::Bar-Id]]", "[[Foo Bar]]", "foo_bar", "foo::bar-id")
        assert_rewrite_wiki_links("[[AI-Chan]]", "[[Foo Bar]]", "foo_bar", "ai-chan")
        assert_rewrite_wiki_links("[[Foo Bar]]", "[[Foo-Bar]]", "foo-bar", "foo_bar")
      end

      should "not let an unclosed link swallow the next link" do
        assert_rewrite_wiki_links("[[cat [[rabbit]]", "[[cat [[bunny]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[cat] [[rabbit]]", "[cat] [[bunny]]", "bunny", "rabbit")
      end

      should "not rewrite things that aren't wiki links" do
        assert_rewrite_wiki_links("[[bunny|a|b]]", "[[bunny|a|b]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[bunny]b]]", "[[bunny]b]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[bunny\n]]", "[[bunny\n]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[bunny#History-]]", "[[bunny#History-]]", "bunny", "rabbit")
        assert_rewrite_wiki_links("[[[[bunny]]", "[[[[bunny]]", "bunny", "rabbit") # DText parses this as a link to `[bunny`

        assert_rewrite_wiki_links("[[00 qan[t] (cosplay)|]]", "[[Test tag]]", "test_tag", "00_qan[t]_(cosplay)")
        assert_rewrite_wiki_links("[[00 Qan[T] (cosplay)|]]", "[[Test Tag]]", "test_tag", "00_qan[t]_(cosplay)")
      end

      should "keep the link text when a link with a suffix is renamed to a name with a qualifier" do
        dtext = DText.new("[[bar]]s").rewrite_wiki_links("bar", "foo_(x)")
        link = Nokogiri::HTML5.fragment(dtext.format_text).at("a")

        assert_equal("[[foo (x)|]]s", dtext.to_s)
        assert_equal("foos", link.text)
        assert_equal("/wiki_pages/foo_%28x%29", link["href"])
      end

      should "keep colons and apostrophes in the new name when the old link is in titlecase" do
        assert_equal("[[Re:Zero Kara]]", DText.new("[[Foo Bar]]").rewrite_wiki_links("foo_bar", "re:zero_kara").to_s)
        assert_equal("[[Jojo's Bizarre]]", DText.new("[[Foo Bar]]").rewrite_wiki_links("foo_bar", "jojo's_bizarre").to_s)
      end

      should "rewrite lowercase links to a tag that starts with #" do
        assert_equal("[[foo bar]]", DText.new("[[#compass]]").rewrite_wiki_links("#compass", "foo_bar").to_s)
      end
    end

    context "#from_html" do
      should "convert basic html to dtext" do
        assert_equal("[b]abc[/b] [i]def[/i] [u]ghi[/u]", DText.from_html("<b>abc</b> <i>def</i> <u>ghi</u>"))
      end

      should_when_fixed "escape DText in the text (#6966)" do
        html = format_text(DText.from_html("<p>[b]not bold[/b]</p>"))

        assert_equal("[b]not bold[/b]", Nokogiri::HTML5.fragment(html).text)
      end

      should "not fail for HTML with too many attributes on one element" do
        attributes = Array.new(500) { |n| "data-#{n}='1'" }.join(" ")

        assert_equal("foo", DText.from_html("<p data-1='1'>foo</p>"))
        assert_equal("", DText.from_html("<p #{attributes}>foo</p>"))
      end

      should "not fail for deeply nested HTML" do
        assert_equal("foo", DText.from_html("#{"<div>" * 300}foo#{"</div>" * 300}"))
        assert_equal("", DText.from_html("#{"<div>" * 5_000}foo#{"</div>" * 5_000}"))

        fragment = Nokogiri::HTML5.fragment("#{"<div>" * 5_000}foo#{"</div>" * 5_000}", max_tree_depth: -1)
        assert_equal("", DText.from_html(fragment))

        # Should not walk ancestors quadratically for many <br> tags inside deeply nested elements.
        assert_equal("foo\n\nbar", DText.from_html("#{"<span>" * 350}foo#{"<br>" * 2_000}bar#{"</span>" * 350}"))
      end

      should "convert links to dtext" do
        assert_equal('"example":[https://www.example.com]', DText.from_html('<a href="https://www.example.com">example</a>'))
        assert_equal("<https://www.example.com>", DText.from_html('<a href="https://www.example.com">https://www.example.com</a>'))

        assert_equal('"example":[https://www.example.com]', DText.from_html('<a href="https://www.example.com" rel="nofollow" target="_blank" class="x">example</a>'))
        assert_equal('"example":[https://www.example.com/path#frag]', DText.from_html('<a href="https://www.example.com/path#frag">example</a>'))

        assert_equal("<mailto:user@example.com>", DText.from_html('<a href="mailto:user@example.com">user@example.com</a>'))
        assert_equal('"user":[mailto:user@example.com]', DText.from_html('<a href="mailto:user@example.com">user</a>'))

        assert_equal("<https://example.com>", DText.from_html('<a href="//example.com">//example.com</a>'))
        assert_equal('"example":[https://example.com]', DText.from_html('<a href="//example.com">example</a>'))

        assert_equal("<https://example.com/index>", DText.from_html('<a href="/index">/index</a>', base_url: "https://example.com"))
        assert_equal('"example":[https://example.com/index]', DText.from_html('<a href="/index">example</a>', base_url: "https://example.com"))
        assert_equal("/index", DText.from_html('<a href="/index">/index</a>'))
        assert_equal("example", DText.from_html('<a href="/index">example</a>'))

        assert_equal('"&quot;example&quot;":[https://www.example.com]', DText.from_html('<a href="https://www.example.com">"example"</a>'))

        assert_equal("", DText.from_html('<a href="http://example.com"></a>'))
        assert_equal("", DText.from_html('<a href="http://example.com"> </a>'))
        assert_equal("example", DText.from_html("<a>example</a>"))
        assert_equal("example", DText.from_html('<a href="garbage">example</a>'))

        assert_equal('"link":[http://example.com/search%5Btext%5D=東方]', DText.from_html('<a href="http://example.com/search[text]=東方">link</a>'))
        assert_equal('"link":[http://example.com/search%5Btext%5D=東方]', DText.from_html('<a href="http://example.com/search%5Btext%5D=%E6%9D%B1%E6%96%B9">link</a>'))
        assert_equal('"link":[https://example.com/search%5Btext%5D=東方]', DText.from_html('<a href="//example.com/search[text]=東方">link</a>'))
        assert_equal('"link":[https://example.com/search%5Btext%5D=東方]', DText.from_html('<a href="//example.com/search%5Btext%5D=%E6%9D%B1%E6%96%B9">link</a>'))
        assert_equal('"link":[http://example.com/search%5Btext%5D=東方]', DText.from_html('<a href="/search[text]=東方">link</a>', base_url: "http://example.com"))
        assert_equal('"link":[http://example.com/search%5Btext%5D=東方]', DText.from_html('<a href="/search%5Btext%5D=%E6%9D%B1%E6%96%B9">link</a>', base_url: "http://example.com"))

        assert_equal("<https://example.com/search[text]=東方>", DText.from_html('<a href="https://example.com/search[text]=東方">https://example.com/search%5Btext%5D=%E6%9D%B1%E6%96%B9</a>'))
        assert_equal("<https://example.com/search[text]=東方>", DText.from_html('<a href="//example.com/search[text]=東方">https://example.com/search%5Btext%5D=%E6%9D%B1%E6%96%B9</a>'))

        # <small> inside a link should wrap the whole link in [tn], since [tn] is invalid inside link text
        assert_equal('[tn]"fascinating":[https://example.com][/tn]', DText.from_html('<a href="https://example.com"><small>fascinating</small></a>'))
        assert_equal('[tn]prefix "link":[https://example.com] suffix[/tn]', DText.from_html('<p><small>prefix </small><a href="https://example.com"><small>link</small></a><small> suffix</small></p>'))
        assert_equal('[tn]" fascinating ":[https://example.com][/tn]', DText.from_html("<a href=\"https://example.com\">\n<small>fascinating</small>\n</a>"))
        assert_equal('[tn]"fascinating":[https://example.com][/tn]', DText.from_html('<a href="https://example.com"><sub>fascinating</sub></a>'))
      end

      should "omit redundant nested formatting tags" do
        assert_equal("[b]foo[/b]", DText.from_html("<b><strong><b>foo</b></strong></b>"))
        assert_equal('[b]"foo":[https://www.google.com][/b]', DText.from_html('<b><a href="https://www.google.com"><b>foo</b></a></b>'))
      end

      should "coalesce redundant adjacent formatting tags" do
        assert_equal("[b]foobar[/b]", DText.from_html("<b>foo</b><b>bar</b>"))
        assert_equal("[b]foobar[/b]", DText.from_html("<b>foo</b><strong>bar</strong>"))

        assert_equal("[i]foobar[/i]", DText.from_html("<i>foo</i><i>bar</i>"))
        assert_equal("[i]foobar[/i]", DText.from_html("<i>foo</i><em>bar</em>"))

        assert_equal("[s]foobar[/s]", DText.from_html("<s>foo</s><s>bar</s>"))
        assert_equal("[s]foobar[/s]", DText.from_html("<s>foo</s><strike>bar</strike>"))

        assert_equal("[u]foobar[/u]", DText.from_html("<u>foo</u><u>bar</u>"))

        assert_equal("[tn]foobar[/tn]", DText.from_html("<small>foo</small><small>bar</small>"))
        assert_equal("[tn]foobar[/tn]", DText.from_html("<small>foo</small><sub>bar</sub>"))

        assert_equal("[b]foo[i]bar[/i][/b]", DText.from_html("<b>foo</b><b><i>bar</i></b>"))
        assert_equal("[b]foobar[/b]", DText.from_html("<b>foo</b><b><b>bar</b></b>"))

        assert_equal("[b]foo[/b] [b]bar[/b]", DText.from_html("<b>foo</b> <b>bar</b>"))
      end

      should "normalize whitespace" do
        assert_equal("[b]foo bar[/b]", DText.from_html("<b>foo&nbsp;bar</b>"))
        assert_equal("[b]foo bar[/b]", DText.from_html("<b>foo\tbar</b>"))
        assert_equal("[b]foo bar[/b]", DText.from_html("<b>foo\r\nbar</b>"))
        assert_equal("[b]foo bar[/b]", DText.from_html("<b>foo\r\n\r\nbar</b>"))
        assert_equal("[b]foobar[/b]", DText.from_html("<b>foo\u200Bbar</b>"))

        assert_equal("foo\nbar", DText.from_html("foo<br>bar"))
        assert_equal("foo\nbar", DText.from_html(" foo <br>bar "))
        assert_equal("foo\nbar", DText.from_html("foo <br> bar"))
        assert_equal("h1. foo bar", DText.from_html("<h1>foo<br>bar</h1>"))
        assert_equal('"foo bar":[http://google.com]', DText.from_html('<a href="http://google.com">foo<br>bar</a>'))
        assert_equal('foo" bar baz ":[http://google.com]quux', DText.from_html('foo<a href="http://google.com">  bar  baz  </a>quux'))
      end

      should "ignore script tags" do
        assert_equal("", DText.from_html("<script>alert('lol')</script>"))
      end

      should "not convert URLs with unsupported schemes to dtext links" do
        assert_equal("blah", DText.from_html('<a href="ftp://example.com">blah</a>'))
        assert_equal("blah", DText.from_html('<a href="file:///etc/password">blah</a>'))
        assert_equal("blah", DText.from_html('<a href="javascript:alert(1)">blah</a>'))
      end

      should "escape DText shortlinks in HTML" do
        assert_equal("issue &num;1", DText.from_html("issue #1"))
        assert_equal("issue &num;1", DText.from_html('<a href="invalid">issue #1</a>'))
        assert_equal("issue &num;1", DText.from_html('<a href="/relative">issue #1</a>'))
        assert_equal("issue &num;1", DText.from_html('<a href="/image"><img src="/image.jpg" alt="issue #1"></a>'))

        assert_equal("issue #1", DText.from_html("issue #1", allowed_shortlinks: ["issue"]))
        assert_equal("Issue #1", DText.from_html("Issue #1", allowed_shortlinks: ["issue"]))
        assert_equal("pixiv #1 Post &num;2 mod action &num;3", DText.from_html("pixiv #1 Post #2 mod action #3", allowed_shortlinks: ["pixiv"]))

        assert_equal("artstation &num;abc123 ArtStation &num;XYZ", DText.from_html("artstation #abc123 ArtStation #XYZ"))
        assert_equal("artstation #abc123", DText.from_html("artstation #abc123", allowed_shortlinks: ["artstation"]))
        assert_equal("media asset &num;1", DText.from_html("media asset #1", allowed_shortlinks: ["asset"]))
        assert_equal("media asset #1", DText.from_html("media asset #1", allowed_shortlinks: ["media asset"]))

        assert_equal("post &num;1", DText.from_html("post  #1"))
        assert_equal("post &num;1", DText.from_html("post\n#1"))
        assert_equal("post &num;1", DText.from_html("post&nbsp;#1"))
        assert_equal("mod action &num;1", DText.from_html("mod\naction #1"))
      end

      should "escape brackets in image URLs" do
        assert_equal('"foo":[https://example.com/a%5Bb%5D.jpg]', DText.from_html('<img src="https://example.com/a[b].jpg" alt="foo">'))
      end

      should "put headers on a line by themselves" do
        assert_equal("foo\n\nh4. bar\n\nbaz", DText.from_html("<span>foo</span><h4>bar</h4><span>baz</span>"))
      end

      should "omit empty headers" do
        assert_equal("", DText.from_html("<h4> </h4>"))
        assert_equal("", DText.from_html("<h4><br></h4>"))
      end

      should "convert hr tags to [hr] tags" do
        assert_equal("foo\n\n[hr]\n\nbar", DText.from_html("<p>foo</p><hr><p>bar</p>"))
      end

      should "convert <details> tags to [expand] blocks" do
        assert_equal("[expand]\nfoo\n\nbar\n[/expand]", DText.from_html("<details><p>foo</p><p>bar</p></details>"))
        assert_equal("[expand=title]\nfoo\n\nbar\n[/expand]", DText.from_html("<details><p>foo</p><p>bar</p><summary>title</summary></details>"))
      end

      should "convert the <summary> to a one-line plain text [expand] title" do
        assert_equal("[expand=a b c]\nfoo\n[/expand]", DText.from_html("<details><summary><b>a [b]</b>\nc</summary>foo</details>"))
        assert_equal("[expand=a b c]\nfoo\n[/expand]", DText.from_html("<details><summary>a&#13;b&#11;c</summary>foo</details>"))
        assert_equal("[expand]\nfoo\n[/expand]", DText.from_html("<details><summary> </summary>foo</details>"))
        assert_equal("", DText.from_html("<details><summary>title</summary></details>"))
      end

      should "convert <blockquote> tags to [quote] blocks" do
        assert_equal("foo\n\n[quote]\nbar\n\nbaz\n[/quote]\n\nquux", DText.from_html("<p>foo</p><blockquote><p>bar</p><p>baz</p></blockquote><p>quux</p>"))
      end

      should "convert images to links when they have a description" do
        assert_equal('"alt":[https://example.com/a.jpg]', DText.from_html('<img src="https://example.com/a.jpg" alt="alt">'))
        assert_equal('"title":[https://example.com/a.jpg]', DText.from_html('<img src="https://example.com/a.jpg" alt="alt" title="title">'))
        assert_equal('"alt":[https://example.com]', DText.from_html('<a href="https://example.com"><img src="https://example.com/a.jpg" alt="alt"></a>'))

        assert_equal("", DText.from_html('<img src="https://example.com/a.jpg">'))
        assert_equal("", DText.from_html('<img alt="alt">'))
      end

      should "omit empty tags" do
        assert_equal("foobar", DText.from_html("foo<b></b><i> </i><u></u><s></s><small></small><code></code><inline-spoiler></inline-spoiler>bar"))
        assert_equal("foo\n\nbar", DText.from_html("<p>foo</p><blockquote> </blockquote><pre></pre><block-spoiler></block-spoiler><p>bar</p>"))
        assert_equal("* foo", DText.from_html("<ul><li></li><li>foo</li></ul>"))
        assert_equal("2. foo", DText.from_html("<ol><li></li><li>foo</li></ol>"))
      end

      should "let the caller rewrite elements with a block" do
        dtext = DText.from_html("<p><span class='bold'>foo</span> <span>bar</span></p>") do |element|
          element.name = "b" if element["class"] == "bold"
        end

        assert_equal("[b]foo[/b] bar", dtext)
      end

      should "convert <ul> and <ol> lists to DText" do
        assert_equal("* foo\n* bar", DText.from_html("<ul><li>foo</li><li>bar</li></ul>"))
        assert_equal("* foo bar", DText.from_html("<ul><li>foo\nbar</li></ul>"))
        assert_equal("* foo\n** bar", DText.from_html("<ul><li>foo<ul><li>bar</li></ul></li></ul>"))
        assert_equal("1. foo\n* bar", DText.from_html("<ol><li>foo<ul><li>bar</li></ul></li></ol>"))

        assert_equal("* foo\n* bar", DText.from_html("<li>foo</li><li>bar</li>"))

        assert_equal("* foo[br]bar", DText.from_html("<ul><li>foo<br>bar</li></ul>"))
        assert_equal("* foo", DText.from_html("<ul><li>foo<br></li></ul>"))
        assert_equal("* foo\n* bar", DText.from_html("<ul><li>foo<br></li><li>bar</li></ul>"))
      end

      should "convert <ol> lists to numbered lines" do
        assert_equal("1. foo\n2. bar", DText.from_html("<ol><li>foo</li><li>bar</li></ol>"))
        assert_equal("3. foo\n4. bar", DText.from_html(%{<ol start="3"><li>foo</li><li>bar</li></ol>}))
        assert_equal("1. foo\n2. bar", DText.from_html(%{<ol start="#{"9" * 1000}"><li>foo</li><li>bar</li></ol>}))
        assert_equal("1. foo\n2. bar", DText.from_html(%{<ol start="-5"><li>foo</li><li>bar</li></ol>}))
        assert_equal("1. a\n1. b\n2. c\n2. d", DText.from_html("<ol><li>a<ol><li>b</li><li>c</li></ol></li>\n<li>d</li></ol>"))
        assert_equal("foo\n\n1. bar\n2. baz\n\nquux", DText.from_html("<p>foo</p><ol><li>bar</li><li>baz</li></ol><p>quux</p>"))
        assert_equal("<p>1. foo<br>2. bar</p>", DText.new(DText.from_html("<ol><li>foo</li><li>bar</li></ol>")).format_text)
      end

      should "convert <block-spoiler> tags to DText" do
        assert_equal("foo\n\n[spoiler]\nbar\n[/spoiler]\n\nbaz", DText.from_html("<p>foo</p><block-spoiler>bar</block-spoiler><p>baz</p>"))
      end

      should "convert <inline-spoiler> tags to DText" do
        assert_equal("foo [spoiler]bar[/spoiler] baz", DText.from_html("<p>foo <inline-spoiler>bar</inline-spoiler> baz</p>"))
      end

      should "convert <pre> tags to DText" do
        assert_equal("foo\n\n[code]\nbar\n[/code]\n\nbaz", DText.from_html("<p>foo</p><pre>bar</pre><p>baz</p>"))
      end

      should "convert <code> tags to DText" do
        assert_equal("foo [code]bar[/code] baz", DText.from_html("<p>foo <code>bar</code> baz</p>"))
      end

      should "convert <iframe> tags to DText" do
        assert_equal("<https://www.youtube.com/embed/dQw4w9WgXcQ?si=kx95-wHZ-pqFONjj>", DText.from_html(%{ <iframe src="https://www.youtube.com/embed/dQw4w9WgXcQ?si=kx95-wHZ-pqFONjj">fallback</iframe>}))
        assert_equal("<https://www.youtube.com/embed/dQw4w9WgXcQ>", DText.from_html(%{<iframe src="//www.youtube.com/embed/dQw4w9WgXcQ"></iframe>}, base_url: "https://example.com"))
        assert_equal("<https://example.com/embed/123>", DText.from_html(%{<iframe src="/embed/123"></iframe>}, base_url: "https://example.com"))
        assert_equal("", DText.from_html(%{<iframe src="/embed/123"></iframe>}))
        assert_equal("", DText.from_html(%{<iframe src="javascript:alert(1)"></iframe>}))
        assert_equal("", DText.from_html(%{<iframe src="about:blank"></iframe>}))
        assert_equal("", DText.from_html(%{<iframe>fallback</iframe>}))
      end

      should "convert <figure> and <figcaption> tags to DText" do
        assert_equal("foo\n\nbar\n\nbaz", DText.from_html("foo<figure>bar</figure><figure>baz</figure>"))
        assert_equal("foo\n\ncaption", DText.from_html("<figure>foo<figcaption>caption</figcaption></figure>"))
      end

      should "strip <button> tags" do
        assert_equal("foo bar", DText.from_html("<p>foo<button>click me</button> bar</p>"))
        assert_equal("foo", DText.from_html("<p>foo</p><button><span>See more</span></button>"))
      end

      should "keep the text of relative links with a space and a colon" do
        assert_equal('before "link":[https://nijie.info/a%20b:c] after', DText.from_html(%{before <a href="/a b:c">link</a> after}, base_url: "https://nijie.info"))
      end
    end

    context "#to_markdown" do
      should "keep the text of links and inline formatting" do
        assert_equal("foo bar baz", DText.new("[b]foo[/b] [i]bar[/i] \"baz\":[https://example.com]").to_markdown.strip)
      end

      should "escape characters that Markdown treats as formatting" do
        assert_equal('long\_hair \*wink\*', DText.new("long_hair *wink*").to_markdown.strip)
      end

      should "separate paragraphs and headers with blank lines and keep line breaks" do
        assert_equal("Title\n\nfoo\nbar\n\nbaz", DText.new("h4. Title\n\nfoo\nbar\n\nbaz").to_markdown.strip)
      end

      should "leave out quotes and tables" do
        assert_equal("foo\n\nbar", DText.new("foo\n\n[quote]\nquoted\n[/quote]\n\n[table]\n[tr]\n[td]cell[/td]\n[/tr]\n[/table]\n\nbar").to_markdown.strip)
      end

      should "leave out block spoilers" do
        assert_equal("foo", DText.new("[spoiler]he dies[/spoiler]\n\nfoo").to_markdown.strip)
      end

      should "convert emoji codes to Unicode emoji" do
        assert_equal("nice 😄", DText.new("nice :foo:", emoji_map: { "foo" => "😄" }, emoji_list: ["foo"]).to_markdown.strip)
      end
    end

    context ".tiptap_to_html" do
      should "convert text and paragraphs" do
        doc = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "foo\nbar" }, { type: "hardBreak" }, { type: "text", text: "baz" }] }] }
        assert_equal("<p>foo<br>bar<br>baz</p>", DText.tiptap_to_html(doc.with_indifferent_access))
      end

      should "convert marks" do
        doc = {
          type: "doc",
          content: [{
            type: "paragraph",
            content: [
              { type: "text", text: "a", marks: [{ type: "bold" }, { type: "italic" }] },
              { type: "text", text: "b", marks: [{ type: "underline" }, { type: "strike" }, { type: "code" }] },
              { type: "text", text: "c", marks: [{ type: "link", attrs: { href: "https://crepe.cm" }}] },
              { type: "text", text: "d", marks: [{ type: "unknown" }, { type: "link", attrs: {}}] },
            ],
          }],
        }

        assert_equal(%{<p><em><strong>a</strong></em><code><s><u>b</u></s></code><a href="https://crepe.cm">c</a>d</p>}, DText.tiptap_to_html(doc.with_indifferent_access))
      end

      should "convert block nodes" do
        doc = {
          type: "doc",
          content: [
            { type: "heading", attrs: { level: 9 }, content: [{ type: "text", text: "title" }] },
            { type: "bulletList", content: [{ type: "listItem", content: [{ type: "text", text: "one" }] }] },
            { type: "orderedList", content: [{ type: "listItem", content: [{ type: "text", text: "two" }] }] },
            { type: "blockquote", content: [{ type: "text", text: "quote" }] },
            { type: "image", attrs: { src: "https://crepe.land/a.png" }},
            { type: "link", attrs: { href: "https://crepe.cm" }, content: [{ type: "text", text: "link" }] },
            { type: "unknown", content: [{ type: "text", text: "other" }] },
          ],
        }

        assert_equal(%{<h6>title</h6><ul><li>one</li></ul><ol><li>two</li></ol><blockquote>quote</blockquote><img src="https://crepe.land/a.png"><a href="https://crepe.cm">link</a>other}, DText.tiptap_to_html(doc.with_indifferent_access))
      end

      should "escape HTML in text and attributes" do
        doc = {
          type: "doc",
          content: [
            { type: "text", text: "<script>", marks: [{ type: "link", attrs: { href: %{"><script>} }}] },
            { type: "image", attrs: { src: %{"><script>} }},
          ],
        }

        assert_equal(%{<a href="&quot;&gt;&lt;script&gt;">&lt;script&gt;</a><img src="&quot;&gt;&lt;script&gt;">}, DText.tiptap_to_html(doc.with_indifferent_access))
      end

      should "handle missing or invalid documents" do
        assert_equal("", DText.tiptap_to_html(nil))
        assert_equal("", DText.tiptap_to_html({}))
        assert_equal("", DText.tiptap_to_html([]))
        assert_equal("&lt;b&gt;", DText.tiptap_to_html("<b>"))
      end

      should "ignore attributes and marks with invalid types" do
        doc = {
          type: "doc",
          content: [
            { type: "heading", attrs: { level: true }, content: "a" },
            { type: "heading", attrs: "x", content: "b" },
            { type: "image", attrs: { src: { a: 1 }}},
            { type: "image", attrs: ["x"] },
            { type: "link", attrs: { href: ["x"] }, content: "c" },
            { type: "text", text: "d", marks: "bold" },
            { type: "text", text: "e", marks: { type: "bold" }},
            { type: "text", text: "f", marks: ["bold", nil, { type: "link", attrs: { href: 1 }}, { type: "link", attrs: "x" }] },
          ],
        }

        assert_equal("<h1>a</h1><h1>b</h1>cdef", DText.tiptap_to_html(doc.with_indifferent_access))
      end

      should "apply each mark type only once" do
        doc = { type: "text", text: "a" * 100, marks: ([{ type: "bold" }] * 10_000) + ([{ type: "italic" }] * 10_000) }
        assert_equal("<em><strong>#{"a" * 100}</strong></em>", DText.tiptap_to_html(doc.with_indifferent_access))
      end

      should "stop converting deeply nested documents" do
        doc = 200.times.reduce({ type: "text", text: "a" }) { |node, _| { type: "blockquote", content: [node] } }
        html = DText.tiptap_to_html(doc.with_indifferent_access)

        assert_equal(100, html.scan("<blockquote>").size)
        assert_not_includes(html, "a")
      end
    end

    context "#quote" do
      setup do
        @comment = create(:comment)
      end

      should "keep the reply out of other unclosed tags in the message" do
        bold = Nokogiri::HTML5.fragment(DText.new("#{DText.new("[b]foo").quote(@comment)}my reply").format_text)
        spoiler = Nokogiri::HTML5.fragment(DText.new("#{DText.new("[spoiler]foo").quote(@comment)}my reply").format_text)
        expand = Nokogiri::HTML5.fragment(DText.new("#{DText.new("[expand]foo").quote(@comment)}my reply").format_text)
        list = Nokogiri::HTML5.fragment(DText.new("#{DText.new("* foo").quote(@comment)}my reply").format_text)

        assert_equal("my reply", bold.at("blockquote + p")&.text)
        assert_equal("my reply", spoiler.at("blockquote + p")&.text)
        assert_equal("my reply", expand.at("blockquote + p")&.text)
        assert_equal("my reply", list.at("blockquote + p")&.text)
      end
    end

    context "#from_plaintext" do
      should "escape shortlinks" do
        assert_equal("post &num;1", DText.from_plaintext("post #1"))
      end
    end

    context "#strip_blocks" do
      should "strip [quote] blocks" do
        assert_equal("a\n\nc", DText.new("a\n\n[quote]b[/quote]\n\nc").strip_blocks("quote"))
        assert_equal("a\n\nc", DText.new("a [quote]\nb\n[/quote] c").strip_blocks("quote"))
        assert_equal("a\n\nc", DText.new("a\n\n[QUOTE]b[/Quote]\n\nc").strip_blocks("quote"))
      end

      should "strip <quote> and <blockquote> blocks" do
        assert_equal("a\n\nc", DText.new("a\n\n<quote>b</quote>\n\nc").strip_blocks("quote"))
        assert_equal("a\n\nc", DText.new("a\n\n<blockquote>b</blockquote>\n\nc").strip_blocks("quote"))
        assert_equal("a\n\nc", DText.new("a\n\n<QUOTE>b</Quote>\n\nc").strip_blocks("quote"))
        assert_equal("a\n\nc", DText.new("a\n\n<BlockQuote>b</BLOCKQUOTE>\n\nc").strip_blocks("quote"))
      end

      should "strip nested quotes" do
        assert_equal("a\n\ne", DText.new("a[quote]b<quote>c</quote>d[/quote]e").strip_blocks("quote"))
        assert_equal("a\n\ne", DText.new("a<blockquote>b[quote]c[/quote]d</blockquote>e").strip_blocks("quote"))
      end

      should "not strip quote tags inside code and nodtext blocks" do
        assert_equal("[code]<blockquote>[/code]\n\na", DText.new("[code]<blockquote>[/code]\n\na").strip_blocks("quote"))
        assert_equal("[code=html]\n<quote>b</quote>\n[/code]\n\na", DText.new("[code=html]\n<quote>b</quote>\n[/code]\n\na").strip_blocks("quote"))
        assert_equal("<nodtext>[quote]</nodtext> a", DText.new("<nodtext>[quote]</nodtext> a").strip_blocks("quote"))
        assert_equal("```\n<blockquote>\n```\na", DText.new("```\n<blockquote>\n```\na").strip_blocks("quote"))
        assert_equal("a\n\nc", DText.new("a[quote][code][/quote][/code]b[/quote]c").strip_blocks("quote"))
      end

      should "not strip text after a closing tag that doesn't close anything" do
        assert_equal("a </blockquote> b\n\nc", DText.new("a </blockquote> b\n\nc").strip_blocks("quote"))
        assert_equal("a [/quote] b\n\nd", DText.new("a [/quote] b\n\n[quote]c[/quote]\n\nd").strip_blocks("quote"))
      end

      should "not strip wiki links or text that isn't a quote" do
        assert_equal("[[quote]] <q>b</q> [blockquote]c[/blockquote]", DText.new("[[quote]] <q>b</q> [blockquote]c[/blockquote]").strip_blocks("quote"))
      end
    end

    context "#extract_mention" do
      should "ignore mentions inside <quote> blocks" do
        assert_equal("hi @foo", DText.new("<quote>@foo said:\n\nbye</quote>\n\nhi @foo").extract_mention("@foo"))
      end

      should "include mentions after quote tags that aren't quotes" do
        assert_equal("Close it with </blockquote>.\n\nThanks @foo", DText.new("Close it with </blockquote>.\n\nThanks @foo").extract_mention("@foo"))
        assert_equal("[code]<blockquote>[/code]\n\nThanks @foo", DText.new("[code]<blockquote>[/code]\n\nThanks @foo").extract_mention("@foo"))
      end

      should "return an empty string if the mention isn't found" do
        assert_equal("", DText.new("[quote]@foo[/quote]").extract_mention("@foo"))
      end
    end

    context "#mentions" do
      should "parse mentions in dtext" do
        assert_equal(["foo", "bar"], DText.new("@foo @bar").mentions)
        assert_equal(["foo"], DText.new("@foo @FOO").mentions)
        assert_equal(["foo"], DText.new("(@foo)").mentions)
        assert_equal(["foo"], DText.new("<@foo>").mentions)
        assert_equal(["foo"], DText.new("@foo's").mentions)
        assert_equal(["foo"], DText.new("[nodtext][quote][/nodtext]@foo[nodtext][/quote][/nodtext]").mentions)

        assert_equal([], DText.new("[quote]@foo[/quote]").mentions)
        assert_equal([], DText.new("[nodtext]@foo[/nodtext]").mentions)
        assert_equal([], DText.new("[code]@foo[/code]").mentions)
        assert_equal([], DText.new("foo@bar.com").mentions)
        # assert_equal(["foo"], DText.new("@foo", disable_mentions: true).mentions) # XXX
      end

      should "find mentions joined by slashes" do
        assert_equal(["foo", "bar"], DText.new("@foo/@bar").mentions)
        assert_equal(["foo", "bar"], DText.new("@foo's/@bar's").mentions)
      end

      should "be found inside bracket tags" do
        assert_equal(["bob"], DText.new("[b]@bob[/b]").mentions)
      end
    end
  end
end
