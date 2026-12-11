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
  rescue Answer::ListLengthError => error
    status 422
    render_answer_form(form, values: values, overflows: error.overflows)
  end

  get '/exercises/:form_id/results' do
    @form = find_form!
    @form_id = @form.id
    @fields = @form.fields
    @result_rows = @form.result_rows
    erb :'results.html'
  end

  get '/exercises/:form_id/results/fields/:field_id' do
    @form = find_form!
    @field = find_field!(@form)
    @form_id = @form.id
    @answer_rows = @form.result_rows.filter_map do |attempt|
      answer = attempt[:answers][@field.id]
      { attempt_id: attempt[:id], answer: answer } if answer
    end
    erb :'field_results.html'
  end

  get '/exercises/:form_id/results/:attempt_id/edit' do
    @form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless @form.answering?

    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    render_answer_form(@form, attempt: find_attempt!(@form, attempt_id))
  end

  post '/exercises/:form_id/results/:attempt_id/edit' do
    form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless form.answering?

    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    values = params['answers'] || {}
    Answer.update_attempt(form.id, attempt_id, values)
    redirect "/exercises/#{form.id}/results/#{attempt_id}"
  rescue Answer::ListLengthError => error
    attempt = find_attempt!(form, attempt_id)
    status 422
    render_answer_form(form, attempt: attempt, values: values, overflows: error.overflows)
  end

  get '/exercises/:form_id/results/:attempt_id' do
    @form = find_form!
    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    @attempt = find_attempt!(@form, attempt_id)
    @form_id = @form.id
    @fields = @form.fields
    erb :'attempt_results.html'
  end

  post '/traitement' do
    title = params.dig('exercise', 'title')
    form = Form.create(title)
    redirect "/exercises/#{form.id}/fields"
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

  def find_attempt!(form, attempt_id)
    attempt = form.result_rows.find { |row| row[:id].to_s == attempt_id }
    halt 404, 'Tentative introuvable.' unless attempt
    attempt
  end

  def render_answer_form(form, attempt: nil, values: nil, overflows: {})
    @form = form
    @form_id = form.id
    @attempt = attempt
    @fields = form.fields
    @answer_values = values || @fields.to_h do |field|
      answer = attempt&.dig(:answers, field.id)
      value = field.single_line_list? ? answer&.list_values(field.nb_input) : answer&.answer_content
      [field.id.to_s, value]
    end
    @list_text_limits = @fields.select(&:single_line_list?).to_h do |field|
      [field.id, Answer.list_text_limit(field.nb_input)]
    end
    @list_errors = overflows.transform_values do |excess|
      characters = excess == 1 ? 'caractère' : 'caractères'
      "Retirez #{excess} #{characters} de cette liste. La limite de 2 000 caractères inclut les repères et les séparateurs."
    end

    erb(attempt ? :'answer_update.html' : :'fulfillments_new.html')
  end
end
