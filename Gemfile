# Registry Bundler uses to fetch the project's dependencies.
source 'https://rubygems.org'

# Minimum Ruby version supported by this project.
ruby '>= 3.3'

# Sinatra routes HTTP requests and renders ERB templates.
gem 'sinatra', '~> 4.2'
# mysql2 lets models query MySQL through prepared statements.
gem 'mysql2',  '~> 0.5'
# dotenv loads local settings from the .env file.
gem 'dotenv',  '~> 3.2'
# Puma handles requests, and Rackup starts the application defined in config.ru.
gem 'puma'
gem 'rackup',  '~> 2.3'

# Development tool that restarts the server when watched files change.
group :development do
  gem 'rerun'
end

# Minitest provides assertions and test doubles. Rack::Test calls the app without a network server.
group :test do
  gem 'minitest'
  gem 'minitest-mock'
  gem 'rack-test'
end