class FieldsController < ApplicationController
  # fields of the exercise, and the form to add a new one
  get '/exercises/:form_id/fields' do
    form = find_form_with_status!('Building')
    render_fields(form)
  end

  # adds a field ; when invalid, shows the page again with the submitted values
  post '/exercises/:form_id/fields' do
    form = find_form_with_status!('Building')
    @field_values = submitted_field_values(1)
    Field.create(@field_values[:label], @field_values[:type], form.id, @field_values[:nb_input])

    redirect "/exercises/#{form.id}/fields"
  rescue ValidationError => error
    render_fields(form, error: error)
  end

  # form to edit a field
  get '/exercises/:form_id/fields/:field_id/edit' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    render_field_editor(form, field)
  end

  # saves the edited field ; when invalid, shows the form again with the submitted values
  post '/exercises/:form_id/fields/:field_id/update' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    @field_values = submitted_field_values(field.nb_input)
    field.update(@field_values[:label], @field_values[:type], @field_values[:nb_input])

    redirect "/exercises/#{form.id}/fields"
  rescue ValidationError => error
    render_field_editor(form, field, error: error)
  end

  # deletes a field and its answers
  post '/exercises/:form_id/fields/:field_id/delete' do
    form = find_form_with_status!('Building')
    field = find_field!(form)
    field.delete

    redirect "/exercises/#{form.id}/fields"
  end

  private

  # values sent by the field form ; default_count is used when no number of inputs is sent
  def submitted_field_values(default_count)
    values = params['field']
    values = {} unless values.is_a?(Hash)
    { label: values['label'], type: values['value_kind'], nb_input: values['nb_input'] || default_count }
  end

  # shows the fields page, with the validation message if there is an error
  def render_fields(form, error: nil)
    @form = form
    @form_id = form.id
    @fields = form.fields
    @field_values ||= { label: '', type: Field::TYPES.first, nb_input: 1 }

    error ? render_validation_error(error, :'fields/index.html') : erb(:'fields/index.html')
  end

  # shows the field edition page, with the validation message if there is an error
  def render_field_editor(form, field, error: nil)
    @form_id = form.id
    @field_id = field.id
    @field_values ||= { label: field.label, type: field.type, nb_input: field.nb_input }

    error ? render_validation_error(error, :'fields/edit.html') : erb(:'fields/edit.html')
  end
end
