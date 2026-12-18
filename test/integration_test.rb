require_relative 'integration_helper'

class ExerciseIntegrationTest < IntegrationTest


  def test_full_exercise_lifecycle
    get '/exercises/new'
    assert last_response.ok?
    assert_includes last_response.body, 'action="/exercises"'

    post '/exercises', exercise: { title: 'Géographie' }
    assert last_response.redirect?
    form = Form.all.last
    assert_equal 'Géographie', form.name
    assert_equal "/exercises/#{form.id}/fields", URI(last_response.location).path

    post "/exercises/#{form.id}/fields", field: { label: 'Capitale de la Suisse', value_kind: 'single_line' }
    follow_redirect!
    assert last_response.ok?
    assert_includes last_response.body, 'Capitale de la Suisse'
    assert_match(%r{<td[^>]*>\s*Single line text\s*</td>}, last_response.body)

    post "/exercises/#{form.id}/complete"
    assert_equal 'Answering', Form.find(form.id).status

    field = Form.find(form.id).fields.first
    exercise_path = "/exercises/#{form.id}"
    get '/exercises/answering'
    assert last_response.ok?
    assert_includes last_response.body, %(href="#{exercise_path}/takes/new")

    get "#{exercise_path}/input"
    assert_equal 301, last_response.status
    assert_equal "#{exercise_path}/takes/new", URI(last_response.location).path
    follow_redirect!
    assert last_response.ok?
    assert_includes last_response.body, %(action="#{exercise_path}/takes")

    post "#{exercise_path}/takes", answers: { field.id.to_s => 'Berne' }
    assert last_response.redirect?
    assert_equal '/', URI(last_response.location).path

    answer = Answer.all_for_form(form.id).first
    assert_equal 'Berne', answer.answer_content
    assert_equal field.id, answer.field_id

    get '/exercises'
    assert last_response.ok?
    assert_includes last_response.body, %(action="#{exercise_path}/close")

    post "#{exercise_path}/close"
    assert last_response.redirect?
    assert_equal '/exercises', URI(last_response.location).path
    assert_equal 'Closed', Form.find(form.id).status
  end


  def test_results_pages_display_answers
    form = create_form('Histoire', 'Answering', ['Année de la bataille de Marignan'])
    field = form.fields.first
    Take.create(form.id, field.id.to_s => '1515')

    take_id = form.result_rows.first[:id]
    take_path = "/exercises/#{form.id}/takes/#{take_id}"
    get "/exercises/#{form.id}/results"
    assert last_response.ok?
    assert_includes last_response.body, 'Année de la bataille de Marignan'
    refute_includes last_response.body, 'No answers have been recorded for this exercise.'
    assert_includes last_response.body, "/exercises/#{form.id}/results/fields/#{field.id}"
    assert_includes last_response.body, %(href="#{take_path}")

    get take_path
    assert last_response.ok?
    assert_includes last_response.body, '1515'
    assert_includes last_response.body, %(href="#{take_path}/edit")

    get "/exercises/#{form.id}/results/fields/#{field.id}"
    assert last_response.ok?
    assert_includes last_response.body, 'Année de la bataille de Marignan'
    assert_includes last_response.body, '1515'
    assert_includes last_response.body, %(href="#{take_path}")
  end


  def test_pages_render_a_single_document_with_the_shared_header
    form = create_form('Plan', 'Building', ['Question'])
    answering_form = create_form('Plan publié', 'Answering', ['Question'])
    exercise_path = "/exercises/#{form.id}"
    pages = [
      ['/', 200, 'dashboard', 'Take an exercise'],
      ['/exercises', 200, 'heading results', 'Delete exercise?'],
      ["#{exercise_path}/fields", 200, 'heading managing', 'Create field'],
      ["/exercises/#{answering_form.id}/results", 200, 'heading results', 'Question'],
      ['/missing-page', 404, 'heading error', '404 Page not found']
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
      take_path = "/exercises/#{form.id}/takes/#{take_id}"
      paths = [results_path, "#{results_path}/fields/#{field.id}", take_path, "#{take_path}/edit"]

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

    get "#{path}/takes/new"
    assert last_response.ok?
    assert_equal 2, last_response.body.scan('maxlength="1991"').length

    post "#{path}/takes", answers: values
    assert_equal 422, last_response.status
    assert_includes last_response.body, 'Remove 9 characters from this list.'
    values.fetch(list.id.to_s).each { |value| assert_includes last_response.body, %(value="#{value}") }
    assert_includes last_response.body, 'Texte conservé'
    assert_equal 0, count('answers')

    accepted_values = values.merge(list.id.to_s => ['a' * 1494 + ' / b) ', 'b' * 491])
    post "#{path}/takes", answers: accepted_values
    assert last_response.redirect?
    take = form.result_rows.first
    list_answer = take.fetch(:answers).fetch(list.id)
    assert_equal 2000, list_answer.answer_content.length
    assert_equal accepted_values.fetch(list.id.to_s), list_answer.list_values(2)

    take_path = "#{path}/takes/#{take.fetch(:id)}"
    update_path = "#{take_path}/update"
    get "#{take_path}/edit"
    assert last_response.ok?
    assert_includes last_response.body, %(action="#{update_path}")
    assert_equal 2, last_response.body.scan('maxlength="1991"').length
    post update_path, answers: values
    assert_equal 422, last_response.status
    assert_includes last_response.body, 'Save changes'
    assert_includes last_response.body, 'Remove 9 characters from this list.'
    values.fetch(list.id.to_s).each { |value| assert_includes last_response.body, %(value="#{value}") }
    assert_equal list_answer.answer_content, form.result_rows.first.fetch(:answers).fetch(list.id).answer_content

    edited_values = values.merge(list.id.to_s => ['', 'x' * 1991])
    post update_path, answers: edited_values
    assert last_response.redirect?
    assert_equal take_path, URI(last_response.location).path
    assert_equal 2, count('answers')
    edited_answer = form.result_rows.first.fetch(:answers).fetch(list.id)
    assert_equal 2000, edited_answer.answer_content.length
    assert_equal edited_values.fetch(list.id.to_s), edited_answer.list_values(2)
  end


  def test_list_separators_in_answers_stay_in_their_original_inputs
    form = create_form('List separators', 'Answering')
    list = Field.create('Two inputs', 'single_line_list', form.id, 2)
    takes_path = "/exercises/#{form.id}/takes"
    submissions = [
      ['été 🙂 / b) littéral', 'Suite'],
      ['été 🙂', 'littéral / b) Suite']
    ]
    expected_template = 'a) été 🙂 / b) littéral / b) Suite'

    submissions.each do |values|
      post takes_path, answers: { list.id.to_s => values }
      assert last_response.redirect?
    end

    saved_answers = DB.prepare(<<~SQL)
      SELECT take_id, answer_content, list_input_lengths FROM answers WHERE field_id = ? ORDER BY take_id
    SQL
    rows = saved_answers.execute(list.id).to_a
    assert_equal [expected_template, expected_template], rows.map { |row| row.fetch('answer_content') }
    assert_equal submissions.map { |values| values.map(&:length).join(',') },
                 rows.map { |row| row.fetch('list_input_lengths') }

    rows.zip(submissions).each do |row, values|
      get "#{takes_path}/#{row.fetch('take_id')}/edit"
      assert last_response.ok?
      assert_list_inputs(list.id, values)
    end

    take_path = "#{takes_path}/#{rows.first.fetch('take_id')}"
    new_values = ['', 'étape / b) suivante']
    post "#{take_path}/update", answers: { list.id.to_s => new_values }
    assert last_response.redirect?

    updated = saved_answers.execute(list.id).first
    assert_equal 'a)  / b) étape / b) suivante', updated.fetch('answer_content')
    assert_equal new_values.map(&:length).join(','), updated.fetch('list_input_lengths')
    get "#{take_path}/edit"
    assert last_response.ok?
    assert_list_inputs(list.id, new_values)
  end


  def test_results_classify_lists_by_entered_content
    form = create_form('List results')
    list = Field.create('List of ten', 'single_line_list', form.id, 10)
    exercise_path = "/exercises/#{form.id}"
    post "#{exercise_path}/complete"
    assert last_response.redirect?
    assert_equal 'Answering', Form.find(form.id).status
    cases = {
      'No answer' => [],
      'Short answer' => Array.new(9, '') + ['é' * 100],
      'Long answer' => Array.new(9, '') + ['é' * 101]
    }

    cases.each do |label, values|
      post "#{exercise_path}/takes", answers: { list.id.to_s => values }
      assert last_response.redirect?, label
    end

    get "#{exercise_path}/results"
    assert last_response.ok?
    assert_equal cases.keys, last_response.body.scan(/aria-label="(No answer|Short answer|Long answer)"/).flatten
    assert_equal 'a)  / b)  / c)  / d)  / e)  / f)  / g)  / h)  / i)  / j) ',
                 form.result_rows.first.fetch(:answers).fetch(list.id).answer_content
  end


  def test_invalid_title_keeps_the_title_and_shows_the_validation_message
    title = '<Titre>' + 'x' * 24

    post '/exercises', exercise: { title: title }
    assert_validation_message 'The title must be 30 characters or fewer.'
    assert_input_value 'exercise[title]', title
    assert_page_layout 'heading managing'
    assert_equal 0, count('forms')
  end


  def test_invalid_field_creation_and_update_keep_the_submitted_choices
    form = create_form('Questions')
    fields_path = "/exercises/#{form.id}/fields"

    post fields_path, field: { label: '   ', value_kind: 'single_line_list', nb_input: '4' }
    assert_validation_message 'Enter a label.'
    assert_input_value 'field[label]', '   '
    assert_selected_option 'single_line_list'
    assert_selected_option '4'
    assert_equal 0, count('fields')

    field = Field.create('Question initiale', 'single_line', form.id)
    label = '<Question>' + 'x' * 41

    post "#{fields_path}/#{field.id}/update", field: { label: label, value_kind: 'single_line_list', nb_input: '7' }
    assert_validation_message 'The label must be 50 characters or fewer.'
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

    post "#{path}/takes", answers: values
    assert_validation_message 'An answer must be 2000 characters or fewer.'
    list_values.each { |value| assert_input_value("answers[#{list.id}][]", value) }
    assert_includes last_response.body, Rack::Utils.escape_html(note_value)
    assert_equal 0, count('answers')

    post "#{path}/takes", answers: { list.id.to_s => %w[cat dog], note.id.to_s => 'Contexte initial' }
    assert last_response.redirect?
    take = form.result_rows.first
    before = take.fetch(:answers).transform_values(&:answer_content)
    take_path = "#{path}/takes/#{take.fetch(:id)}"
    update_path = "#{take_path}/update"
    updated_note = "Brouillon <modifié>\n#{'m' * Answer::MAX_CONTENT_LENGTH}"

    get "#{take_path}/edit"
    assert last_response.ok?
    %w[cat dog].each { |value| assert_input_value("answers[#{list.id}][]", value) }

    post update_path, answers: values.merge(note.id.to_s => updated_note)
    assert_validation_message 'An answer must be 2000 characters or fewer.'
    list_values.each { |value| assert_input_value("answers[#{list.id}][]", value) }
    assert_includes last_response.body, Rack::Utils.escape_html(updated_note)
    assert_equal 2, count('answers')
    assert_equal before, form.result_rows.first.fetch(:answers).transform_values(&:answer_content)

    corrected_note = 'Brouillon <corrigé>'
    post update_path, answers: { list.id.to_s => %w[chat chien], note.id.to_s => corrected_note }
    assert last_response.redirect?
    assert_equal 2, count('answers')
    assert_equal corrected_note, form.result_rows.first.fetch(:answers).fetch(note.id).answer_content
  end


  def test_publishing_without_questions_shows_the_validation_message_and_logo
    form = create_form('Sans question')

    post "/exercises/#{form.id}/complete"
    assert_validation_message "Add at least one question before publishing the exercise."
    assert_match(%r{<header class="heading error">.*?src="/assets/logo\.png".*?</header>}m, last_response.body)
    assert_equal 'Building', Form.find(form.id).status
  end


  def test_error_422_page_links_back_only_to_this_site
    form = create_form('Sans question')
    fields_path = "/exercises/#{form.id}/fields"

    post "/exercises/#{form.id}/complete", {}, 'HTTP_REFERER' => "http://example.org#{fields_path}"
    assert_validation_message "Add at least one question before publishing the exercise."
    assert_includes last_response.body, %(href="#{fields_path}")

    post "/exercises/#{form.id}/complete", {}, 'HTTP_REFERER' => '//evil.example/page'
    refute_includes last_response.body, 'evil.example'
    refute_includes last_response.body, 'Go back'
  end


  def test_actions_respect_exercise_status
    building = create_form('En construction', 'Building', ['Question'])
    answering = create_form('En réponse', 'Answering', ['Question'])
    closed = create_form('Fermé', 'Closed', ['Question'])

    [building, closed].each do |form|
      post "/exercises/#{form.id}/takes", answers: { form.fields.first.id.to_s => 'Réponse' }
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
    assert_includes last_response.body, 'Exercise not found.'

    get '/adresse-inconnue'
    assert_equal 404, last_response.status
    assert_includes last_response.body, "The requested page does not exist."

    get '/exercises/abc/fields'
    assert_equal 404, last_response.status

    get "/exercises/#{answering_form.id}/results/fields/#{other_field.id}"
    assert_equal 404, last_response.status

    get "/exercises/#{form.id}/fields/#{other_field.id}/edit", {}, 'HTTP_REFERER' => "http://example.org/exercises/#{form.id}/fields"
    assert_equal 404, last_response.status
    assert_includes last_response.body, 'Question not found.'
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
    Take.create(form.id, field_ids.to_h { |id| [id, 'Réponse'] })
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
    Take.create(form.id, cat => 'cat', dog => 'dog')
    Take.create(form.id, cat => 'kat', dog => 'hond')
    DB.query("UPDATE takes SET take_datetime = '2026-01-01 10:00:00'")

    first_take, second_take = form.result_rows
    assert_equal 2, count('takes')
    refute_nil second_take
    assert_equal %w[cat dog], first_take[:answers].values.map(&:answer_content)
    assert_equal %w[kat hond], second_take[:answers].values.map(&:answer_content)

    post "/exercises/#{form.id}/takes/#{second_take[:id]}/update", answers: { cat => 'katze', dog => 'hund' }
    assert last_response.redirect?

    rows = form.result_rows.to_h { |row| [row[:id], row[:answers].values.map(&:answer_content)] }
    assert_equal %w[cat dog], rows[first_take[:id]]
    assert_equal %w[katze hund], rows[second_take[:id]]
    assert_equal 4, count('answers')
  end


  def test_pages_only_load_the_requested_take_field_or_status
    form = create_form('Filtres', 'Answering', %w[Ville Pays])
    city, country = form.fields.map { |field| field.id.to_s }
    Take.create(form.id, city => 'Berne', country => 'Suisse')
    Take.create(form.id, city => 'Rome', country => 'Italie')
    first_take, second_take = form.result_rows
    create_form('Brouillon', 'Building', ['Question'])
    create_form('Fermé', 'Closed', ['Question'])

    found = Take.find(form.id, second_take[:id])
    assert_equal second_take[:id], found[:id]
    assert_equal %w[Rome Italie], found[:answers].values.map(&:answer_content)
    assert_nil Take.find(form.id, second_take[:id] + 1000)

    get "/exercises/#{form.id}/takes/#{first_take[:id]}"
    assert_includes last_response.body, 'Berne'
    refute_includes last_response.body, 'Rome'

    get "/exercises/#{form.id}/results/fields/#{city}"
    assert_includes last_response.body, 'Berne'
    assert_includes last_response.body, 'Rome'
    refute_includes last_response.body, 'Suisse'
    assert_operator last_response.body.index('Berne'), :<, last_response.body.index('Rome')

    get '/exercises/answering'
    assert_includes last_response.body, 'Filtres'
    refute_includes last_response.body, 'Brouillon'
    refute_includes last_response.body, 'Fermé'
  end


  def test_take_of_another_exercise_cannot_be_edited
    form = create_form('Exercice A', 'Answering', ['Question A'])
    other_form = create_form('Exercice B', 'Answering', ['Question B'])
    Take.create(other_form.id, other_form.fields.first.id.to_s => 'Réponse B')
    other_take_id = other_form.result_rows.first[:id]

    get "/exercises/#{form.id}/takes/#{other_take_id}"
    assert_equal 404, last_response.status

    post "/exercises/#{form.id}/takes/#{other_take_id}/update", answers: { form.fields.first.id.to_s => 'Piratée' }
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
          "/exercises/#{form.id}/takes",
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
    assert_includes body, '<html lang="en">'
    assert_includes body, '<meta name="viewport" content="width=device-width, initial-scale=1" />'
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

  def assert_list_inputs(field_id, values)
    inputs = last_response.body.scan(/<input\b[^>]*>/)
    values.each_with_index do |value, index|
      input_id = "answer_#{field_id}_#{index + 1}"
      input = inputs.find { |tag| tag.include?(%(id="#{input_id}")) }
      refute_nil input
      assert_includes input, %(value="#{Rack::Utils.escape_html(value)}")
    end
  end

  def assert_selected_option(value)
    option = last_response.body.scan(/<option\b[^>]*>/).find { |tag| tag.include?(%(value="#{value}")) }
    assert_match(/\sselected(?:[=\s>])/, option)
  end
end
