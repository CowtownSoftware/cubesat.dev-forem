# cubesat.dev fork: controller side of ContentAccess. See FORK.md.
module ContentAccessGate
  extend ActiveSupport::Concern

  included do
    helper_method :content_locked?
  end

  # True when the current reader may only see a snippet of this article.
  def content_locked?(article)
    article = ContentAccess.unwrap(article)
    return false unless article.is_a?(Article)

    !ContentAccess.readable?(article, content_access_reader)
  end

  # API requests may sign in with an API key instead of a session.
  def content_access_reader
    return @content_access_reader if defined?(@content_access_reader)

    @content_access_reader = if respond_to?(:authenticate_with_api_key, true)
                               @user || authenticate_with_api_key || current_user
                             else
                               current_user
                             end
  end

  # Call on the article page. Gated pages differ for signed-in and signed-out
  # readers, so they must never be stored in a shared cache.
  def apply_content_access(article)
    article = ContentAccess.unwrap(article)
    return unless ContentAccess.active? && article.is_a?(Article)
    return if article.access_public?

    unset_cache_control_headers
    response.headers["Cache-Control"] = "private, no-store"
    @content_locked = content_locked?(article)
  end

  # Pages that only show an article's comments send locked readers to the article.
  # @return [Boolean] whether it redirected
  def redirect_if_content_locked(article)
    return false unless content_locked?(article)

    unset_cache_control_headers
    response.headers["Cache-Control"] = "private, no-store"
    redirect_to article.path
    true
  end
end
