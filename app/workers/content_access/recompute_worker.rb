module ContentAccess
  # cubesat.dev fork: recompute stored access levels after an admin changes a rule
  # or the site default. See FORK.md.
  class RecomputeWorker
    include Sidekiq::Job

    sidekiq_options queue: :low_priority, retry: 5

    # @param subject_type [String, nil] "Tag", "User" or "Organization"; nil means every article
    # @param subject_id [Integer, nil]
    def perform(subject_type = nil, subject_id = nil)
      scope = subject_type ? ContentAccessRule.articles_for(subject_type, subject_id) : Article.all
      scope.includes(:tags).find_each do |article|
        ContentAccess.refresh!(article)
      end
    end
  end
end
