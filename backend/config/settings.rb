# Legacy Sinatra settings file kept in the repository.
# The current config.ru does not load it. The corresponding active settings
# are defined in ParentController, which the route controllers inherit from.
# If loaded in a Sinatra context, views would set the ERB template directory.
set :views, VIEWS_FOLDER
# static false would disable Sinatra's own static file handling.
# Rack::Static is currently configured in config.ru to serve /assets.
set :static, false
