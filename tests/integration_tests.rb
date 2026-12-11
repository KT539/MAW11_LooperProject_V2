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


  def test_pages_render_a_single_document_with_the_shared_header
    form = create_form('Plan', 'Building', ['Question'])
    answering_form = create_form('Plan publié', 'Answering', ['Question'])
    exercise_path = "/exercises/#{form.id}"
    pages = [
      ['/', 200, 'dashboard', 'Take an exercise'],
      ['/exercises', 200, 'heading results', 'Delete exercise?'],
      ["#{exercise_path}/fields", 200, 'heading managing', 'Create Field'],
      ["/exercises/#{answering_form.id}/results", 200, 'heading results', 'Question'],
      ['/missing-page', 404, 'heading error', 'Erreur 404']
    ]

    pages.each do |path, status, header_class, text|
      get path
      assert_equal status, last_response.status, path
      assert_page_layout header_class
      assert_includes last_response.body, text
    end
  end


  def test_result_pages_display_the_local_offset_for_each_date
    previous_timezone = ENV['TZ']
    ENV['TZ'] = 'Europe/Zurich'

    form = create_form('Dates locales', 'Answering', ['Question'])
    field = form.fields.first
    results_path = "/exercises/#{form.id}/results"
    insert_take = DB.prepare('INSERT INTO takes (take_datetime, form_id) VALUES (?, ?)')
    insert_answer = DB.prepare('INSERT INTO answers (answer_content, take_id, field_id) VALUES (?, ?, ?)')
    timestamps = {
      '2026-01-14 08:14:15' => 'UTC+1',
      '2026-07-14 08:14:15' => 'UTC+2'
    }

    timestamps.each do |datetime, offset|
      insert_take.execute(datetime, form.id)
      take_id = DB.last_id
      insert_answer.execute('Réponse', take_id, field.id)
      attempt_path = "#{results_path}/#{take_id}"
      paths = [results_path, "#{results_path}/fields/#{field.id}", attempt_path, "#{attempt_path}/edit"]

      paths.each do |path|
        get path
        assert last_response.ok?, path
        assert_includes last_response.body, "#{datetime} #{offset}"
      end
    end
  ensure
    ENV['TZ'] = previous_timezone
  end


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

    edited_values = values.merge(list.id.to_s => ['', 'x' * 1991])
    post edit_path, answers: edited_values
    assert last_response.redirect?
    assert_equal 2, count('answers')
    edited_answer = form.result_rows.first.fetch(:answers).fetch(list.id)
    assert_equal 2000, edited_answer.answer_content.length
    assert_equal edited_values.fetch(list.id.to_s), edited_answer.list_values(2)
  end


  def test_invalid_title_keeps_the_title_and_shows_the_validation_message
    title = '<Titre>' + 'x' * 24

    post '/traitement', exercise: { title: title }
    assert_validation_message 'Le titre ne doit pas dépasser 30 caractères.'
    assert_input_value 'exercise[title]', title
    assert_page_layout 'heading managing'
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
    list_values = ['cat', '<fin>']
    note_value = "Texte <conservé>\n#{'n' * Answer::MAX_CONTENT_LENGTH}"
    values = { list.id.to_s => list_values, note.id.to_s => note_value }

    post "#{path}/fulfillments", answers: values
    assert_validation_message 'Une réponse ne doit pas dépasser 2000 caractères.'
    list_values.each { |value| assert_input_value("answers[#{list.id}][]", value) }
    assert_includes last_response.body, Rack::Utils.escape_html(note_value)
    assert_equal 0, count('answers')

    post "#{path}/fulfillments", answers: { list.id.to_s => %w[cat dog], note.id.to_s => 'Contexte initial' }
    assert last_response.redirect?
    attempt = form.result_rows.first
    before = attempt.fetch(:answers).transform_values(&:answer_content)
    edit_path = "#{path}/results/#{attempt.fetch(:id)}/edit"
    updated_note = "Brouillon <modifié>\n#{'m' * Answer::MAX_CONTENT_LENGTH}"

    get edit_path
    assert last_response.ok?
    %w[cat dog].each { |value| assert_input_value("answers[#{list.id}][]", value) }

    post edit_path, answers: values.merge(note.id.to_s => updated_note)
    assert_validation_message 'Une réponse ne doit pas dépasser 2000 caractères.'
    list_values.each { |value| assert_input_value("answers[#{list.id}][]", value) }
    assert_includes last_response.body, Rack::Utils.escape_html(updated_note)
    assert_equal 2, count('answers')
    assert_equal before, form.result_rows.first.fetch(:answers).transform_values(&:answer_content)

    corrected_note = 'Brouillon <corrigé>'
    post edit_path, answers: { list.id.to_s => %w[chat chien], note.id.to_s => corrected_note }
    assert last_response.redirect?
    assert_equal 2, count('answers')
    assert_equal corrected_note, form.result_rows.first.fetch(:answers).fetch(note.id).answer_content
  end


  def test_publishing_without_questions_shows_the_validation_message_and_logo
    form = create_form('Sans question')

    post "/exercises/#{form.id}/complete"
    assert_validation_message "Ajoutez au moins un champ avant de publier l'exercice."
    assert_match(%r{<header class="heading error">.*?src="/assets/logo\.png".*?</header>}m, last_response.body)
    assert_equal 'Building', Form.find(form.id).status
  end


  def test_error_422_page_links_back_only_to_this_site
    form = create_form('Sans question')
    fields_path = "/exercises/#{form.id}/fields"

    post "/exercises/#{form.id}/complete", {}, 'HTTP_REFERER' => "http://example.org#{fields_path}"
    assert_validation_message "Ajoutez au moins un champ avant de publier l'exercice."
    assert_includes last_response.body, %(href="#{fields_path}")

    post "/exercises/#{form.id}/complete", {}, 'HTTP_REFERER' => '//evil.example/page'
    refute_includes last_response.body, 'evil.example'
    refute_includes last_response.body, 'page précédente'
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


  def test_delete_actions_start_with_a_closed_confirmation
    building = create_form('Brouillon', 'Building', ['À supprimer'])
    answering = create_form('Ouvert', 'Answering', ['Active'])
    closed = create_form('Clos', 'Closed', ['Archivée'])
    field = building.fields.first

    get '/exercises'
    assert last_response.ok?
    assert_delete_confirmation "/exercises/#{building.id}/delete", "delete-exercise-#{building.id}", 'Delete exercise?'
    assert_delete_confirmation "/exercises/#{closed.id}/delete", "delete-exercise-#{closed.id}", 'Delete exercise?'
    refute_includes last_response.body, %(action="/exercises/#{answering.id}/delete")
    assert_equal 3, count('forms')

    fields_path = "/exercises/#{building.id}/fields"
    field_delete_path = "#{fields_path}/#{field.id}/delete"
    get fields_path
    assert last_response.ok?
    assert_delete_confirmation field_delete_path, "delete-field-#{field.id}", 'Delete question?'
    assert Field.find(field.id, building.id)

    post field_delete_path
    assert last_response.redirect?
    assert_nil Field.find(field.id, building.id)

    post "/exercises/#{building.id}/delete"
    assert last_response.redirect?
    assert_nil Form.find(building.id)

    post "/exercises/#{answering.id}/delete"
    assert_equal 404, last_response.status
    assert Form.find(answering.id)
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

  private

  def assert_page_layout(header_class)
    body = last_response.body
    assert_equal 1, body.scan(/<!doctype html>/i).size
    %w[html head body title header].each do |tag|
      assert_equal 1, body.scan(/<#{tag}(?:\s|>)/i).size, "Expected a single #{tag} element"
    end
    assert_equal 1, body.scan(%r{href="/assets/style\.css"}).size
    header = body[%r{<header\b[^>]*>.*?</header>}m]
    assert_includes header, %(class="#{header_class}")
    assert_match(%r{<img\b[^>]*\bsrc="/assets/logo\.png"}, header)
  end

  def assert_delete_confirmation(path, popover_id, title)
    target = %(popovertarget="#{popover_id}")
    trigger = last_response.body.scan(/<button\b[^>]*>/).find do |button|
      button.include?(target) && !button.include?('popovertargetaction="hide"')
    end
    refute_nil trigger, "Missing delete trigger for #{path}"
    assert_includes trigger, 'type="button"'

    popover = last_response.body.match(%r{(<div\b(?=[^>]*\bid="#{Regexp.escape(popover_id)}")[^>]*>)(.*?</form>)}m)
    refute_nil popover, "Missing delete popover for #{path}"
    dialog, panel = popover.captures
    assert_includes dialog, 'class="delete-confirmation"'
    assert_includes dialog, 'role="dialog"'
    assert_match(/\spopover(?:[=\s>])/, dialog)
    label_id = dialog[/\baria-labelledby="([^"]+)"/, 1]
    refute_nil label_id
    assert_match(%r{<h[1-6]\b[^>]*\bid="#{Regexp.escape(label_id)}"[^>]*>\s*#{Regexp.escape(title)}\s*</h[1-6]>}, panel)

    form = panel[/<form\b[^>]*>/]
    refute_nil form
    assert_includes form, %(action="#{path}")
    assert_includes form, 'method="post"'

    actions = panel[%r{<div\b[^>]*\bclass="delete-confirmation-actions"[^>]*>(.*?)</div>}m, 1]
    refute_nil actions
    buttons = actions.scan(%r{<button\b([^>]*)>(.*?)</button>}m)
    assert_equal %w[Cancel Delete], buttons.map { |_, label| label.strip }
    assert_includes buttons[0].first, 'type="button"'
    assert_includes buttons[0].first, target
    assert_includes buttons[0].first, 'popovertargetaction="hide"'
    assert_includes buttons[1].first, 'type="submit"'
  end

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
