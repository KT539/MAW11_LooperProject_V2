# Shared controller for all application pages.
# This class uses Sinatra::Base and shares its methods with FormsController,
# FieldsController and PagesController through inheritance.
# It centralizes settings, checked lookups and error responses.
class ParentController < Sinatra::Base
  # The .erb files are looked up in the directory specified by VIEWS_FOLDER.
  set :views, VIEWS_FOLDER
  # CSS files and images are served by Rack::Static in config.ru.
  set :static, false
  # Exceptions must not display Sinatra's detailed technical error page.
  set :show_exceptions, false

  # Sinatra runs this block before processing this controller's routes.
  # It keeps URLs free of extensions while still accepting old links.
  before do
    # path_info contains the path without the parameters after the question mark.
    path = request.path_info
    # Static resources keep their extensions, for example style.css.
    # next exits only this before block, allowing request processing to continue.
    next if path.start_with?('/assets/')

    # The regular expression matches a dot followed by characters through the end
    # of the last path segment. gsub removes this suffix to produce the clean URL.
    # \z requires the end of the string and [^/]* prevents crossing into another segment.
    clean_path = path.gsub(%r{\.[^/]*\z}, '')
    # An already clean URL continues to its route without a redirect.
    next if clean_path == path

    # The old /index.html becomes /index after cleaning, then maps to the home page.
    clean_path = '/' if clean_path.empty? || clean_path == '/index'
    # The query string is appended unchanged when one is present.
    clean_path += "?#{request.query_string}" unless request.query_string.empty?

    # The ternary expression selects 301 for GET or HEAD requests and 308 otherwise.
    # A 308 response asks the browser to preserve the HTTP method and submitted data.
    # redirect stops the current processing and tells the browser the new URL.
    redirect clean_path, (request.get? || request.head? ? 301 : 308)
  end

  # This block catches model validation errors that propagate out of the models
  # without being handled more specifically within the route.
  error ValidationError do
    # 422 indicates that the request was understood but its data was rejected.
    status 422
    # The error view is a generic HTML page rather than the original form.
    erb :'error422.html'
  end

  # The value argument is intended to be inserted into HTML by a view.
  # to_s also handles nil and numbers. escape_html converts sensitive HTML characters
  # to entities so the text is not interpreted as markup.
  # The escaped string is returned without changing the value stored in the database.
  def h(value)
    Rack::Utils.escape_html(value.to_s)
  end

  # datetime is the answer's date and time object, usually a Time instance.
  # The method returns readable text with the offset carried by that object.
  # It does not shift the time, convert the time zone or change the database.
  def format_local_datetime(datetime)
    # %:::z produces the UTC offset with the necessary precision, for example +01
    # or +05:30. sub removes the leading zero after the sign to display +1 or +5:30.
    # The ([+-]) capture is reused by \1 in the replacement string.
    offset = datetime.strftime('%:::z').sub(/\A([+-])0/, '\1')
    # Interpolation combines the formatted date and offset into one string.
    "#{datetime.strftime('%Y-%m-%d %H:%M:%S')} UTC#{offset}"
  end

  # There is no explicit argument, the identifier comes from params[:form_id].
  # Sinatra fills this parameter from the :form_id segment of the requested route.
  # The method returns the matching Form model or stops the request with a 404.
  # The ! is a naming convention here, the actual interruption is triggered by halt.
  def find_form!
    # to_s also turns a missing value into an empty string, rejected immediately below.
    form_id = params[:form_id].to_s
    # \A and \z require a match over the whole string, while \d+ requires digits.
    # unless means processing stops when this check is false.
    halt 404, 'Exercice introuvable.' unless form_id.match?(/\A\d+\z/)

    # The model runs the SQL query and returns nil if the identifier cannot be found.
    form = Form.find(form_id)
    halt 404, 'Exercice introuvable.' unless form
    # In Ruby, the final expression is returned without an explicit return statement.
    form
  end

  # statuses receives one or more allowed statuses through the *statuses parameter.
  # message is a keyword argument used as the halt response body when the status is rejected.
  # The exercise is first looked up normally, then its status is checked against the list.
  # The result is the same Form model or an HTTP 404 interruption.
  def find_form_with_status!(*statuses, message: 'Exercice introuvable.')
    form = find_form!
    halt 404, message unless statuses.include?(form.status)
    form
  end

  # form is the exercise already found, to which the question must belong.
  # The question identifier comes from params[:field_id], supplied by the route.
  # Returns a matching Field model or stops the request with HTTP status 404.
  def find_field!(form)
    field_id = params[:field_id].to_s
    halt 404, 'Champ introuvable.' unless field_id.match?(/\A\d+\z/)

    # The lookup uses both IDs to reject a question belonging to another exercise.
    field = Field.find(field_id, form.id)
    halt 404, 'Champ introuvable.' unless field
    field
  end

  # A missing route or a 404 response is presented with the designated template.
  # No specific parameter is needed to render this page.
  not_found do
    status 404
    erb :'error404.html'
  end

  # The 500 error block presents the dedicated server error page when an error of
  # that type reaches Sinatra. It does not repair the operation that failed.
  error 500 do
    status 500
    erb :'error500.html'
  end
end

