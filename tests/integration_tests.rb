require_relative 'integration_helper'

# Exercises routing, models, and views through HTTP requests and the MySQL test database.
class ExerciseIntegrationTest < IntegrationTest


  # Covers creation, adding a question, publication, and the first answer submission.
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


  # Checks navigation between the grid, the attempt detail, and the question detail.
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


  # Compares two Zurich local timestamps across all four views that display them.
  def test_result_pages_display_the_local_offset_for_each_date
    previous_timezone = ENV['TZ']
    ENV['TZ'] = 'Europe/Zurich'

    form = create_form('Dates locales', 'Answering', ['Question'])
    field = form.fields.first
    results_path = "/exercises/#{form.id}/results"
    insert_answer = DB.prepare('INSERT INTO answers (answer_content, answer_datetime, field_id) VALUES (?, ?, ?)')
    timestamps = {
      '2026-01-14 08:14:15' => 'UTC+1',
      '2026-07-14 08:14:15' => 'UTC+2'
    }

    # Inserts the same time of day in winter and summer to isolate the offset calculation.
    timestamps.each do |datetime, offset|
      insert_answer.execute('Réponse', datetime, field.id)
      attempt_path = "#{results_path}/#{DB.last_id}"
      paths = [results_path, "#{results_path}/fields/#{field.id}", attempt_path, "#{attempt_path}/edit"]

      # The grid, both detail pages, and the edit form share the same timestamp format.
      paths.each do |path|
        get path
        assert last_response.ok?
        assert_includes last_response.body, "#{datetime} #{offset}"
      end
    end
  # Restores the process time zone even if an assertion fails.
  ensure
    ENV['TZ'] = previous_timezone
  end


  # Checks that inputs survive an over-limit submission and that the exact limit is accepted.
  def test_list_length_limit_keeps_inputs_when_creating_or_editing
    form = create_form('Limite des listes', 'Answering', ['Commentaire'])
    comment = form.fields.first
    list = Field.create('Liste de deux cases', 'single_line_list', form.id, 2)
    path = "/exercises/#{form.id}"
    values = { list.id.to_s => ['a' * 1000, 'b' * 1000], comment.id.to_s => 'Texte conservé' }

    get "#{path}/fulfillments/new"
    assert last_response.ok?
    assert_equal 2, last_response.body.scan('maxlength="1991"').length

    post "#{path}/fulfillments", answers: values
    assert_equal 422, last_response.status
    assert_includes last_response.body, 'Retirez 9 caractères de cette liste.'
    values.fetch(list.id.to_s).each { |value| assert_includes last_response.body, %(value="#{value}") }
    assert_includes last_response.body, 'Texte conservé'
    assert_equal 0, count('answers')

    # An uneven split is valid as long as the total is at most 2,000 characters.
    accepted_values = values.merge(list.id.to_s => ['a' * 1500, 'b' * 491])
    post "#{path}/fulfillments", answers: accepted_values
    assert last_response.redirect?
    attempt = form.result_rows.first
    list_answer = attempt.fetch(:answers).fetch(list.id)
    assert_equal 2000, list_answer.answer_content.length
    assert_equal accepted_values.fetch(list.id.to_s), list_answer.list_values(2)

    edit_path = "#{path}/results/#{attempt.fetch(:id)}/edit"
    get edit_path
    assert last_response.ok?
    assert_equal 2, last_response.body.scan('maxlength="1991"').length
    post edit_path, answers: values
    assert_equal 422, last_response.status
    assert_includes last_response.body, 'Enregistrer les modifications'
    assert_includes last_response.body, 'Retirez 9 caractères de cette liste.'
    values.fetch(list.id.to_s).each { |value| assert_includes last_response.body, %(value="#{value}") }
    assert_equal list_answer.answer_content, form.result_rows.first.fetch(:answers).fetch(list.id).answer_content

    # One input can use the full budget. Editing updates the existing attempt.
    edited_values = values.merge(list.id.to_s => ['', 'x' * 1991])
    post edit_path, answers: edited_values
    assert last_response.redirect?
    assert_equal 2, count('answers')
    edited_answer = form.result_rows.first.fetch(:answers).fetch(list.id)
    assert_equal 2000, edited_answer.answer_content.length
    assert_equal edited_values.fetch(list.id.to_s), edited_answer.list_values(2)
  end


  # A missing title and an invalid submission both fail without a partial insert.
  def test_invalid_data_returns_422_and_saves_nothing
    post '/traitement', exercise: { title: '' }
    assert_equal 422, last_response.status
    assert_equal 0, count('forms')

    form = create_form('Anglais', 'Answering', ['Traduction de « chat »', 'Traduction de « chien »'])
    first_field, second_field = form.fields
    post "/exercises/#{form.id}/fulfillments", answers: { first_field.id.to_s => 'cat', second_field.id.to_s => 'a' * (Answer::MAX_CONTENT_LENGTH + 1) }
    assert_equal 422, last_response.status
    assert_equal 0, count('answers')
  end


  # Checks restrictions on submission, question editing, and status transitions.
  def test_actions_respect_exercise_status
    building = create_form('En construction', 'Building', ['Question'])
    answering = create_form('En réponse', 'Answering', ['Question'])
    closed = create_form('Fermé', 'Closed', ['Question'])

    # Only exercises in Answering accept submissions.
    [building, closed].each do |form|
      post "/exercises/#{form.id}/fulfillments", answers: { form.fields.first.id.to_s => 'Réponse' }
      assert_equal 404, last_response.status, "réponse acceptée pour un exercice #{form.status}"
    end
    assert_equal 0, count('answers')

    # Question management requires Building status.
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


  # Checks missing IDs, nonnumeric IDs, and IDs that belong to another exercise.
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


  # Checks cascade deletion and verifies that the unrelated exercise still exists.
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

end
