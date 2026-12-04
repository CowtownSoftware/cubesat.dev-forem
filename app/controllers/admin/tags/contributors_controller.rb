module Admin
  module Tags
    # cubesat.dev fork: members allowed to post with a restricted tag. See FORK.md.
    class ContributorsController < Admin::ApplicationController
      def authorization_resource
        Tag
      end

      after_action only: %i[create destroy] do
        Audit::Logger.log(:moderator, current_user, params.dup)
      end

      def create
        tag = Tag.find(params[:tag_id])
        username = params.dig(:tag, :username).to_s.strip.delete_prefix("@")
        user = User.find_by(username: username)
        if user
          user.add_role(:tag_contributor, tag)
          flash[:success] = I18n.t("admin.tags.contributors.added",
                                   username: user.username, tag: tag.name)
        else
          flash[:error] = I18n.t("admin.tags.moderators_controller.not_found", username: username)
        end
        redirect_to edit_admin_tag_path(tag.id)
      end

      def destroy
        tag = Tag.find(params[:tag_id])
        user = User.find(params[:id])
        user.remove_role(:tag_contributor, tag)
        flash[:success] = I18n.t("admin.tags.contributors.removed",
                                 username: user.username, tag: tag.name)
        redirect_to edit_admin_tag_path(tag.id)
      end
    end
  end
end
