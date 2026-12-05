module Settings
  # cubesat.dev fork: site-wide default for ContentAccess. See FORK.md.
  class ContentAccessDefaults < Base
    self.table_name = :settings_content_accesses

    # The level for articles that no rule matches.
    setting :default_access_level, type: :string, default: "members", validates: {
      inclusion: { in: %w[public members subscribers] }
    }
  end
end
