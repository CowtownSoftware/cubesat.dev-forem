# cubesat.dev fork
FactoryBot.define do
  factory :content_access_rule do
    subject factory: %i[tag]
    access_level { "public" }
  end
end
