require_relative "lib/sendified/version"

Gem::Specification.new do |spec|
  spec.name = "sendified"
  spec.version = Sendified::VERSION
  spec.authors = ["Ingreio"]
  spec.summary = "Sendified email, push and webhook SDK"
  spec.homepage = "https://www.sendified.com/docs"
  spec.metadata = { "source_code_uri" => "https://github.com/ingreio/sendified-ruby" }
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"
  spec.files = Dir["lib/**/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]
end
