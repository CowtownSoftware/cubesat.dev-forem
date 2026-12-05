module ContentAccess
  # cubesat.dev fork: access level and restricted tags on Article. See FORK.md.
  module ArticleAccess
    extend ActiveSupport::Concern

    included do
      enum :access_level, ContentAccess::LEVELS, prefix: :access, validate: true
      enum :access_override, ContentAccess::LEVELS, prefix: :override, validate: { allow_nil: true }

      validate :content_access_restricted_tags
      before_save :assign_content_access_level

      # Articles a reader may open in full. Authors' own posts aren't included;
      # use ContentAccess.readable? for a single article.
      # Set on feed stories whose comment previews were hidden from this reader, so
      # their cached feed fragments are kept apart from everyone else's.
      attr_accessor :content_access_comments_hidden

      scope :readable_by, lambda { |user|
        next all unless ContentAccess.active?
        next all if user&.super_moderator?

        level = ContentAccess.reader_level(user)
        if user
          where("articles.access_level <= :level OR articles.user_id = :user_id " \
                "OR :user_id = ANY(articles.co_author_ids)", level: level, user_id: user.id)
        else
          where("articles.access_level <= ?", level)
        end
      }
    end

    def readable_by?(user)
      ContentAccess.readable?(self, user)
    end

    private

    def assign_content_access_level
      self.access_level = ContentAccess.level_name(ContentAccess.resolve(self))
    end

    # Authors may only add a restricted tag if they're allowed to use it. Tags already
    # on the article, and tags a moderator added, are left alone.
    def content_access_restricted_tags
      return unless user

      names = ContentAccessRule.tag_names_for(self)
      return if names.empty?

      existing = cached_tag_list_in_database.to_s.split(",").map { |name| name.strip.downcase }
      added_by_moderators = if id
                              TagAdjustment.where(article_id: id, adjustment_type: "addition", status: "committed")
                                .pluck(:tag_name)
                            else
                              []
                            end
      new_names = names - existing - added_by_moderators.map(&:downcase)
      return if new_names.empty?

      Tag.where(name: new_names, restricted: true).find_each do |tag|
        next if ContentAccess.can_use_tag?(user, tag)

        errors.add(:tag_list, I18n.t("models.article.content_access.restricted_tag",
                                     tag: tag.name))
      end
    end
  end
end
