require "rails_helper"

# cubesat.dev fork: admin pages for ContentAccess. See FORK.md.
RSpec.describe "Admin content access" do
  let(:admin) { create(:user, :admin) }
  let(:tag) { create(:tag, name: "news") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("") # rubocop:disable RSpec/AnyInstance
    sign_in admin
  end

  it "lists rules and the site default" do
    create(:content_access_rule, subject: tag, access_level: "public")
    get admin_content_access_rules_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("#news")
    expect(response.body).to include("Site default")
  end

  it "adds a rule for a tag by name and recomputes its posts" do
    sidekiq_assert_enqueued_with(job: ContentAccess::RecomputeWorker, args: ["Tag", tag.id]) do
      post admin_content_access_rules_path,
           params: { content_access_rule: { subject_type: "Tag", subject_name: "#News", access_level: "public" } }
    end
    expect(ContentAccessRule.last).to have_attributes(subject: tag, access_level: "public")
  end

  it "explains when the name matches nothing" do
    post admin_content_access_rules_path,
         params: { content_access_rule: { subject_type: "User", subject_name: "nobody-here", access_level: "public" } }
    expect(flash[:danger]).to be_present
    expect(ContentAccessRule.count).to eq(0)
  end

  it "changes and removes a rule" do
    rule = create(:content_access_rule, subject: tag, access_level: "public")
    patch admin_content_access_rule_path(rule), params: { content_access_rule: { access_level: "subscribers" } }
    expect(rule.reload).to be_access_subscribers

    delete admin_content_access_rule_path(rule)
    expect(ContentAccessRule.exists?(rule.id)).to be(false)
  end

  it "saves the site default and recomputes every post" do
    sidekiq_assert_enqueued_with(job: ContentAccess::RecomputeWorker, args: []) do
      patch update_default_admin_content_access_rules_path, params: { default_access_level: "public" }
    end
    expect(ContentAccess.default_level_name).to eq("public")
  end

  it "sets a per-post override" do
    article = create(:article)
    patch admin_article_path(article), params: { article: { access_override: "public" } }
    expect(article.reload).to have_attributes(access_override: "public", access_level: "public")

    patch admin_article_path(article), params: { article: { access_override: "" } }
    expect(article.reload.access_override).to be_nil
  end

  it "restricts a tag and manages its contributors" do
    member = create(:user)
    patch admin_tag_content_access_path(tag.id),
          params: { tag: { restricted: "1", allowed_role_names: ["trusted", "super_admin", ""] } }
    expect(tag.reload).to have_attributes(restricted: true, allowed_role_names: ["trusted"])

    post admin_tag_contributors_path(tag.id), params: { tag: { username: member.username } }
    expect(ContentAccess.can_use_tag?(member, tag)).to be(true)

    get edit_admin_tag_path(tag.id)
    expect(response.body).to include("@#{member.username}")

    delete admin_tag_contributor_path(tag.id, member.id)
    expect(ContentAccess.can_use_tag?(member.reload, tag)).to be(false)
  end

  it "is closed to members" do
    sign_in create(:user)
    expect { get admin_content_access_rules_path }.to raise_error(Pundit::NotAuthorizedError)
  end
end
