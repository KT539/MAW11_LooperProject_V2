class FieldsController < ParentController
  get '/exercises/:form_id/fields' do
    @form = find_form_with_status!('Building')

    @form_id = @form.id
    @fields = @form.fields
    erb :'fields.html'
  end

  post '/exercises/:form_id/fields' do
    form = find_form_with_status!('Building')
    label = params.dig('field', 'label')
    value_kind = params.dig('field', 'value_kind')
    nb_input = params.dig('field', 'nb_input')
    Field.create(label, value_kind, form.id, nb_input)

    redirect "/exercises/#{form.id}/fields"
  end

  get '/exercises/:form_id/fields/:field_id/edit' do
    @form = find_form_with_status!('Building')
    @field = find_field!(@form)
    @form_id = @form.id
    @field_id = @field.id
    erb :'edit.html'
  end

  post '/exercises/:form_id/fields/:field_id/update' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    label = params.dig('field', 'label')
    value_kind = params.dig('field', 'value_kind')
    nb_input = params.dig('field', 'nb_input') || field.nb_input
    field.update(label, value_kind, nb_input)

    redirect "/exercises/#{form.id}/fields"
  end

  post '/exercises/:form_id/fields/:field_id/delete' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    field.delete

    redirect "/exercises/#{form.id}/fields"
  end
end
