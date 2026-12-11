# Loads Minitest and runs the model tests automatically.
require 'minitest/autorun'

# Loads the rules and models without opening a MySQL connection.
require_relative '../backend/config/constants'

require_relative '../backend/models/validation_error'
require_relative '../backend/models/form'
require_relative '../backend/models/field'
require_relative '../backend/models/answer'