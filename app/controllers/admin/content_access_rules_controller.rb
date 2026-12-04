module Admin
  # cubesat.dev fork: choose which articles are public, members-only or for
  # subscribers. See FORK.md.
  class ContentAccessRulesController < Admin::ApplicationController
    layout "admin"

    after_action only: %i[create update destroy update_default] do
      Audit::Logger.log(:internal, current_user, request.filtered_parameters)
    end

    def index
      @rules = ContentAccessRule.includes(:subject).order(:subject_type, :id).to_a
      @default_level = ContentAccess.default_level_name
      @counts = Article.published.group(:access_level).count
    end

    def create
      subject = find_subject(params.dig(:content_access_rule, :subject_type),
                             params.dig(:content_access_rule, :subject_name))
      unless subject
        flash[:danger] = I18n.t("admin.content_access_rules.not_found")
        return redirect_to admin_content_access_rules_path
      end

      rule = ContentAccessRule.new(subject: subject, access_level: params.dig(:content_access_rule, :access_level))
      if rule.save
        flash[:success] = I18n.t("admin.content_access_rules.created")
      else
        flash[:danger] = rule.errors_as_sentence
      end
      redirect_to admin_content_access_rules_path
    end

    def update
      rule = ContentAccessRule.find(params[:id])
      if rule.update(access_level: params.dig(:content_access_rule, :access_level))
        flash[:success] = I18n.t("admin.content_access_rules.updated")
      else
        flash[:danger] = rule.errors_as_sentence
      end
      redirect_to admin_content_access_rules_path
    end

    def destroy
      ContentAccessRule.find(params[:id]).destroy
      flash[:success] = I18n.t("admin.content_access_rules.deleted")
      redirect_to admin_content_access_rules_path
    end

    def update_default
      if ContentAccess.update_default_level!(params[:default_access_level])
        flash[:success] = I18n.t("admin.content_access_rules.default_updated")
      else
        flash[:danger] = I18n.t("admin.content_access_rules.bad_level")
      end
      redirect_to admin_content_access_rules_path
    end

    private

    def find_subject(type, name)
      name = name.to_s.strip.delete_prefix("#").delete_prefix("@")
      return if name.blank?

      case type
      when "Tag" then Tag.find_by(name: name.downcase)
      when "User" then User.find_by(username: name)
      when "Organization" then Organization.find_by(slug: name)
      end
    end
  end
end
