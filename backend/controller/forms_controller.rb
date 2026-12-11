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
    @form = find_form_with_status!('Answering', message: 'Exercice indisponible pour les réponses.')

    @form_id = @form.id
    @fields = @form.fields
    erb :'fulfillments_new.html'
  end

  post '/exercises/:form_id/fulfillments' do
    form = find_form_with_status!('Answering', message: 'Exercice indisponible pour les réponses.')

    Answer.create_for_form(form.id, params['answers'] || {})
    redirect '/'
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

    @attempt = @form.result_rows.find { |row| row[:id].to_s == attempt_id }
    halt 404, 'Tentative introuvable.' unless @attempt

    @form_id = @form.id
    @fields = @form.fields
    erb :'answer_update.html'
  end

  post '/exercises/:form_id/results/:attempt_id/edit' do
    form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless form.answering?

    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    Answer.update_attempt(form.id, attempt_id, params['answers'] || {})
    redirect "/exercises/#{form.id}/results/#{attempt_id}"
  end

  get '/exercises/:form_id/results/:attempt_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    @attempt = @form.result_rows.find { |row| row[:id].to_s == attempt_id }
    halt 404, 'Tentative introuvable.' unless @attempt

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
end
