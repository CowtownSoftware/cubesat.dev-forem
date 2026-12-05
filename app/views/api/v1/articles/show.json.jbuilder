json.partial! "article", article: @article

# /api/articles and /api/articles/:id have opposite representations
# of `tag_list` and `tags and we can't align them without breaking the API,
# this is fully documented in the API docs
# see <https://github.com/forem/forem/issues/4206> for more details
json.tag_list @article.cached_tag_list
json.tags @article.cached_tag_list_array

if @content_locked # cubesat.dev fork: members-only post, see FORK.md
  json.body_html ContentAccess.snippet_html(@article)
  json.body_markdown ContentAccess.snippet_text(@article)
else
  json.body_html @article.processed_html
  json.body_markdown @article.body_markdown
end

json.partial! "api/v1/shared/user", user: @article.user

if @article.organization
  json.partial! "api/v1/shared/organization", organization: @article.organization
end

flare_tag = FlareTag.new(@article).tag
if flare_tag
  json.partial! "flare_tag", flare_tag: flare_tag
end

if @warnings.present?
  json.warnings @warnings
end
