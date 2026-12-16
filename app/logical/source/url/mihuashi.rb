# frozen_string_literal: true

module Source
  class URL
    class Mihuashi < Source::URL
      site "Mihuashi", url: "https://www.mihuashi.com"

      attr_reader :username, :user_id, :work_id, :stall_id, :project_id, :character_id, :a_work_id, :a_work_activity, :a_work_type, :full_image_url, :zone #: String?
      attr_reader :date #: Array[String]?

      def self.match?(url)
        url.domain == "mihuashi.com"
      end

      def parse
        case [subdomain, domain, *path_segments]

        # https://image-assets.mihuashi.com/permanent/29105|-2024/05/29/16/FuE-9jWo-aPKXOq2KP2ZsR5Nxnqa.jpg
        # https://image-assets.mihuashi.com/permanent/2521440|-2025/07/12/18/lmmkwWRHf4RwLdm3mRanVRNUk2Oy_1123.png
        # https://image-assets.mihuashi.com/permanent/29105|-2025/05/30/15/Flz917NRVbHcZeG9xW1KklVM_s3y_1046.jpg!artwork.detail
        # https://image-assets.mihuashi.com/permanent/1434430|-2024/10/29/10/FoqjZ9N00zu6cT9OgmDPnSCYjAiQ_0140.jpg!artwork.square
        # https://image-assets.mihuashi.com/permanent/5716548|-2025/07/11/20/lrItT-MRSxSjnXvyD5CNze8JucPI_2129.png!mobile.square.large
        # https://image-assets.mihuashi.com/permanent/3684329|-2025/05/17/17/liJ2bnv1jJYdC5AihIPXobAmpeue_3326.jpg!w600.1x
        # https://image-assets.mihuashi.com/permanent/3684329|-2025/05/18/12/Fk7FRRsUA6QW80rthbEJULPuA5nQ_5546.jpg!sq300.2x
        # https://image-assets.mihuashi.com/pfop/permanent/4329541|-2024/07/12/18/Fu2oKtHkplA-waTASBzUpF6EozkB.jpg
        # https://image-assets.mihuashi.com/44571|-2021/09/16/18/FvNAijlnNYfJtaVQdZNoDYHj9mPP.png!artwork.detail
        in ("image-assets" | "activity-assets"), "mihuashi.com", *subdirs, /^(\d+)\|-(\d{4})$/ => dir, /^\d{2}$/ => month, /^\d{2}$/ => day, /^\d{2}$/ => hour, /^([A-Za-z0-9_-]{28,}\.\w+)(?:!.+)?$/ => file
          @full_image_url = "https://#{subdomain}.mihuashi.com/#{[*subdirs.without("pfop"), dir, month, day, hour, $1].join("/")}"
          @user_id, year = dir.match(/^(\d+)\|-(\d{4})$/).captures
          # New URL format, times in CST
          @date = [year, month, day, hour]
          @zone = "+08:00"

        # https://activity-assets.mihuashi.com/2021/07/04/01/FvJ4MjqshV3u2etTc_8-gD4vFfy-.jpg
        in ("image-assets" | "activity-assets"), "mihuashi.com", /^\d{4}$/ => year, /^\d{2}$/ => month, /^\d{2}$/ => day, /^\d{2}$/ => hour, /^([^!]+)(?:!.+)?$/ => file
          @full_image_url = "https://#{subdomain}.mihuashi.com/#{year}/#{month}/#{day}/#{hour}/#{$1}"
          # New URL format, times in CST
          @date = [year, month, day, hour]
          @zone = "+08:00"

        # https://image-assets.mihuashi.com/2016/12/08/13/gx77j3j5vdtseg9xqmmgovzxj4yhtwpm/红白_.jpg
        # https://activity-assets.mihuashi.com/2019/05/03/09/yh2td3fkw381mtsjtn4p7ob1iyc2s25r/yh2td3fkw381mtsjtn4p7ob1iyc2s25r.png
        in ("image-assets" | "activity-assets"), "mihuashi.com", /^\d{4}$/ => year, /^\d{2}$/ => month, /^\d{2}$/ => day, /^\d{2}$/ => hour, dir, /^([^!]+)(?:!.+)?$/ => file
          @full_image_url = "https://#{subdomain}.mihuashi.com/#{year}/#{month}/#{day}/#{hour}/#{dir}/#{$1}"
          # Old URL format, times in UTC
          @date = [year, month, day, hour]
          @zone = "+00:00"

        # https://images.mihuashi.com/2016/06/17/23/thpe8pgsekfzw23ammqnmdmtpdj6me22/Q板天子.png
        in "images", "mihuashi.com", /^\d{4}$/ => year, /^\d{2}$/ => month, /^\d{2}$/ => day, /^\d{2}$/ => hour, dir, /^([^!]+)(?:!.+)?$/ => file
          @full_image_url = "https://image-assets.mihuashi.com/#{year}/#{month}/#{day}/#{hour}/#{dir}/#{$1}"
          # Old URL format, times in UTC
          @date = [year, month, day, hour]
          @zone = "+00:00"

        # https://www.mihuashi.com/artworks/15092919
        # https://www.mihuashi.com/artworks/13693110
        in _, "mihuashi.com", "artworks", /\A\d+\z/ => work_id
          @work_id = work_id

        # https://www.mihuashi.com/stalls/880743
        in _, "mihuashi.com", "stalls", /\A\d+\z/ => stall_id
          @stall_id = stall_id

        # https://www.mihuashi.com/projects/6380467
        # https://www.mihuashi.com/projects/6380753
        # https://www.mihuashi.com/projects/6401121 (login required)
        in _, "mihuashi.com", "projects", /\A\d+\z/ => project_id
          @project_id = project_id

        # https://www.mihuashi.com/character-card/13373e0997be5d906df9ce292da8ddf6552a340a
        # https://www.mihuashi.com/character-card/4dc65278776db4741a897d7445f48a6b57ce251c/project
        # https://www.mihuashi.com/character-card/af3843d93dd2754d8f8ab75bf82ee9f02843131a/wardrobes/300790
        in _, "mihuashi.com", "character-card", /\A\h{40}\z/ => character_id, *rest
          @character_id = character_id

        # https://www.mihuashi.com/activities/houkai3-stigmata/artworks/8523
        # https://www.mihuashi.com/activities/jw3-exterior-12/artworks/10515?type=zjjh
        # https://www.mihuashi.com/activities/color-lost-world/activity_artworks/797
        in _, "mihuashi.com", "activities", /\A[\w-]+\z/ => a_work_activity, ("artworks" | "activity_artworks"), /\A\d+\z/ => a_work_id
          @a_work_id = a_work_id
          @a_work_activity = a_work_activity
          @a_work_type = params[:type] if params[:type].to_s.match?(/\A\w+\z/)

        # https://www.mihuashi.com/profiles/29105
        # https://www.mihuashi.com/profiles/29105?role=painter
        in _, "mihuashi.com", "profiles", /\A\d+\z/ => user_id
          @user_id = user_id

        # https://www.mihuashi.com/users/spirtie
        in _, "mihuashi.com", "users", username
          @username = Danbooru::URL.unescape(username)

        # https://www.mihuashi.com/artboards/6879554
        # https://www.mihuashi.com/tools/widget/58c082f7-6da9-4770-9cc4-949f8d3d54c0
        else
          nil
        end
      end

      def image_url?
        ["image-assets", "activity-assets", "images"].include?(subdomain)
      end

      def page_url
        if work_id.present?
          "https://www.mihuashi.com/artworks/#{work_id}"
        elsif stall_id.present?
          "https://www.mihuashi.com/stalls/#{stall_id}"
        elsif project_id.present?
          "https://www.mihuashi.com/projects/#{project_id}"
        elsif character_id.present?
          "https://www.mihuashi.com/character-card/#{character_id}"
        elsif a_work_id.present?
          if a_work_type.present?
            "https://www.mihuashi.com/activities/#{a_work_activity}/artworks/#{a_work_id}?type=#{a_work_type}"
          else
            "https://www.mihuashi.com/activities/#{a_work_activity}/artworks/#{a_work_id}"
          end
        end
      end

      def profile_url
        if user_id.present?
          "https://www.mihuashi.com/profiles/#{user_id}"
        elsif username.present?
          "https://www.mihuashi.com/users/#{Danbooru::URL.escape(username)}"
        end
      end

      def secondary_url?
        profile_url? && username.blank?
      end

      def parsed_date #: Time?
        Time.new(*date, 0, 0, zone).utc if date.present? && zone.present?
      rescue ArgumentError
        nil
      end
    end
  end
end
