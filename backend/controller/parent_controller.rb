class ParentController < Sinatra::Base
  set :views, VIEWS_FOLDER
  set :static, false
  set :show_exceptions, false

  helpers ViewHelpers

  before do
    path = request.path_info
    next if path.start_with?('/assets/')

    clean_path = path.gsub(%r{\.[^/]*\z}, '')
    next if clean_path == path

    clean_path = '/' if clean_path.empty? || clean_path == '/index'
    clean_path += "?#{request.query_string}" unless request.query_string.empty?

    redirect clean_path, (request.get? || request.head? ? 301 : 308)
  end

  # shows the validation message and a link back to the page the user came from
  error ValidationError do
    @back_path = referer_path
    render_validation_error(env.fetch('sinatra.error'))
  end

  def render_validation_error(error, template = :'errors/422.html')
    @validation_message = error.message
    status 422
    erb template
  end

  # returns the path of the previous page only if it is on this website, so the link can't lead elsewhere (!from Claude!)
  def referer_path
    uri = URI.parse(request.referer.to_s)
    uri.path if uri.host == request.host && uri.path&.start_with?('/')
  rescue URI::InvalidURIError
    nil
  end

  def find_form!
    form_id = params[:form_id].to_s
    halt 404, 'Exercise not found.' unless form_id.match?(/\A\d+\z/)

    form = Form.find(form_id)
    halt 404, 'Exercise not found.' unless form
    form
  end

  # sends a 404 error if the exercise isn't in an authorized status
  def find_form_with_status!(*statuses, message: 'Exercise not found.')
    form = find_form!
    halt 404, message unless statuses.include?(form.status)
    form
  end

  def find_field!(form)
    field_id = params[:field_id].to_s
    halt 404, 'Question not found.' unless field_id.match?(/\A\d+\z/)

    field = Field.find(field_id, form.id)
    halt 404, 'Question not found.' unless field
    field
  end

  # shows the message given to halt 404 (e.g. 'Exercise not found.'), or a generic one for an unknown address
  not_found do
    status 404
    halt_message = response.body.is_a?(Array) ? response.body.join : ''
    @error_message = halt_message.empty? ? 'The requested page does not exist.' : halt_message
    @back_path = referer_path
    erb :'errors/404.html'
  end

  # the technical details of the error are never shown to the user
  error 500 do
    status 500
    @error_message = 'An unexpected server error occurred.'
    @back_path = referer_path
    erb :'errors/500.html'
  end
end

