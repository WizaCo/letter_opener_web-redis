# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name          = 'letter_opener_web-redis'
  spec.version       = '1.0.0'
  spec.authors       = ['Adnan Ali']
  spec.email         = ['adnan.ali@gmail.com']

  spec.summary       = 'Redis storage backend for letter_opener_web'
  spec.description   = 'Provides Redis-based storage for letter_opener_web, enabling multi-instance deployments and shared email viewing across application servers.'
  spec.homepage      = 'https://github.com/WizaCo/letter_opener_web-redis'
  spec.license       = 'MIT'

  spec.required_ruby_version = '>= 3.1.0'

  spec.files = Dir['lib/**/*', 'README.md', 'LICENSE']
  spec.require_paths = ['lib']

  spec.add_dependency 'letter_opener_web', '~> 3.0'
  spec.add_dependency 'redis', '>= 4.0'

  spec.add_development_dependency 'rspec', '~> 3.0'
  spec.add_development_dependency 'rubocop', '~> 1.0'
end
