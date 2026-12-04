# cubesat.dev fork: an admin rule such as "articles tagged #news are public". See FORK.md.
class ContentAccessRule < ApplicationRecord
  belongs_to :subject, polymorphic: true

  enum :access_level, ContentAccess::LEVELS, prefix: :access, validate: true

  validates :subject_type, inclusion: { in: ContentAccess::RULE_SUBJECT_TYPES }
  validates :subject_id, uniqueness: { scope: :subject_type }

  # Tag is a subclass of ActsAsTaggableOn::Tag, so store the class's own name
  # rather than Rails' base class name.
  before_validation { self.subject_type = subject.class.name if subject }
  after_commit :recompute_affected_articles

  # Rules that apply to one article: its tags, its author and its organization.
  def self.matching(article)
    tag_ids = Tag.where(name: ContentAccessRule.tag_names_for(article)).ids
    clauses = [where(subject_type: "User", subject_id: article.user_id)]
    clauses << where(subject_type: "Tag", subject_id: tag_ids) if tag_ids.any?
    clauses << where(subject_type: "Organization", subject_id: article.organization_id) if article.organization_id
    clauses.reduce(:or).to_a
  end

  def self.tag_names_for(article)
    names = article.tag_list.presence || article.cached_tag_list.to_s.split(",")
    names.map { |name| name.to_s.strip.downcase }.compact_blank
  end

  # Articles a rule on this subject can affect.
  def self.articles_for(subject_type, subject_id)
    case subject_type
    when "User" then Article.where(user_id: subject_id)
    when "Organization" then Article.where(organization_id: subject_id)
    when "Tag"
      tag = Tag.find_by(id: subject_id)
      tag ? Article.cached_tagged_with(tag.name) : Article.none
    else Article.none
    end
  end

  def subject_label
    case subject
    when Tag then "##{subject.name}"
    when User then "@#{subject.username}"
    when Organization then subject.name
    else "#{subject_type} ##{subject_id}"
    end
  end

  private

  def recompute_affected_articles
    ContentAccess::RecomputeWorker.perform_async(subject_type, subject_id)
  end
end
