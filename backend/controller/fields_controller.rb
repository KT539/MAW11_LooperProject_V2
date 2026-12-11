# Controller for questions, called fields in the code and database.
# Every operation here concerns an exercise being built, with the Building status.
# It inherits checked lookups and error responses from ParentController.
# SQL reads, SQL writes and validation are delegated to the models.
class FieldsController < ParentController
  # GET /exercises/:form_id/fields displays the questions and the creation form.
  # form_id comes from the path and identifies an exercise that must be in Building.
  # No form parameter is needed for this read request.
  get '/exercises/:form_id/fields' do
    # A missing exercise or a different status stops the request with a 404 error.
    @form = find_form_with_status!('Building')

    # The @ variables are shared with fields.html.erb for this request.
    # The @form model contains the data and @form_id is used to build links.
    @form_id = @form.id
    # fields delegates the lookup of this exercise's questions to the Field model.
    @fields = @form.fields
    # The template name contains .html without requiring that extension in the URL.
    erb :'fields.html'
  end

  # POST /exercises/:form_id/fields creates a question in the exercise from the path.
  # The body data comes from field[label], field[value_kind] and field[nb_input],
  # which Sinatra groups into the params['field'] hash.
  # label is the question text, value_kind its type and nb_input the number of list inputs.
  post '/exercises/:form_id/fields' do
    form = find_form_with_status!('Building')
    # dig reads a nested key and returns nil if it does not exist.
    # These variables without @ remain local to the route and are passed to the model.
    label = params.dig('field', 'label')
    value_kind = params.dig('field', 'value_kind')
    nb_input = params.dig('field', 'nb_input')
    # Field.create trims the text, validates the parameters and inserts the question.
    # form.id attaches this new question to the exercise authorized above.
    # The model checks that lists have 1 to 10 inputs and uses 1 for other types.
    Field.create(label, value_kind, form.id, nb_input)

    # The browser returns to the list through a 302 redirect, Sinatra's default status.
    redirect "/exercises/#{form.id}/fields"
  end

  # GET /exercises/:form_id/fields/:field_id/edit opens the prefilled form.
  # The path parameters identify a Building exercise and one of its questions.
  # This read request does not save any changes.
  get '/exercises/:form_id/fields/:field_id/edit' do
    @form = find_form_with_status!('Building')
    # find_field! requires the question to belong to this exercise, otherwise it returns 404.
    @field = find_field!(@form)
    # The view reads the question values and uses the IDs in the form's action URL.
    @form_id = @form.id
    @field_id = @field.id
    erb :'edit.html'
  end

  # POST /exercises/:form_id/fields/:field_id/update saves the edited question.
  # Both IDs come from the path, while label, value_kind and nb_input come from
  # field in the form body. The exercise must still be in Building.
  post '/exercises/:form_id/fields/:field_id/update' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    label = params.dig('field', 'label')
    value_kind = params.dig('field', 'value_kind')
    # If nb_input is missing, || retains the number already stored in the question.
    # An empty string is not nil in Ruby and is passed to the model's validation.
    nb_input = params.dig('field', 'nb_input') || field.nb_input
    # update works on the existing question and applies the same validation as creation
    # before executing the SQL UPDATE.
    field.update(label, value_kind, nb_input)

    # On success, the questions page is loaded again with the updated data.
    redirect "/exercises/#{form.id}/fields"
  end

  # POST /exercises/:form_id/fields/:field_id/delete deletes an existing question.
  # The two path parameters are sufficient, no body value is used.
  # The Building status and membership of the exercise are checked before deletion.
  post '/exercises/:form_id/fields/:field_id/delete' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    # The model method executes the DELETE and SQL constraints manage related records.
    field.delete

    # The browser returns to the exercise's questions, which remain accessible afterward.
    redirect "/exercises/#{form.id}/fields"
  end
end
