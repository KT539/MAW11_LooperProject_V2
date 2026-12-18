class TakesController < ApplicationController
  TAKE_NOT_FOUND_MESSAGE = 'Take not found.'.freeze
  CLOSED_EDIT_MESSAGE = 'This exercise is closed for editing.'.freeze
  CLOSED_SUBMISSION_MESSAGE = 'This exercise is closed for submissions.'.freeze

  # old address of the answer form, kept so that links saved before the renaming still work
  get '/exercises/:form_id/input' do
    redirect "/exercises/#{params[:form_id]}/takes/new", 301
  end

  # form to answer the exercise
  get '/exercises/:form_id/takes/new' do
    form = find_form_with_status!('Answering', message: CLOSED_SUBMISSION_MESSAGE)
    render_take_form(form)
  end

  # saves a new take ; when invalid, shows the form again with the submitted values
  post '/exercises/:form_id/takes' do
    form = find_form_with_status!('Answering', message: CLOSED_SUBMISSION_MESSAGE)

    values = params['answers'] || {}
    Take.create(form.id, values)
    redirect '/'
  rescue ValidationError => error
    render_take_form(form, values: values, error: error)
  end

  # form to edit a take, filled with its answers
  get '/exercises/:form_id/takes/:take_id/edit' do
    form = find_form_with_status!('Answering', message: CLOSED_EDIT_MESSAGE)
    render_take_form(form, take: find_take!(form))
  end

  # saves the edited take ; when invalid, shows the form again with the submitted values
  post '/exercises/:form_id/takes/:take_id/update' do
    form = find_form_with_status!('Answering', message: CLOSED_EDIT_MESSAGE)
    take_id = id_param!(:take_id, TAKE_NOT_FOUND_MESSAGE)

    values = params['answers'] || {}
    Take.update(form.id, take_id, values)
    redirect "/exercises/#{form.id}/takes/#{take_id}"
  rescue ValidationError => error
    current_form = Form.find(form.id)
    take = find_take(current_form, take_id) if current_form&.answering?
    raise unless take

    render_take_form(current_form, take: take, values: values, error: error)
  end

  # answers of one take
  get '/exercises/:form_id/takes/:take_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    @take = find_take!(@form)
    @form_id = @form.id
    @fields = @form.fields
    erb :'takes/show.html'
  end

  private

  # returns the take of this exercise, or nil
  def find_take(form, take_id)
    Take.find(take_id, form.id)
  end

  # returns the take given in the URL, or sends a 404 error if it doesn't exist or belongs to another exercise
  def find_take!(form)
    take = find_take(form, id_param!(:take_id, TAKE_NOT_FOUND_MESSAGE))
    halt 404, TAKE_NOT_FOUND_MESSAGE unless take
    take
  end

  # shows the form to answer (without take) or to edit a take ; values are the submitted answers, shown again after an error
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
      @list_errors = error.field_messages
      status 422
    elsif error
      return render_validation_error(error, template)
    end

    erb template
  end
end
