class FormsController < ParentController
  get '/exercises' do
    @forms_by_status = Form.all.group_by { |form| form.status }
    erb :'exercises/index.html'
  end

  get '/exercises/new' do
    erb :'exercises/new.html'
  end

  get '/exercises/answering' do
    @answering_forms = Form.all.select { |form| form.answering? }
    erb :'exercises/answering.html'
  end

  # Conserve les liens présents dans les onglets ouverts avant le renommage.
  get '/exercises/:form_id/input' do
    redirect "/exercises/#{params[:form_id]}/takes/new", 301
  end

  get '/exercises/:form_id/takes/new' do
    form = find_form_with_status!('Answering', message: 'This exercise is closed for submissions.')
    render_take_form(form)
  end

  post '/exercises/:form_id/takes' do
    form = find_form_with_status!('Answering', message: 'This exercise is closed for submissions.')

    values = params['answers'] || {}
    Answer.create_for_form(form.id, values)
    redirect '/'
  rescue ValidationError => error
    render_take_form(form, values: values, error: error)
  end

  get '/exercises/:form_id/results' do
    @form = find_form_with_status!('Answering', 'Closed')
    @form_id = @form.id
    @fields = @form.fields
    @result_rows = @form.result_rows
    erb :'results/index.html'
  end

  get '/exercises/:form_id/results/fields/:field_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    @field = find_field!(@form)
    @form_id = @form.id
    @answer_rows = @form.result_rows.filter_map do |take|
      answer = take[:answers][@field.id]
      { take_id: take[:id], date: take[:date], answer: answer } if answer
    end
    erb :'results/field.html'
  end

  get '/exercises/:form_id/takes/:take_id/edit' do
    @form = find_form!
    halt 404, 'This exercise is closed for editing.' unless @form.answering?

    take_id = params[:take_id].to_s
    halt 404, 'Take not found.' unless take_id.match?(/\A\d+\z/)

    take = find_take(@form, take_id)
    halt 404, 'Take not found.' unless take

    render_take_form(@form, take: take)
  end

  post '/exercises/:form_id/takes/:take_id/update' do
    form = find_form!
    halt 404, 'This exercise is closed for editing.' unless form.answering?

    take_id = params[:take_id].to_s
    halt 404, 'Take not found.' unless take_id.match?(/\A\d+\z/)

    values = params['answers'] || {}
    Answer.update_take(form.id, take_id, values)
    redirect "/exercises/#{form.id}/takes/#{take_id}"
  rescue ValidationError => error
    current_form = Form.find(form.id)
    take = find_take(current_form, take_id) if current_form&.answering?
    raise unless take

    render_take_form(current_form, take: take, values: values, error: error)
  end

  get '/exercises/:form_id/takes/:take_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    take_id = params[:take_id].to_s
    halt 404, 'Take not found.' unless take_id.match?(/\A\d+\z/)

    @take = find_take(@form, take_id)
    halt 404, 'Take not found.' unless @take

    @form_id = @form.id
    @fields = @form.fields
    erb :'takes/show.html'
  end

  post '/exercises' do
    exercise = params['exercise']
    @exercise_title = exercise['title'] if exercise.is_a?(Hash)
    form = Form.create(@exercise_title)
    redirect "/exercises/#{form.id}/fields"
  rescue ValidationError => error
    render_validation_error(error, :'exercises/new.html')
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

  post '/exercises/:form_id/close' do
    form = find_form_with_status!('Answering')
    form.update_status('Closed')
    redirect '/exercises'
  end

  private

  def find_take(form, take_id)
    form.result_rows.find { |row| row[:id].to_s == take_id }
  end

  def render_take_form(form, take: nil, values: nil, error: nil)
    @form = form
    @form_id = form.id
    @take = take
    @fields = form.fields
    @answer_values = values.is_a?(Hash) ? values : {}
    if values.nil? && take
      @answer_values = @fields.to_h do |field|
        answer = take[:answers][field.id]
        value = field.single_line_list? ? answer&.list_values(field.nb_input) : answer&.answer_content
        [field.id.to_s, value]
      end
    end

    @list_text_limits = @fields.select(&:single_line_list?).to_h do |field|
      [field.id, Answer.list_text_limit(field.nb_input)]
    end
    @list_errors = {}
    template = take ? :'takes/edit.html' : :'takes/new.html'

    if error.is_a?(Answer::ListLengthError)
      @list_errors = error.overflows.transform_values do |excess|
        characters = excess == 1 ? 'character' : 'characters'
        "Remove #{excess} #{characters} from this list. The 2,000-character limit includes labels and separators."
      end
      status 422
    elsif error
      return render_validation_error(error, template)
    end

    erb template
  end
end
