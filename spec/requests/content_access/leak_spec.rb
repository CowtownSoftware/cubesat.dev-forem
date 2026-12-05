require "rails_helper"

# cubesat.dev fork. The guard for the whole feature: a members-only article's body
# must not reach a signed-out reader through any path. When upstream adds a new way
# to read articles, add it here.
RSpec.describe "Content access leaks" do
  let(:marker) { "zqxsecretmarker" }
  let(:comment_marker) { "zqxcommentmarker" }
  let(:author) { create(:user) }
  let(:tag) { create(:tag, name: "space") }
  let!(:article) do
    create(:article, user: author, tags: tag.name, published: true,
                     body_markdown: "---\ntitle: Gated post\npublished: true\ntags: space\n---\n\n" \
                                    "First paragraph is a public teaser. #{'Long teaser words. ' * 40}\n\n" \
                                    "Second paragraph is cut from the snippet.\n\n" \
                                    "Third paragraph #{marker} is members only.")
  end
  let(:api_v1_headers) { { "Accept" => "application/vnd.forem.api-v1+json" } }

  before do
    # This spec checks HTML for text, not scripts, so it doesn't need built JS assets.
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("") # rubocop:disable RSpec/AnyInstance
    allow(FeatureFlag).to receive(:enabled?).and_call_original
    allow(FeatureFlag).to receive(:enabled?).with(:content_access).and_return(true)
    allow(Settings::UserExperience).to receive(:public).and_return(true)
    # A high score puts the comment in the home feed's comment previews.
    create(:comment, commentable: article, body_markdown: "A comment #{comment_marker}", score: 10)
    # Count the comment the way a live site does, so pages that only show
    # comment data when the post has comments (like the article's JSON-LD) are checked too.
    Comments::Count.call(article, recalculate: true)
    article.reload
  end

  # The test suite picks a random time zone. The native JSON-LD encoder only runs
  # when times are in UTC, as on a live site, so pin UTC to check that path.
  def use_live_site_time_zone
    allow(Time).to receive(:zone).and_return(ActiveSupport::TimeZone["UTC"])
  end

  def expect_no_leak(path, headers: {})
    get path, headers: headers
    if ENV["LEAK_DEBUG"]
      response.body.to_enum(:scan, /#{marker}/).each do
        puts response.body[[Regexp.last_match.begin(0) - 200, 0].max, 260].inspect
      end
    end
    expect(response.body).not_to include(marker), "#{path} leaked the article body"
    expect(response.body).not_to include(comment_marker), "#{path} leaked a comment"
  end

  it "stores the article as members-only" do
    expect(article).to be_access_members
  end

  it "shows a snippet, not the body, on the article page" do
    expect_no_leak(article.path)
    expect(response.body).to include("First paragraph is a public teaser.")
    expect(response.headers["Cache-Control"]).to include("private")
  end

  it "keeps the body and comments out of the article's JSON-LD" do
    expect(article.displayed_comments_count).to eq(1)
    use_live_site_time_zone
    expect_no_leak(article.path)
    json_ld = response.body.scan(%r{<script type="application/ld\+json">(.*?)</script>}m).flatten
    expect(json_ld).not_to be_empty
    expect(json_ld.map { |raw| JSON.parse(raw) }).to all(satisfy { |data| !data.key?("mainEntity") })
  end

  it "keeps the comment structured data for a public post" do
    article.update_columns(access_level: "public")
    use_live_site_time_zone
    get article.path
    expect(response.body).to include(comment_marker)
  end

  it "shows the full body to a signed-in member" do
    sign_in create(:user)
    get article.path
    expect(response.body).to include(marker)
  end

  it "keeps the body out of the page for AI agents" do
    expect_no_leak("#{article.path}?agent_view=1", headers: { "User-Agent" => "curl/8.4.0", "Accept" => "*/*" })
  end

  it "keeps comments out of the comments pages" do
    expect_no_leak("#{article.path}/comments")
    comment = article.comments.first
    expect_no_leak("/#{comment.user.username}/comment/#{comment.id_code_generated}")
  end

  it "keeps the body out of RSS feeds" do
    expect_no_leak("/feed")
    expect_no_leak("/feed/latest")
    expect_no_leak("/feed/tag/#{tag.name}")
    expect_no_leak("/feed/#{author.username}")
  end

  it "keeps the body out of API v1" do
    expect_no_leak("/api/articles/#{article.id}", headers: api_v1_headers)
    expect_no_leak("/api/articles/#{author.username}/#{article.slug}", headers: api_v1_headers)
    expect_no_leak("/api/articles?per_page=100", headers: api_v1_headers)
    expect_no_leak("/api/articles/latest", headers: api_v1_headers)
    expect_no_leak("/api/comments?a_id=#{article.id}", headers: api_v1_headers)
  end

  it "keeps the body out of API v0" do
    expect_no_leak("/api/articles/#{article.id}")
    expect_no_leak("/api/articles/#{author.username}/#{article.slug}")
    expect_no_leak("/api/comments?a_id=#{article.id}")
  end

  it "does not let signed-out search find words from the body" do
    get "/search/feed_content", params: { class_name: "Article", search_fields: marker }
    expect(response.parsed_body["result"]).to be_empty
  end

  it "keeps comments on the post out of comment search and the single-comment API" do
    get "/search/feed_content", params: { class_name: "Comment", search_fields: comment_marker }
    expect(response.parsed_body["result"]).to be_empty

    comment = article.comments.first
    expect_no_leak("/api/comments/#{comment.id_code_generated}", headers: api_v1_headers)
    expect(response).to have_http_status(:not_found)
  end

  it "keeps the body out of API search" do
    expect_no_leak("/api/articles/search?q=#{marker}", headers: api_v1_headers)
    expect(response.parsed_body).to be_empty
  end

  it "gives the full body to a member who uses an API key" do
    member = create(:user)
    api_secret = create(:api_secret, user: member)
    get "/api/articles/#{article.id}", headers: api_v1_headers.merge("api-key" => api_secret.secret)
    expect(response.parsed_body["body_markdown"]).to include(marker)
    expect(response.headers["Cache-Control"]).to include("private")
  end

  it "lets a signed-in member find the post and its comments in search" do
    sign_in create(:user)
    get "/search/feed_content", params: { class_name: "Article", search_fields: marker }
    expect(response.parsed_body["result"].pluck("id")).to eq([article.id])
    get "/search/feed_content", params: { class_name: "Comment", search_fields: comment_marker }
    expect(response.parsed_body["result"]).not_to be_empty
  end

  it "keeps the body and comment previews out of the home feed JSON" do
    expect_no_leak("/stories/feed")
    expect_no_leak("/stories/feed/latest")
    expect(response.body).to include(article.title)

    sign_in create(:user)
    get "/stories/feed/latest"
    expect(response.body).to include(comment_marker)
  end
end
