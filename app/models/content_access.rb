# cubesat.dev fork: decides who may read each article in full. See FORK.md.
#
# Every article stores one access level. Every reader has one level. A reader sees
# the full article when their level is at least the article's level; everyone else
# gets a snippet. The level is computed by .resolve from admin rules (by tag, author
# or organization), a per-article override, and the site default.
#
# Nothing here changes behavior until the :content_access feature flag is on and the
# site is public (Settings::UserExperience.public).
module ContentAccess
  FEATURE_FLAG = :content_access

  LEVELS = { "public" => 0, "members" => 1, "subscribers" => 2 }.freeze
  PUBLIC = LEVELS["public"]
  MEMBERS = LEVELS["members"]
  SUBSCRIBERS = LEVELS["subscribers"]

  RULE_SUBJECT_TYPES = %w[Tag User Organization].freeze

  # Passed as a search's reader when the caller doesn't filter by access.
  NO_READER_FILTER = :no_reader_filter

  module_function

  def enabled?
    FeatureFlag.enabled?(FEATURE_FLAG)
  end

  # Gating only matters on a public site. On a private site the sign-in wall
  # already keeps signed-out readers away from everything.
  def active?
    enabled? && Settings::UserExperience.public
  end

  # Articles often arrive wrapped in an ArticleDecorator.
  def unwrap(record)
    record.is_a?(ApplicationDecorator) ? record.object : record
  end

  def level_value(level)
    return level if level.is_a?(Integer)

    LEVELS.fetch(level.to_s)
  end

  # The stored level of an article, as an integer. Unknown or missing counts as members.
  def article_level(article)
    LEVELS.fetch(article.access_level.to_s, MEMBERS)
  end

  def level_name(value)
    LEVELS.key(value.to_i)
  end

  # The site default is one value for the whole site. Read and write it under the
  # default subforem so background jobs, which have no request, see the same value.
  def default_level
    level_value(Settings::ContentAccessDefaults.default_access_level(subforem_id: Subforem.cached_default_id))
  rescue KeyError
    MEMBERS
  end

  def default_level_name
    level_name(default_level)
  end

  # Stores a new site default and recomputes every article.
  # @return [Boolean]
  def update_default_level!(name)
    return false unless LEVELS.key?(name.to_s)

    Settings::ContentAccessDefaults.set_default_access_level(name.to_s, subforem_id: Subforem.cached_default_id)
    RecomputeWorker.perform_async
    true
  end

  # @param user [User, nil]
  # @return [Integer]
  def reader_level(user)
    return PUBLIC unless user
    return SUBSCRIBERS if user.any_admin? || user.base_subscriber?

    MEMBERS
  end

  # @return [Boolean] whether the reader may see the article's full body,
  #   comments and other gated content.
  def readable?(article, user)
    return true unless active?

    article = with_access_columns(unwrap(article))
    return true if article.nil? || article.new_record?
    return true if article_level(article) <= reader_level(user)
    return false unless user

    privileged_reader?(article, user)
  end

  ACCESS_COLUMNS = %w[id user_id co_author_ids access_level].freeze

  # Ids of the articles the reader may not read in full, in one query.
  #
  # @return [Set<Integer>]
  def locked_ids(articles, user)
    return Set.new unless active?

    ids = articles.map { |article| unwrap(article).id }
    rows = Article.where(id: ids).pluck(:id, :access_level, :user_id, :co_author_ids)
    level = reader_level(user)
    privileged = user && (user.any_admin? || user.super_moderator?)
    rows.each_with_object(Set.new) do |(id, access_level, user_id, co_author_ids), locked|
      next if LEVELS.fetch(access_level.to_s, MEMBERS) <= level || privileged
      next if user && (user_id == user.id || Array(co_author_ids).include?(user.id))

      locked << id
    end
  end

  # Many queries select only some columns. Load the ones the access check needs
  # rather than raising or guessing.
  def with_access_columns(article)
    return article if article.nil? || article.new_record?
    return article if ACCESS_COLUMNS.all? { |column| article.has_attribute?(column) }

    Article.select(*ACCESS_COLUMNS).find_by(id: article.id)
  end

  # Authors, co-authors and moderators can always read.
  def privileged_reader?(article, user)
    return true if article.user_id == user.id
    return true if Array(article.co_author_ids).include?(user.id)

    user.any_admin? || user.super_moderator?
  end

  # The level an article should have.
  #
  # 1. An admin's per-article override wins.
  # 2. Otherwise the most open level among matching tag, author and organization rules.
  # 3. Otherwise the site default.
  #
  # @return [Integer]
  def resolve(article, rules: nil)
    return LEVELS.fetch(article.access_override) if article.access_override.present?

    rules ||= ContentAccessRule.matching(article)
    levels = rules.map { |rule| LEVELS.fetch(rule.access_level) }
    levels.min || default_level
  end

  # Recompute and store an article's level without callbacks. Returns true when it changed.
  def refresh!(article)
    level = resolve(article)
    return false if article_level(article) == level

    article.update_columns(access_level: level)
    Articles::BustCacheWorker.perform_async(article.id) if article.published?
    true
  end

  SNIPPET_PARAGRAPHS = 2
  SNIPPET_MAX_CHARS = 600

  # The part of an article a reader below its level may see: its first
  # paragraphs, cut on a paragraph boundary. Built on the server, so the rest of
  # the body never reaches the reader.
  #
  # @return [String] HTML
  def snippet_html(article)
    html = article.processed_html.to_s
    return "" if html.blank?

    fragment = Nokogiri::HTML5.fragment(html)
    kept = []
    length = 0
    fragment.css("p").each do |paragraph|
      text = paragraph.text.squish
      next if text.empty?

      kept << "<p>#{ERB::Util.html_escape(text.truncate(SNIPPET_MAX_CHARS - length, separator: ' '))}</p>"
      length += text.length
      break if kept.size >= SNIPPET_PARAGRAPHS || length >= SNIPPET_MAX_CHARS
    end
    kept.join("\n")
  end

  # Plain text version of the snippet, for feeds and API responses.
  def snippet_text(article)
    Nokogiri::HTML5.fragment(snippet_html(article)).text.squish
  end

  # Roles an admin can allow to post with a restricted tag.
  TAG_POSTING_ROLES = %w[trusted super_moderator base_subscriber].freeze

  # Who may put a restricted tag on their article.
  def can_use_tag?(user, tag)
    return true unless tag.restricted?
    return false unless user
    return true if user.any_admin?
    return true if user.tag_moderator?(tag: tag)
    # Rolify's has_role? is private on User; Authorizer calls it the same way.
    return true if user.__send__(:has_role?, :tag_contributor, tag)

    tag.allowed_role_names.any? { |role| TAG_POSTING_ROLES.include?(role) && user.__send__(:has_role?, role) }
  end
end
