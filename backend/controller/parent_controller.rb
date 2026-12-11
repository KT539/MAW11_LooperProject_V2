class ParentController < Sinatra::Base
  set :views, VIEWS_FOLDER
  set :static, false
  set :show_exceptions, false

  before do
    path = request.path_info
    next if path.start_with?('/assets/')

    clean_path = path.gsub(%r{\.[^/]*\z}, '')
    next if clean_path == path

    clean_path = '/' if clean_path.empty? || clean_path == '/index'
    clean_path += "?#{request.query_string}" unless request.query_string.empty?

    redirect clean_path, (request.get? || request.head? ? 301 : 308)
  end

  error ValidationError do
    render_validation_error(env.fetch('sinatra.error'))
  end

  def render_validation_error(error, template = :'error422.html')
    @validation_message = error.message
    status 422
    erb template
  end

  def h(value)
    Rack::Utils.escape_html(value.to_s)
  end

  def format_local_datetime(datetime)
    offset = datetime.strftime('%:::z').sub(/\A([+-])0/, '\1')
    "#{datetime.strftime('%Y-%m-%d %H:%M:%S')} UTC#{offset}"
  end

  def find_form!
    form_id = params[:form_id].to_s
    halt 404, 'Exercice introuvable.' unless form_id.match?(/\A\d+\z/)

    form = Form.find(form_id)
    halt 404, 'Exercice introuvable.' unless form
    form
  end

  # sends a 404 error if the exercise isn't in an authorized status
  def find_form_with_status!(*statuses, message: 'Exercice introuvable.')
    form = find_form!
    halt 404, message unless statuses.include?(form.status)
    form
  end

  def find_field!(form)
    field_id = params[:field_id].to_s
    halt 404, 'Champ introuvable.' unless field_id.match?(/\A\d+\z/)

    field = Field.find(field_id, form.id)
    halt 404, 'Champ introuvable.' unless field
    field
  end

  not_found do
    status 404
    erb :'error404.html'
  end

  error 500 do
    status 500
    erb :'error500.html'
  end
end

