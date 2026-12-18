class ParentController < Sinatra::Base
  set :views, VIEWS_FOLDER
  set :static, false
  set :show_exceptions, false

  helpers ViewHelpers

  # texts of the error page, for each status code it can show
  ERROR_PAGES = {
    404 => {
      title: 'Page introuvable',
      intro: "Il semblerait qu'il y ait une erreur de chemin :",
      advice: "Vérifiez que l'adresse que vous cherchiez est correcte, ou revenez au point de départ."
    },
    422 => {
      title: 'Données invalides',
      intro: "Une donnée n'est pas valide :",
      advice: 'Vérifiez les données entrées.'
    },
    500 => {
      title: 'Erreur serveur',
      intro: 'Une erreur est survenue :',
      advice: 'Veuillez réessayer. Si le problème persiste, veuillez revenir plus tard.'
    }
  }.freeze

  # redirects the old addresses ending with an extension (for example: /exercises.html) to the same address without it
  before do
    path = request.path_info
    clean_path = path.gsub(%r{\.[^/]*\z}, '')
    next if clean_path == path

    clean_path = '/' if clean_path.empty? || clean_path == '/index'
    clean_path += "?#{request.query_string}" unless request.query_string.empty?

    redirect clean_path, (request.get? || request.head? ? 301 : 308)
  end

  # shows the validation message and a link back to the page the user came from
  error ValidationError do
    render_validation_error(env.fetch('sinatra.error'))
  end

  # without a template, shows the 422 error page ; with one, shows that page again with the message above its form
  def render_validation_error(error, template = nil)
    return render_error_page(422, error.message) unless template

    @validation_message = error.message
    status 422
    erb template
  end

  def render_error_page(status_code, message)
    status status_code
    @status_code = status_code
    @error_page = ERROR_PAGES.fetch(status_code)
    @error_message = message
    @back_path = referer_path
    erb :'error.html'
  end

  # returns the path of the previous page only if it is on this website, so the link can't lead elsewhere (!from Claude!)
  def referer_path
    uri = URI.parse(request.referer.to_s)
    uri.path if uri.host == request.host && uri.path&.start_with?('/')
  rescue URI::InvalidURIError
    nil
  end

  # returns the id given in the URL, or sends a 404 error if it isn't a number
  def id_param!(name, message)
    id = params[name].to_s
    halt 404, message unless id.match?(/\A\d+\z/)
    id
  end

  def find_form!
    form = Form.find(id_param!(:form_id, 'Exercice introuvable.'))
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
    field = Field.find(id_param!(:field_id, 'Champ introuvable.'), form.id)
    halt 404, 'Champ introuvable.' unless field
    field
  end

  # shows the message given to halt 404 (e.g. 'Exercice introuvable.'), or a generic one for an unknown address
  not_found do
    halt_message = response.body.is_a?(Array) ? response.body.join : ''
    render_error_page(404, halt_message.empty? ? "La page demandée n'existe pas." : halt_message)
  end

  # the technical details of the error are never shown to the user
  error 500 do
    render_error_page(500, 'Une erreur inattendue est survenue sur le serveur.')
  end
end

