# cubesat.dev fork: view helpers for ContentAccess. See FORK.md.
module ContentAccessHelper
  # RSS readers fetch feeds without signing in, so gated posts get the snippet
  # and a link back to the site.
  def content_access_feed_description(article, full_description)
    return full_description if ContentAccess.readable?(article, nil)

    link = link_to(t("views.content_access.read_more", default: "Read the full post on %{community}", community: community_name),
                   app_url(article.path))
    "#{ContentAccess.snippet_html(article)}<p>#{link}</p>"
  end
end
