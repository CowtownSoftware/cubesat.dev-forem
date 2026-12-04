# cubesat.dev fork
FactoryBot.define do
  factory :content_access_rule do
    association :subject, factory: :tag
    access_level { "public" }
  end
end
