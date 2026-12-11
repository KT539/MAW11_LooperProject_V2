# Environnement de test : désactive notamment le filtrage des hôtes de Sinatra (rack-test utilise example.org).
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

# Variable lue par backend/config/database.rb ; dotenv ne l'écrase pas ensuite.
ENV['DB_DATABASE'] = TEST_DATABASE

def create_test_database
  schema = File.read(File.join(ROOT_FOLDER, 'docs/db/db_create.sql'))
  schema = schema.gsub('MAW11_Looper_RGK', TEST_DATABASE)

  client = Mysql2::Client.new(
    host: ENV.fetch('DB_HOST'),
    username: ENV.fetch('DB_USERNAME'),
    password: ENV.fetch('DB_PASSWORD')
  )
  schema.split(/;\s*$/).map(&:strip).reject(&:empty?).each { |statement| client.query(statement) }
  client.close
end

create_test_database

# Charge l'application exactement comme en production (config.ru).
APP = Rack::Builder.parse_file(File.join(ROOT_FOLDER, 'config.ru'))

class IntegrationTest < Minitest::Test
  include Rack::Test::Methods

  def app
    APP
  end

  # Chaque test part d'une base vide.
  def setup
    DB.query('SET FOREIGN_KEY_CHECKS = 0')
    %w[answers takes fields forms].each { |table| DB.query("TRUNCATE TABLE #{table}") }
    DB.query('SET FOREIGN_KEY_CHECKS = 1')
  end

  private

  def create_form(name, status = 'Building', field_labels = [])
    form = Form.create(name)
    field_labels.each { |label| Field.create(label, 'single_line', form.id) }
    form.update_status(status) unless status == 'Building'
    Form.find(form.id)
  end

  def count(table)
    DB.query("SELECT COUNT(*) AS total FROM #{table}").first['total']
  end
end
