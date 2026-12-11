class FormsController < ParentController
  get '/exercises' do
    @forms_by_status = Form.all.group_by { |form| form.status }
    erb :'exercises.html'
  end

  get '/exercises/new' do
    erb :'new.html'
  end

  get '/exercises/answering' do
    @answering_forms = Form.all.select { |form| form.answering? }
    erb :'answering.html'
  end

  # Conserve les liens présents dans les onglets ouverts avant le renommage.
  get '/exercises/:form_id/input' do
    redirect "/exercises/#{params[:form_id]}/fulfillments/new", 301
  end

  get '/exercises/:form_id/fulfillments/new' do
    form = find_form_with_status!('Answering', message: 'Exercice indisponible pour les réponses.')
    render_answer_form(form)
  end

  post '/exercises/:form_id/fulfillments' do
    form = find_form_with_status!('Answering', message: 'Exercice indisponible pour les réponses.')

    values = params['answers'] || {}
    Answer.create_for_form(form.id, values)
    redirect '/'
  rescue ValidationError => error
    render_answer_form(form, values: values, error: error)
  end

  get '/exercises/:form_id/results' do
    @form = find_form_with_status!('Answering', 'Closed')
    @form_id = @form.id
    @fields = @form.fields
    @result_rows = @form.result_rows
    erb :'results.html'
  end

  get '/exercises/:form_id/results/fields/:field_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    @field = find_field!(@form)
    @form_id = @form.id
    @answer_rows = @form.result_rows.filter_map do |attempt|
      answer = attempt[:answers][@field.id]
      { attempt_id: attempt[:id], date: attempt[:date], answer: answer } if answer
    end
    erb :'field_results.html'
  end

  get '/exercises/:form_id/results/:attempt_id/edit' do
    @form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless @form.answering?

    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    attempt = find_attempt(@form, attempt_id)
    halt 404, 'Tentative introuvable.' unless attempt

    render_answer_form(@form, attempt: attempt)
  end

  post '/exercises/:form_id/results/:attempt_id/edit' do
    form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless form.answering?

    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    values = params['answers'] || {}
    Answer.update_attempt(form.id, attempt_id, values)
    redirect "/exercises/#{form.id}/results/#{attempt_id}"
  rescue ValidationError => error
    current_form = Form.find(form.id)
    attempt = find_attempt(current_form, attempt_id) if current_form&.answering?
    raise unless attempt

    render_answer_form(current_form, attempt: attempt, values: values, error: error)
  end

  get '/exercises/:form_id/results/:attempt_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    @attempt = find_attempt(@form, attempt_id)
    halt 404, 'Tentative introuvable.' unless @attempt

    @form_id = @form.id
    @fields = @form.fields
    erb :'attempt_results.html'
  end

  post '/traitement' do
    exercise = params['exercise']
    @exercise_title = exercise['title'] if exercise.is_a?(Hash)
    form = Form.create(@exercise_title)
    redirect "/exercises/#{form.id}/fields"
  rescue ValidationError => error
    render_validation_error(error, :'new.html')
  end

  post '/exercises/:form_id/complete' do
    form = find_form_with_status!('Building')
    form.complete
    redirect '/exercises'
  end

  post '/exercises/:form_id/delete' do
    form = find_form_with_status!('Building', 'Closed')
    form.delete
    redirect '/exercises'
  end

  post '/exercises/:form_id/closed' do
    form = find_form_with_status!('Answering')
    form.update_status('Closed')
    redirect '/exercises'
  end

  private

  def find_attempt(form, attempt_id)
    form.result_rows.find { |row| row[:id].to_s == attempt_id }
  end

  def render_answer_form(form, attempt: nil, values: nil, error: nil)
    @form = form
    @form_id = form.id
    @attempt = attempt
    @fields = form.fields
    @answer_values = values.is_a?(Hash) ? values : {}
    if values.nil? && attempt
      @answer_values = @fields.to_h do |field|
        answer = attempt[:answers][field.id]
        value = field.single_line_list? ? answer&.list_values(field.nb_input) : answer&.answer_content
        [field.id.to_s, value]
      end
    end

    @list_text_limits = @fields.select(&:single_line_list?).to_h do |field|
      [field.id, Answer.list_text_limit(field.nb_input)]
    end
    @list_errors = {}
    template = attempt ? :'answer_update.html' : :'fulfillments_new.html'

    if error.is_a?(Answer::ListLengthError)
      @list_errors = error.overflows.transform_values do |excess|
        characters = excess == 1 ? 'caractère' : 'caractères'
        "Retirez #{excess} #{characters} de cette liste. La limite de 2 000 caractères inclut les repères et les séparateurs."
      end
      status 422
    elsif error
      return render_validation_error(error, template)
    end

    erb template
  end
end
