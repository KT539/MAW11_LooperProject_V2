# Entry point read by Rack when the application starts with rackup.
# The require calls load the libraries needed before loading the project files.
# Bundler selects the gems from the Gemfile, then dotenv loads variables from .env.
require 'bundler/setup'
require 'dotenv/load'
# The modular version of Sinatra lets the application define separate controllers.
require 'sinatra/base'
# mysql2 provides the client that executes the models' SQL queries.
require 'mysql2'

# Relative paths start from this file's directory, even when the startup command
# is run from another location.
# The constants must exist before the connection and views are loaded.
require_relative 'backend/config/constants'
# Loading this file opens the shared DB connection using the environment settings.
require_relative 'backend/config/database'

# The exception is loaded before the models that may raise it.
# The models define the data rules and SQL operations.
require_relative 'backend/models/validation_error'
require_relative 'backend/models/form'
require_relative 'backend/models/field'
require_relative 'backend/models/answer'

# The parent is loaded first because the other controllers inherit from its class.
# Each controller declares its routes when its file is loaded.
require_relative 'backend/controller/parent_controller'
require_relative 'backend/controller/forms_controller'
require_relative 'backend/controller/fields_controller'
require_relative 'backend/controller/pages_controller'

# use adds a step to the Rack chain in the order shown.
# Rack::Static handles /assets URLs using the project's src directory.
# For example, /assets/style.css maps to the file src/assets/style.css.
use Rack::Static, urls: ['/assets'], root: File.expand_path('src', __dir__)
# Requests not handled by the static file server pass through to the controllers.
# A controller mounted as middleware can pass an unrecognized route to the next app.
use FormsController
use FieldsController
# run sets the final application in the chain, here the home page controller.
run PagesController
