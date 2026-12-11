# Legacy view helper file, not loaded by the current config.ru.
# The h method actually used by the application is defined in ParentController.
# The helpers block registers methods available to views within a Sinatra context.
helpers do
  # The value argument may be text, a number or nil taken from the data.
  # to_s converts it to a string, then escape_html escapes special HTML characters
  # so user content is displayed as text in the page.
  # This method returns the escaped string and does not change the database.
  def h(value)
    Rack::Utils.escape_html(value.to_s)
  end
end
