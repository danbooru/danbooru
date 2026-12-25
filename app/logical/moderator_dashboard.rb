# frozen_string_literal: true

class ModeratorDashboard
  attr_reader :min_date, :max_level

  def initialize(min_date: 1.week.ago.to_date, max_level: User::Levels::MEMBER)
    @min_date = min_date
    @max_level = max_level.to_i
  end

  def artists
    ArtistVersion
      .visible(CurrentUser.user)
      .joins(:updater)
      .where(created_at: min_date.beginning_of_day..)
      .where(users: { level: ..max_level })
      .group(:updater)
      .order(Arel.sql("count(*) desc"))
      .limit(10)
      .count
      .to_h
  end

  def comments
    CommentVote
      .joins(comment: [:creator])
      .merge(Comment.visible_for_search(:body, CurrentUser.user))
      .where("comments.score < 0")
      .where(created_at: min_date.beginning_of_day..)
      .where(users: { level: ..max_level })
      .group(:comment)
      .having("count(*) >= 3")
      .order(Arel.sql("count(*) desc"))
      .limit(10)
      .count
      .to_h
  end

  def mod_actions
    ModAction.visible(CurrentUser.user).includes(:creator).order(id: :desc).limit(10)
  end

  def notes
    NoteVersion
      .joins(:updater)
      .where(created_at: min_date.beginning_of_day..)
      .where(users: { level: ..max_level })
      .group(:updater)
      .order(Arel.sql("count(*) desc"))
      .limit(10)
      .count
      .to_h
  end

  def posts
    ::Post
      .joins(:uploader)
      .where(created_at: min_date.beginning_of_day..)
      .where(users: { level: ..max_level })
      .group(:uploader)
      .order(Arel.sql("count(*) desc"))
      .limit(10)
      .count
      .to_h
  end

  def user_feedbacks
    UserFeedback.visible(CurrentUser.user).includes(:user).order(id: :desc).limit(10)
  end

  def wiki_pages
    WikiPageVersion
      .joins(:updater)
      .where(created_at: min_date.beginning_of_day..)
      .where(users: { level: ..max_level })
      .group(:updater)
      .order(Arel.sql("count(*) desc"))
      .limit(10)
      .count
      .to_h
  end
end
