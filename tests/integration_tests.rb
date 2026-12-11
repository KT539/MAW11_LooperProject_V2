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


  def test_invalid_data_returns_422_and_saves_nothing
    post '/traitement', { exercise: { title: '' } }, 'HTTP_REFERER' => 'http://example.org/exercises/new'
    assert_equal 422, last_response.status
    assert_equal 0, count('forms')
    assert_includes last_response.body, 'Veuillez saisir un titre.'
    assert_includes last_response.body, 'href="/exercises/new"'

    post '/traitement', { exercise: { title: '' } }, 'HTTP_REFERER' => '//evil.example/page'
    refute_includes last_response.body, 'evil.example'
    refute_includes last_response.body, 'page précédente'

    form = create_form('Anglais', 'Answering', ['Traduction de « chat »', 'Traduction de « chien »'])
    first_field, second_field = form.fields
    post "/exercises/#{form.id}/fulfillments", answers: { first_field.id.to_s => 'cat', second_field.id.to_s => 'a' * (Answer::MAX_CONTENT_LENGTH + 1) }
    assert_equal 422, last_response.status
    assert_equal 0, count('answers')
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
    answering_form = create_form('Exercice C', 'Answering', ['Question C'])

    get '/exercises/999/results'
    assert_equal 404, last_response.status
    assert_includes last_response.body, 'Exercice introuvable.'

    get '/adresse-inconnue'
    assert_equal 404, last_response.status
    assert_includes last_response.body, "La page demandée n&#39;existe pas."

    get '/exercises/abc/fields'
    assert_equal 404, last_response.status

    get "/exercises/#{answering_form.id}/results/fields/#{other_field.id}"
    assert_equal 404, last_response.status

    get "/exercises/#{form.id}/fields/#{other_field.id}/edit", {}, 'HTTP_REFERER' => "http://example.org/exercises/#{form.id}/fields"
    assert_equal 404, last_response.status
    assert_includes last_response.body, 'Champ introuvable.'
    assert_includes last_response.body, %(href="/exercises/#{form.id}/fields")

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
    assert_equal 0, count('takes')
    assert_equal 0, count('answers')
    assert_equal 'Question gardée', kept_form.fields.first.label
  end


  def test_takes_with_same_date_stay_separate
    form = create_form('Vocabulaire', 'Answering', ['Chat', 'Chien'])
    cat, dog = form.fields.map { |field| field.id.to_s }
    Answer.create_for_form(form.id, cat => 'cat', dog => 'dog')
    Answer.create_for_form(form.id, cat => 'kat', dog => 'hond')
    DB.query("UPDATE takes SET take_datetime = '2026-01-01 10:00:00'")

    first_take, second_take = form.result_rows
    assert_equal 2, count('takes')
    refute_nil second_take
    assert_equal %w[cat dog], first_take[:answers].values.map(&:answer_content)
    assert_equal %w[kat hond], second_take[:answers].values.map(&:answer_content)

    post "/exercises/#{form.id}/results/#{second_take[:id]}/edit", answers: { cat => 'katze', dog => 'hund' }
    assert last_response.redirect?

    rows = form.result_rows.to_h { |row| [row[:id], row[:answers].values.map(&:answer_content)] }
    assert_equal %w[cat dog], rows[first_take[:id]]
    assert_equal %w[katze hund], rows[second_take[:id]]
    assert_equal 4, count('answers')
  end


  def test_take_of_another_exercise_cannot_be_edited
    form = create_form('Exercice A', 'Answering', ['Question A'])
    other_form = create_form('Exercice B', 'Answering', ['Question B'])
    Answer.create_for_form(other_form.id, other_form.fields.first.id.to_s => 'Réponse B')
    other_take_id = other_form.result_rows.first[:id]

    get "/exercises/#{form.id}/results/#{other_take_id}"
    assert_equal 404, last_response.status

    post "/exercises/#{form.id}/results/#{other_take_id}/edit", answers: { form.fields.first.id.to_s => 'Piratée' }
    assert_equal 422, last_response.status
    assert_equal ['Réponse B'], other_form.result_rows.first[:answers].values.map(&:answer_content)
  end


  # tests the threads, made with AI
  def test_simultaneous_submissions_all_succeed
    form = create_form('Examen', 'Answering', ['Question'])
    field_id = form.fields.first.id.to_s

    statuses = 8.times.map do |index|
      Thread.new do
        Rack::MockRequest.new(app).post(
          "/exercises/#{form.id}/fulfillments",
          params: { answers: { field_id => "Réponse #{index}" } }
        ).status
      end
    end.map(&:value)

    assert statuses.all? { |status| [302, 303].include?(status) }, "Statuts reçus : #{statuses}"
    assert_equal 8, count('takes')
    assert_equal 8, count('answers')
  end

  def test_reconnects_after_connection_was_closed_by_server
    old_id = DB.query('SELECT CONNECTION_ID() AS id').first['id']

    admin = Mysql2::Client.new(
      host: ENV.fetch('DB_HOST'),
      username: ENV.fetch('DB_USERNAME'),
      password: ENV.fetch('DB_PASSWORD')
    )
    admin.query("KILL CONNECTION #{old_id}")
    admin.close

    get '/exercises'
    assert last_response.ok?
    refute_equal old_id, DB.query('SELECT CONNECTION_ID() AS id').first['id']
  end

end
