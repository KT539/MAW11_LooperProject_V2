require_relative 'integration_helper'

class ExerciseIntegrationTest < IntegrationTest


  def test_full_exercise_lifecycle
    post '/traitement', exercise: { title: 'Géographie' }
    assert last_response.redirect?
    form = Form.all.last
    assert_equal 'Géographie', form.name
    assert_equal "/exercises/#{form.id}/fields", URI(last_response.location).path

    post "/exercises/#{form.id}/fields", field: { label: 'Capitale de la Suisse', value_kind: 'single_line' }
    follow_redirect!
    assert last_response.ok?
    assert_includes last_response.body, 'Capitale de la Suisse'

    post "/exercises/#{form.id}/complete"
    assert_equal 'Answering', Form.find(form.id).status

    field = Form.find(form.id).fields.first
    post "/exercises/#{form.id}/fulfillments", answers: { field.id.to_s => 'Berne' }
    assert last_response.redirect?

    answer = Answer.all_for_form(form.id).first
    assert_equal 'Berne', answer.answer_content
    assert_equal field.id, answer.field_id
  end


  def test_results_pages_display_answers
    form = create_form('Histoire', 'Answering', ['Année de la bataille de Marignan'])
    field = form.fields.first
    Answer.create_for_form(form.id, field.id.to_s => '1515')

    get "/exercises/#{form.id}/results"
    assert last_response.ok?
    assert_includes last_response.body, 'Année de la bataille de Marignan'
    refute_includes last_response.body, 'Aucune réponse enregistrée'
    assert_includes last_response.body, "/exercises/#{form.id}/results/fields/#{field.id}"

    attempt_id = form.result_rows.first[:id]
    get "/exercises/#{form.id}/results/#{attempt_id}"
    assert last_response.ok?
    assert_includes last_response.body, '1515'

    get "/exercises/#{form.id}/results/fields/#{field.id}"
    assert last_response.ok?
    assert_includes last_response.body, 'Année de la bataille de Marignan'
    assert_includes last_response.body, '1515'
  end


  def test_invalid_title_keeps_the_title_and_shows_the_validation_message
    title = '<Titre>' + 'x' * 24

    post '/traitement', exercise: { title: title }
    assert_validation_message 'Le titre ne doit pas dépasser 30 caractères.'
    assert_input_value 'exercise[title]', title
    assert_equal 0, count('forms')
  end


  def test_invalid_field_creation_and_update_keep_the_submitted_choices
    form = create_form('Questions')
    fields_path = "/exercises/#{form.id}/fields"

    post fields_path, field: { label: '   ', value_kind: 'single_line_list', nb_input: '4' }
    assert_validation_message 'Veuillez saisir un libellé.'
    assert_input_value 'field[label]', '   '
    assert_selected_option 'single_line_list'
    assert_selected_option '4'
    assert_equal 0, count('fields')

    field = Field.create('Question initiale', 'single_line', form.id)
    label = '<Question>' + 'x' * 41

    post "#{fields_path}/#{field.id}/update", field: { label: label, value_kind: 'single_line_list', nb_input: '7' }
    assert_validation_message 'Le libellé ne doit pas dépasser 50 caractères.'
    assert_input_value 'field[label]', label
    assert_selected_option 'single_line_list'
    assert_selected_option '7'
    saved_field = Field.find(field.id, form.id)
    assert_equal ['Question initiale', 'single_line', 1], [saved_field.label, saved_field.type, saved_field.nb_input]
  end


  def test_invalid_answer_creation_and_update_keep_list_and_multiline_values
    form = create_form('Anglais', 'Answering')
    list = Field.create('Deux mots', 'single_line_list', form.id, 2)
    note = Field.create('Contexte', 'multi_line', form.id)
    path = "/exercises/#{form.id}"
    list_values = ['a' * Answer::MAX_CONTENT_LENGTH, '<fin>']
    note_value = "Texte <conservé>\nDeuxième ligne"
    values = { list.id.to_s => list_values, note.id.to_s => note_value }

    post "#{path}/fulfillments", answers: values
    assert_validation_message 'Une réponse ne doit pas dépasser 2000 caractères.'
    list_values.each { |value| assert_input_value("answers[#{list.id}][]", value) }
    assert_includes last_response.body, Rack::Utils.escape_html(note_value)
    assert_equal 0, count('answers')

    post "#{path}/fulfillments", answers: values.merge(list.id.to_s => %w[cat dog])
    assert last_response.redirect?
    attempt = form.result_rows.first
    before = attempt.fetch(:answers).transform_values(&:answer_content)
    edit_path = "#{path}/results/#{attempt.fetch(:id)}/edit"
    updated_note = "Brouillon <modifié>"

    get edit_path
    assert last_response.ok?
    %w[cat dog].each { |value| assert_input_value("answers[#{list.id}][]", value) }

    post edit_path, answers: values.merge(note.id.to_s => updated_note)
    assert_validation_message 'Une réponse ne doit pas dépasser 2000 caractères.'
    list_values.each { |value| assert_input_value("answers[#{list.id}][]", value) }
    assert_includes last_response.body, Rack::Utils.escape_html(updated_note)
    assert_equal 2, count('answers')
    assert_equal before, form.result_rows.first.fetch(:answers).transform_values(&:answer_content)

    post edit_path, answers: { list.id.to_s => %w[chat chien], note.id.to_s => updated_note }
    assert last_response.redirect?
    assert_equal 2, count('answers')
    assert_equal updated_note, form.result_rows.first.fetch(:answers).fetch(note.id).answer_content
  end


  def test_publishing_without_questions_shows_the_validation_message_and_logo
    form = create_form('Sans question')

    post "/exercises/#{form.id}/complete"
    assert_validation_message "Ajoutez au moins un champ avant de publier l'exercice."
    assert_match(%r{<header class="heading error">.*?src="/assets/logo\.png".*?</header>}m, last_response.body)
    assert_equal 'Building', Form.find(form.id).status
  end


  def test_actions_respect_exercise_status
    building = create_form('En construction', 'Building', ['Question'])
    answering = create_form('En réponse', 'Answering', ['Question'])
    closed = create_form('Fermé', 'Closed', ['Question'])

    [building, closed].each do |form|
      post "/exercises/#{form.id}/fulfillments", answers: { form.fields.first.id.to_s => 'Réponse' }
      assert_equal 404, last_response.status, "réponse acceptée pour un exercice #{form.status}"
    end
    assert_equal 0, count('answers')

    [answering, closed].each do |form|
      get "/exercises/#{form.id}/fields"
      assert_equal 404, last_response.status, "page des champs affichée pour un exercice #{form.status}"

      post "/exercises/#{form.id}/fields", field: { label: 'Nouvelle', value_kind: 'single_line' }
      assert_equal 404, last_response.status, "champ ajouté à un exercice #{form.status}"
    end
    assert_equal 3, count('fields')

    post "/exercises/#{closed.id}/complete"
    assert_equal 404, last_response.status
    assert_equal 'Closed', Form.find(closed.id).status
  end


  def test_unknown_or_foreign_ids_return_404
    form = create_form('Exercice A', 'Building', ['Question A'])
    other_form = create_form('Exercice B', 'Building', ['Question B'])
    other_field = other_form.fields.first

    get '/exercises/999/results'
    assert_equal 404, last_response.status

    get '/exercises/abc/fields'
    assert_equal 404, last_response.status

    get "/exercises/#{form.id}/results/fields/#{other_field.id}"
    assert_equal 404, last_response.status

    get "/exercises/#{form.id}/fields/#{other_field.id}/edit"
    assert_equal 404, last_response.status

    post "/exercises/#{form.id}/fields/#{other_field.id}/update", field: { label: 'Piratée', value_kind: 'single_line' }
    assert_equal 404, last_response.status
    assert_equal 'Question B', Field.find(other_field.id, other_form.id).label
  end


  def test_deleting_exercise_deletes_fields_and_answers
    form = create_form('À supprimer', 'Answering', ['Question 1', 'Question 2'])
    field_ids = form.fields.map { |field| field.id.to_s }
    Answer.create_for_form(form.id, field_ids.to_h { |id| [id, 'Réponse'] })
    form.update_status('Closed')

    kept_form = create_form('À garder', 'Building', ['Question gardée'])

    post "/exercises/#{form.id}/delete"
    assert last_response.redirect?

    assert_nil Form.find(form.id)
    assert_equal 1, count('forms')
    assert_equal 1, count('fields')
    assert_equal 0, count('answers')
    assert_equal 'Question gardée', kept_form.fields.first.label
  end

  private

  def assert_validation_message(message)
    assert_equal 422, last_response.status
    assert_includes last_response.body, Rack::Utils.escape_html(message)
  end

  def assert_input_value(name, value)
    inputs = last_response.body.scan(/<input\b[^>]*>/)
    escaped_value = Rack::Utils.escape_html(value)
    assert inputs.any? { |input| input.include?(%(name="#{name}")) && input.include?(%(value="#{escaped_value}")) },
           "Missing retained value for #{name}"
  end

  def assert_selected_option(value)
    option = last_response.body.scan(/<option\b[^>]*>/).find { |tag| tag.include?(%(value="#{value}")) }
    assert_match(/\sselected(?:[=\s>])/, option)
  end
end
