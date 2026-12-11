# Controller for exercise lifecycle, submissions and results.
# It receives HTTP parameters, calls models and prepares data for the views.
# Validation and SQL writes remain in Form, Field and Answer.
# Shared methods are inherited from ParentController.
class FormsController < ParentController
  # GET /exercises displays exercise management with no required parameters.
  get '/exercises' do
    # Form.all reads the exercises. group_by builds a hash grouping models by status.
    # The form block parameter refers to each exercise being visited.
    # The @ variables are available to the view rendered during this request.
    @forms_by_status = Form.all.group_by { |form| form.status }
    # The symbol names exercises.html.erb in the configured directory, independently
    # of the public URL, which has no extension.
    erb :'exercises.html'
  end

  # GET /exercises/new displays an empty form without changing database records.
  # Its submission is handled by the POST /traitement route defined below.
  get '/exercises/new' do
    erb :'new.html'
  end

  # GET /exercises/answering lists only exercises that are open for answers.
  # This route expects neither an identifier nor form data.
  get '/exercises/answering' do
    # select keeps the elements for which answering? returns true.
    # The ? is part of the Ruby method name that tests the model's status.
    @answering_forms = Form.all.select { |form| form.answering? }
    erb :'answering.html'
  end

  # GET /exercises/:form_id/input preserves an old form URL.
  # form_id comes from the path and is included in a permanent 301 redirect.
  # Existence and status are checked when the browser reaches the new route.
  get '/exercises/:form_id/input' do
    # #{...} inserts the expression's result into the destination string.
    redirect "/exercises/#{params[:form_id]}/fulfillments/new", 301
  end

  # GET /exercises/:form_id/fulfillments/new prepares a form for a new attempt.
  # form_id identifies the exercise in the URL, which must exist and be in Answering.
  get '/exercises/:form_id/fulfillments/new' do
    form = find_form_with_status!('Answering', message: 'Exercice indisponible pour les réponses.')
    # Without an attempt or supplied values, the method prepares empty inputs.
    render_answer_form(form)
  end

  # POST /exercises/:form_id/fulfillments records a new submission.
  # form_id comes from the path and answers comes from the HTML form body.
  # answers maps each question's string ID to a string, or to an array of strings
  # for a list. Only an Answering exercise accepts this submission.
  post '/exercises/:form_id/fulfillments' do
    form = find_form_with_status!('Answering', message: 'Exercice indisponible pour les réponses.')

    # A missing answers key becomes an empty hash, representing unanswered questions.
    # Variables without @ remain local to the route's processing block.
    values = params['answers'] || {}
    # The model validates all values, formats them and saves them in a transaction.
    Answer.create_for_form(form.id, values)
    # Success triggers a redirect, followed by a new GET request to the home page.
    redirect '/'
  # This rescue specifically handles lists whose total length exceeds the limit.
  # error is the caught exception, whose overflows gives the excess for each field ID.
  rescue Answer::ListLengthError => error
    # The form is returned directly with status 422 without losing the entered values.
    # Other ValidationError exceptions propagate to the parent's generic handler.
    status 422
    render_answer_form(form, values: values, overflows: error.overflows)
  end

  # GET /exercises/:form_id/results displays the exercise's results grid.
  # form_id is the only expected parameter. Viewing results does not filter by status.
  get '/exercises/:form_id/results' do
    @form = find_form!
    @form_id = @form.id
    # The models provide the questions and reconstructed attempts.
    # The view presents questions as columns and attempts as rows.
    @fields = @form.fields
    @result_rows = @form.result_rows
    erb :'results.html'
  end

  # GET /exercises/:form_id/results/fields/:field_id displays a question's answers.
  # The path parameters identify the exercise and a question belonging to it.
  # Viewing this page has no status restriction.
  get '/exercises/:form_id/results/fields/:field_id' do
    @form = find_form!
    @field = find_field!(@form)
    @form_id = @form.id
    # filter_map visits each attempt and keeps only non-nil results.
    # attempt is an attempt hash, and answers is its hash of Answer objects.
    # An existing answer row is retained even if empty, unlike a question with no
    # answer row at all in that attempt.
    @answer_rows = @form.result_rows.filter_map do |attempt|
      answer = attempt[:answers][@field.id]
      # The hash combines the attempt link identifier with the answer to display.
      { attempt_id: attempt[:id], answer: answer } if answer
    end
    erb :'field_results.html'
  end

  # GET /exercises/:form_id/results/:attempt_id/edit displays an attempt for editing.
  # form_id identifies the exercise and attempt_id an attempt reconstructed from its results.
  # The form is offered only while the exercise is still in Answering.
  get '/exercises/:form_id/results/:attempt_id/edit' do
    @form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless @form.answering?

    # The identifier must contain only digits before any lookup takes place.
    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    # find_attempt! checks membership of the exercise, then the form is prefilled.
    render_answer_form(@form, attempt: find_attempt!(@form, attempt_id))
  end

  # POST /exercises/:form_id/results/:attempt_id/edit saves the edited attempt.
  # The IDs come from the path and answers contains the newly submitted form values.
  # The answer structure is the same as in the creation form.
  post '/exercises/:form_id/results/:attempt_id/edit' do
    form = find_form!
    halt 404, 'Modification indisponible : exercice clôturé.' unless form.answering?

    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    values = params['answers'] || {}
    # The model checks the status again and updates the answers in a transaction.
    Answer.update_attempt(form.id, attempt_id, values)
    # After success, the redirect opens the details of the updated attempt.
    redirect "/exercises/#{form.id}/results/#{attempt_id}"
  # A list that is too long leaves the saved data unchanged and returns the form
  # with status 422, the submitted values and the number of characters to remove.
  rescue Answer::ListLengthError => error
    # The attempt is read again to retain its context and editing links.
    attempt = find_attempt!(form, attempt_id)
    status 422
    render_answer_form(form, attempt: attempt, values: values, overflows: error.overflows)
  end

  # GET /exercises/:form_id/results/:attempt_id displays every answer in an attempt.
  # Both parameters come from the URL. Viewing checks membership of the exercise
  # and remains available regardless of its status.
  get '/exercises/:form_id/results/:attempt_id' do
    @form = find_form!
    attempt_id = params[:attempt_id].to_s
    halt 404, 'Tentative introuvable.' unless attempt_id.match?(/\A\d+\z/)

    @attempt = find_attempt!(@form, attempt_id)
    @form_id = @form.id
    @fields = @form.fields
    erb :'attempt_results.html'
  end

  # POST /traitement handles exercise creation without a path parameter.
  # The HTML field exercise[title] becomes an exercise hash containing the title key.
  post '/traitement' do
    # dig reads the two successive keys and returns nil if either value is missing.
    title = params.dig('exercise', 'title')
    # The model validates the title and creates the exercise in Building by default.
    form = Form.create(title)
    # The questions page then allows the exercise content to be built.
    redirect "/exercises/#{form.id}/fields"
  end

  # POST /exercises/:form_id/complete publishes the exercise identified in the path.
  # No additional form value is needed.
  # The controller requires Building and Form.complete requires at least one question.
  post '/exercises/:form_id/complete' do
    form = find_form_with_status!('Building')
    form.complete
    redirect '/exercises'
  end

  # POST /exercises/:form_id/delete deletes the exercise identified in the path.
  # No specific form body is expected. The operation is restricted to Building and
  # Closed, then returns to exercise management.
  post '/exercises/:form_id/delete' do
    form = find_form_with_status!('Building', 'Closed')
    # The model deletes the row and SQL constraints provide the associated cascades.
    form.delete
    redirect '/exercises'
  end

  # POST /exercises/:form_id/closed closes an exercise currently in Answering.
  # The identifier comes from the path, no other form value is used.
  # The server sets the new status, then the management list is loaded again.
  post '/exercises/:form_id/closed' do
    form = find_form_with_status!('Answering')
    form.update_status('Closed')
    redirect '/exercises'
  end

  # The following methods are internal helpers for this controller.
  # private changes their Ruby visibility and does not provide HTTP authentication.
  private

  # form is the exercise whose results should be searched.
  # attempt_id is the identifier as a string, already checked by the route.
  # Returns the matching attempt hash or stops the request with a 404.
  def find_attempt!(form, attempt_id)
    # find searches the rows until the first match. The row block parameter refers to
    # an attempt, and to_s makes its ID comparable to the HTTP parameter.
    attempt = form.result_rows.find { |row| row[:id].to_s == attempt_id }
    halt 404, 'Tentative introuvable.' unless attempt
    attempt
  end

  # Prepares data shared by the new-attempt and editing forms.
  # form is the Form object already found and authorized by the calling route.
  # attempt is an existing attempt hash, or nil when creating a submission.
  # values contains values from a rejected form, or nil to use the database values.
  # overflows maps each invalid list ID to the number of characters over the limit.
  # These last three parameters are keyword arguments with default values.
  # The method returns rendered HTML and retains the HTTP status chosen by the route.
  def render_answer_form(form, attempt: nil, values: nil, overflows: {})
    # The @ instance variables pass context to the selected ERB template.
    @form = form
    @form_id = form.id
    @attempt = attempt
    @fields = form.fields
    # Supplied values are reused as they are, even when the hash is empty.
    # Otherwise, to_h builds one entry per question from the block's result.
    @answer_values = values || @fields.to_h do |field|
      # &. skips a call when the preceding object is nil. dig reads the question's answer
      # in the attempt, or returns nil if there is no attempt or answer.
      answer = attempt&.dig(:answers, field.id)
      # The ternary expression selects an array of list inputs or plain text.
      value = field.single_line_list? ? answer&.list_values(field.nb_input) : answer&.answer_content
      # Each pair becomes a hash entry, with a string ID as used in params.
      [field.id.to_s, value]
    end
    # &:single_line_list? calls that test on each question to retain only lists.
    # The next block calculates the space available for their text, excluding markers.
    # The model still checks the total list length when the form is submitted.
    @list_text_limits = @fields.select(&:single_line_list?).to_h do |field|
      [field.id, Answer.list_text_limit(field.nb_input)]
    end
    # transform_values retains the IDs and turns each numeric overflow into a message.
    # The excess block parameter is the number of characters beyond the list limit.
    @list_errors = overflows.transform_values do |excess|
      # The ternary expression only adjusts the singular or plural wording for display.
      characters = excess == 1 ? 'caractère' : 'caractères'
      "Retirez #{excess} #{characters} de cette liste. La limite de 2 000 caractères inclut les repères et les séparateurs."
    end

    # An existing attempt selects the editing template, otherwise the creation template.
    # erb returns the HTML page using the variables prepared above.
    erb(attempt ? :'answer_update.html' : :'fulfillments_new.html')
  end
end
