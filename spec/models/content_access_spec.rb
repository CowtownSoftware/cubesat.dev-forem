require "rails_helper"

# cubesat.dev fork
RSpec.describe ContentAccess do
  let(:author) { create(:user) }
  let!(:news) { create(:tag, name: "news") }

  def article_with(tags:, user: author, **attrs)
    create(:article, user: user, tags: tags, **attrs)
  end

  describe ".resolve" do
    it "uses the site default when no rule matches" do
      expect(described_class.resolve(article_with(tags: "space"))).to eq(described_class::MEMBERS)
    end

    it "uses a matching tag rule" do
      create(:content_access_rule, subject: news, access_level: "public")
      expect(described_class.resolve(article_with(tags: "news, space"))).to eq(described_class::PUBLIC)
    end

    it "uses an author rule" do
      create(:content_access_rule, subject: author, access_level: "public")
      expect(described_class.resolve(article_with(tags: "space"))).to eq(described_class::PUBLIC)
    end

    it "picks the most open level when rules disagree" do
      create(:content_access_rule, subject: news, access_level: "subscribers")
      create(:content_access_rule, subject: author, access_level: "public")
      expect(described_class.resolve(article_with(tags: "news"))).to eq(described_class::PUBLIC)
    end

    it "lets an article override win over rules" do
      create(:content_access_rule, subject: news, access_level: "public")
      article = article_with(tags: "news", access_override: "members")
      expect(described_class.resolve(article)).to eq(described_class::MEMBERS)
    end

    it "follows the site default setting" do
      allow(Settings::ContentAccessDefaults).to receive(:default_access_level).and_return("public")
      expect(described_class.resolve(article_with(tags: "space"))).to eq(described_class::PUBLIC)
    end
  end

  describe "stored level" do
    it "is set when the article is saved" do
      create(:content_access_rule, subject: news, access_level: "public")
      expect(article_with(tags: "news")).to be_access_public
      expect(article_with(tags: "space")).to be_access_members
    end

    it "is recomputed for existing articles when a rule is added" do
      article = article_with(tags: "news")
      expect(article).to be_access_members

      sidekiq_perform_enqueued_jobs do
        create(:content_access_rule, subject: news, access_level: "public")
      end
      expect(article.reload).to be_access_public
    end
  end

  describe ".readable?" do
    let(:article) { article_with(tags: "space") }

    context "when the feature is off" do
      it "lets anyone read" do
        expect(described_class.readable?(article, nil)).to be(true)
      end
    end

    context "when the feature is on and the site is public" do
      before do
        allow(FeatureFlag).to receive(:enabled?).and_call_original
        allow(FeatureFlag).to receive(:enabled?).with(:content_access).and_return(true)
        allow(Settings::UserExperience).to receive(:public).and_return(true)
      end

      it "hides members-only articles from signed-out readers" do
        expect(described_class.readable?(article, nil)).to be(false)
      end

      it "shows members-only articles to members" do
        expect(described_class.readable?(article, create(:user))).to be(true)
      end

      it "shows public articles to everyone" do
        article.update!(access_override: "public")
        expect(described_class.readable?(article, nil)).to be(true)
      end

      it "keeps subscriber articles from plain members but not from the author" do
        article.update!(access_override: "subscribers")
        expect(described_class.readable?(article, create(:user))).to be(false)
        expect(described_class.readable?(article, author)).to be(true)
        subscriber = create(:user)
        subscriber.add_role(:base_subscriber)
        expect(described_class.readable?(article, subscriber)).to be(true)
      end
    end
  end

  describe "restricted tags" do
    before { news.update!(restricted: true) }

    it "stops other authors from adding the tag" do
      article = build(:article, user: author, tags: "news")
      expect(article).not_to be_valid
      expect(article.errors[:tag_list].join).to include("#news")
    end

    it "allows admins" do
      author.add_role(:admin)
      expect(build(:article, user: author, tags: "news")).to be_valid
    end

    it "allows tag contributors and moderators" do
      author.add_role(:tag_contributor, news)
      expect(build(:article, user: author, tags: "news")).to be_valid
      other = create(:user)
      other.add_role(:tag_moderator, news)
      expect(build(:article, user: other, tags: "news")).to be_valid
    end

    it "allows users with a role the tag lists" do
      news.update!(allowed_role_names: ["trusted"])
      author.add_role(:trusted)
      expect(build(:article, user: author, tags: "news")).to be_valid
    end

    it "leaves articles that already have the tag alone" do
      news.update!(restricted: false)
      article = article_with(tags: "news")
      news.update!(restricted: true)
      article.title = "Edited title"
      expect(article).to be_valid
    end
  end
end
