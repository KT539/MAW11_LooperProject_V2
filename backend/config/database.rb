# MySQL connection opened when config.ru loads the project.
# DB is the constant used directly by the models to prepare and execute SQL queries.
# This file creates neither the tables nor the demonstration data.
# Mysql2::Client.new constructs the client with the four options below.
DB = Mysql2::Client.new(
  # DB_HOST specifies the MySQL server address, for example localhost.
  # ENV.fetch reads the variable and raises KeyError if it is missing rather than returning nil.
  host: ENV.fetch('DB_HOST'),
  # DB_USERNAME identifies the MySQL account used to connect to the database.
  username: ENV.fetch('DB_USERNAME'),
  # DB_PASSWORD provides that account's password from the environment.
  password: ENV.fetch('DB_PASSWORD'),
  # DB_DATABASE identifies the existing database in which queries will run.
  database: ENV.fetch('DB_DATABASE')
)


