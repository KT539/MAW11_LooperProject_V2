# used AI to implement a db connection per thread, instead of a single global db connection
class Database
  THREAD_KEY = :looper_db_connection
  SETTINGS = %w[DB_HOST DB_USERNAME DB_PASSWORD DB_DATABASE].freeze # freezes the 4 .env variables we need

  # executed once on launch
  def initialize
    SETTINGS.each { |name| ENV.fetch(name) } # reads the variables and checks they exist
  end

  # the 3 methods used by the models ; each finds the connection of the current thread, and relays it the call from the model
  def prepare(sql)
    connection.prepare(sql)
  end

  def query(sql)
    connection.query(sql)
  end

  def last_id
    connection.last_id
  end

  # cleans up dead connections : MariaDB automatically kills inactive connections after 8 hours
  def ensure_connected!
    client = Thread.current[THREAD_KEY]
    # if the thread doesn't have a connection yet, if that connection is already closed, or if it's still active, return and do nothing
    if client.nil? || client.closed? || alive?(client)
      return
    end

    # properly closes a connection killed by MariaDB and empties the thread
    client.close
    Thread.current[THREAD_KEY] = nil
  end

  private

  # if the current thread is empty or closed, opens a new connection
  def connection
    client = Thread.current[THREAD_KEY]
    if client.nil? || client.closed?
      client = connect
      Thread.current[THREAD_KEY] = client
    end
    client
  end

  # checks if the server is alive with a ping ; if the server returns an error, catches that error and returns false instead
  def alive?(client)
    client.ping
  rescue Mysql2::Error
    return false
  end

  # opens a new connection with the settings of the .env file
  def connect
    Mysql2::Client.new(
      host: ENV.fetch('DB_HOST'),
      username: ENV.fetch('DB_USERNAME'),
      password: ENV.fetch('DB_PASSWORD'),
      database: ENV.fetch('DB_DATABASE')
    )
  end
end

# Rack Middleware, from Claude
class DatabaseConnection
  # app is the next Rack application in the chain
  def initialize(app)
    @app = app
  end

  # replaces a dead connection before each request, then passes the request on
  def call(env)
    DB.ensure_connected!
    @app.call(env)
  end
end

# DB is now a Database object : for each call, DB sends the SQL query to the connection thread that asked for it
DB = Database.new
