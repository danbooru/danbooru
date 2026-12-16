# frozen_string_literal: true

class Source::URL::DcInside < Source::URL
  site "DC Inside", url: "https://www.dcinside.com", domains: %w[dcinside.co.kr dcinside.com]

  attr_reader :full_image_url, :board_type, :board_name, :post_id, :user_name #: String?

  def self.match?(url)
    url.domain.in?(%w[dcinside.co.kr dcinside.com])
  end

  def parse
    case [subdomain, domain, *path_segments]

    # https://dcimg8.dcinside.co.kr/viewimage.php?id=3dafdf2ce0d12cab76&no=24b0d769e1d32ca73de98efa1bd62531416b0cf072989a548cbc1d4adf4728efb2c5786b58077507144c5e8b424ba8d4f071e5f71bb7f51881cd678a6d59e4c5bf7874b906 (sample)
    # https://dcimg1.dcinside.com/viewimage.php?id=3dafdf2ce0d12cab76&no=24b0d769e1d32ca73de983fa11d02831c6c0b61130e4349ff064c41af1d8cfaa7bc90ab6ee250a394179b720ead53a80d89030c996204118d07dadf713bafb452d54f081&orgExt (sample)
    # https://image.dcinside.com/viewimagePop.php?no=24b0d769e1d32ca73de983fa11d02831c6c0b61130e4349ff064c41af1d8cfaa7bc90ab6ee250a39413de77786d73886cfa2363761a2fb20d49c71cc9afa601b (full image popout)
    # https://image.dcinside.com/viewimage.php?no=24b0d769e1d32ca73de983fa11d02831c6c0b61130e4349ff064c41af1d8cfaa7bc90ab6ee250a39413de77786d73886cfa2363761a2fb20d49c71cc9afa601b (full image direct)
    in _, _, ("viewimage.php" | "viewimagePop.php") if params[:no].to_s.match?(/\A\h+\z/)
      @full_image_url = "https://#{host}/viewimage.php?no=#{params[:no]}"

    # https://gall.dcinside.com/mgallery/board/view/?id=projectmx&no=11076518 (minor gallery)
    # https://gall.dcinside.com/mini/board/view/?id=honkai3rd&no=5127 (mini gallery)
    in "gall", _, ("mgallery" | "mini") => board_type, "board", "view" if params[:id].to_s.match?(/\A\w+\z/) && params[:no].to_s.match?(/\A\d+\z/)
      @board_type = board_type
      @board_name = params[:id]
      @post_id = params[:no]

    # https://gall.dcinside.com/board/view/?id=idolmaster_new1&no=6840503 (major gallery)
    in "gall", _, "board", "view" if params[:id].to_s.match?(/\A\w+\z/) && params[:no].to_s.match?(/\A\d+\z/)
      @board_type = "major"
      @board_name = params[:id]
      @post_id = params[:no]

    # https://gall.dcinside.com/m/projectmx/8472732 (redirects to /mgallery/board/view/?id=projectmx&no=8472732)
    in "gall", _, "m", /\A\w+\z/ => board_name, /\A\d+\z/ => post_id
      @board_type = "mgallery"
      @board_name = board_name
      @post_id = post_id

    # https://gall.dcinside.com/mini/honkai3rd/5127 (redirects to /mini/board/view/?id=honkai3rd&no=5127)
    # https://m.dcinside.com/mini/honkai3rd/5127
    in ("gall" | "m"), _, "mini", /\A\w+\z/ => board_name, /\A\d+\z/ => post_id
      @board_type = "mini"
      @board_name = board_name
      @post_id = post_id

    # https://gall.dcinside.com/idolmaster_new1/6840503 (redirects to /board/view/?id=idolmaster_new1&no=6840503)
    in "gall", _, /\A\w+\z/ => board_name, /\A\d+\z/ => post_id unless board_name.in?(%w[board m mini mgallery])
      @board_type = "major"
      @board_name = board_name
      @post_id = post_id

    # https://m.dcinside.com/board/projectmx/11076518 (redirects to either a major or minor gallery)
    in "m", _, "board", /\A\w+\z/ => board_name, /\A\d+\z/ => post_id
      @board_type = "mgallery"
      @board_name = board_name
      @post_id = post_id

    # https://gallog.dcinside.com/mannack0106
    in "gallog", _, user_name
      @user_name = user_name

    # https://m.dcinside.com/gallog/mannack0106
    in "m", _, "gallog", user_name
      @user_name = user_name

    else
    end
  end

  def image_url?
    full_image_url.present?
  end

  # Major and minor gallery URLs redirect to each other if the board type is wrong, but mini gallery URLs don't.
  def page_url
    case board_type
    in "major"
      "https://gall.dcinside.com/board/view/?id=#{board_name}&no=#{post_id}"
    in "mgallery" | "mini"
      "https://gall.dcinside.com/#{board_type}/board/view/?id=#{board_name}&no=#{post_id}"
    else
      nil
    end
  end

  def profile_url
    "https://gallog.dcinside.com/#{user_name}" if user_name.present?
  end
end
