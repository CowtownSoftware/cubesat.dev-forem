module Admin
  module Tags
    # cubesat.dev fork: who may post with a tag. See FORK.md.
    class ContentAccessController < Admin::ApplicationController
      def authorization_resource
        Tag
      end

      after_action only: %i[update] do
        Audit::Logger.log(:moderator, current_user, params.dup)
      end

      def update
        tag = Tag.find(params[:tag_id])
        roles = Array(params.dig(:tag, :allowed_role_names)).compact_blank & ContentAccess::TAG_POSTING_ROLES
        if tag.update(restricted: params.dig(:tag, :restricted) == "1", allowed_role_names: roles)
          flash[:success] = I18n.t("admin.tags.content_access.updated",
                                   tag: tag.name)
        else
          flash[:error] = I18n.t("errors.messages.general", errors: tag.errors_as_sentence)
        end
        redirect_to edit_admin_tag_path(tag.id)
      end
    end
  end
end
