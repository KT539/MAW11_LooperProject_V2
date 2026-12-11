# Home page controller, used as the final Rack application in config.ru.
# Inheritance provides the parent's settings, view helpers and error pages.
class PagesController < ParentController
  # GET / displays the home page with no expected path or form parameters.
  # erb turns index.html.erb into HTML sent as the HTTP response body.
  # The controller renders the internal index.html.erb template at the public URL /.
  get '/' do
    erb :'index.html'
  end
end
