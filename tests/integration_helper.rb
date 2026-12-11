# Sinatra's test mode accepts requests from the example.org host used by Rack::Test.
ENV['APP_ENV'] = 'test'

require 'minitest/autorun'
# Doit être chargé avant mysql2, sinon la libssl du système entre en conflit avec celle de Ruby.
require 'openssl'
require 'rack'
require 'rack/test'
require 'dotenv'
require 'mysql2'

ROOT_FOLDER = File.expand_path('..', __dir__)

# Les tests d'intégration utilisent une base séparée, recréée à chaque lancement,
# pour ne jamais toucher aux données de la base de développement.
Dotenv.load(File.join(ROOT_FOLDER, '.env'))
TEST_DATABASE = ENV.fetch('TEST_DB_DATABASE', "#{ENV.fetch('DB_DATABASE')}_test")
abort "La base de test doit se terminer par _test (reçu : #{TEST_DATABASE})." unless TEST_DATABASE.end_with?('_test')

# The application client reads this variable to connect to the test database.
ENV['DB_DATABASE'] = TEST_DATABASE

# Recreates the schema in the dedicated test database from the project's SQL file.
def create_test_database
  schema = File.read(File.join(ROOT_FOLDER, 'docs/db/db_create.sql'))
  # Also replaces the database name targeted by DROP DATABASE at the top of the script.
  schema = schema.gsub('MAW11_Looper_RGK', TEST_DATABASE)

  client = Mysql2::Client.new(
    host: ENV.fetch('DB_HOST'),
    username: ENV.fetch('DB_USERNAME'),
    password: ENV.fetch('DB_PASSWORD')
  )
  # Splits the file at statement-ending semicolons and executes each nonempty statement.
  schema.split(/;\s*$/).map(&:strip).reject(&:empty?).each { |statement| client.query(statement) }
  client.close
end

create_test_database

# Charge l'application exactement comme en production (config.ru).
APP = Rack::Builder.parse_file(File.join(ROOT_FOLDER, 'config.ru'))

# Provides Rack::Test HTTP methods and a freshly cleared database for each scenario.
class IntegrationTest < Minitest::Test
  include Rack::Test::Methods

  # Returns the application that Rack::Test calls for each request.
  def app
    APP
  end

  # Clears all three tables before each scenario and then re-enables constraints.
  def setup
    DB.query('SET FOREIGN_KEY_CHECKS = 0')
    # TRUNCATE resets the IDs. Foreign-key checks are temporarily disabled to clear the tables.
    %w[answers fields forms].each { |table| DB.query("TRUNCATE TABLE #{table}") }
    DB.query('SET FOREIGN_KEY_CHECKS = 1')
  end

  private

  # Creates an exercise and reloads it with its current question count.
  #
  # @param name [String] Title of the test exercise.
  # @param status [String] Expected status after setup.
  # @param field_labels [Array<String>] Labels for single-line test questions.
  def create_form(name, status = 'Building', field_labels = [])
    form = Form.create(name)
    # Each fixture label becomes one question with a single input.
    field_labels.each { |label| Field.create(label, 'single_line', form.id) }
    form.update_status(status) unless status == 'Building'
    Form.find(form.id)
  end

  # Returns the number of rows in a table in the test database.
  #
  # @param table [String] Table name supplied by the test scenario.
  def count(table)
    DB.query("SELECT COUNT(*) AS total FROM #{table}").first['total']
  end
end
