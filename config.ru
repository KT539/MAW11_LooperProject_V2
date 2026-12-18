require 'bundler/setup'
require 'dotenv/load'
require 'sinatra/base'
require 'mysql2'

require_relative 'backend/config/database'

require_relative 'backend/models/validation_error'
require_relative 'backend/models/form'
require_relative 'backend/models/field'
require_relative 'backend/models/answer'
require_relative 'backend/models/take'

require_relative 'backend/helpers/view_helpers'

require_relative 'backend/controllers/application_controller'
require_relative 'backend/controllers/exercises_controller'
require_relative 'backend/controllers/takes_controller'
require_relative 'backend/controllers/results_controller'
require_relative 'backend/controllers/fields_controller'
require_relative 'backend/controllers/pages_controller'

use Rack::Static, urls: ['/assets'], root: File.expand_path('public', __dir__)
use DatabaseConnection
use ExercisesController
use TakesController
use ResultsController
use FieldsController
run PagesController
