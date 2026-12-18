class Answer
  MAX_CONTENT_LENGTH = 2000

  class ListLengthError < ValidationError
    attr_reader :overflows

    def initialize(overflows)
      @overflows = overflows
      super("Une liste dépasse la limite de #{MAX_CONTENT_LENGTH} caractères.")
    end
  end

  # letter shown before each input of a list, and stored before each of its lines : 'a)', 'b)', ... ; from Claude
  def self.list_marker(index)
    "#{('a'.ord + index).chr})"
  end

  def self.list_text_limit(input_count)
    MAX_CONTENT_LENGTH - format_list([], input_count).length
  end

  attr_reader :id, :field_id, :take_id, :take_datetime, :answer_content, :status

  def initialize(attributes)
    @id = attributes['id']
    @field_id = attributes['field_id']
    @take_id = attributes['take_id']
    @take_datetime = attributes['take_datetime']
    @answer_content = attributes['answer_content']
    @status = attributes['status']
  end

  def self.all_for_form(form_id)
    rows = DB.prepare(<<~SQL).execute(form_id)
      SELECT answers.id, answers.field_id, answers.take_id, takes.take_datetime,
             answers.answer_content, answers.status, answers.nb_input, fields.type AS field_type
      FROM answers
      INNER JOIN takes ON takes.id = answers.take_id
      INNER JOIN fields ON fields.id = answers.field_id
      WHERE takes.form_id = ?
      ORDER BY takes.take_datetime, takes.id, answers.field_id
    SQL
    rows.map do |row|
      # Le gabarit seul est une réponse vide, même si la chaîne contient ses repères.
      if row['field_type'] == 'single_line_list'
        content_without_spaces = row['answer_content'].to_s.gsub(/[[:space:]]+/, '')
        empty_template = format_list([], row.fetch('nb_input')).delete(' ')
        row['status'] = 'empty' if content_without_spaces == empty_template
      end
      Answer.new(row)
    end
  end

  def self.validate_values!(fields, values)
    raise ValidationError, 'Réponses invalides.' unless values.is_a?(Hash)

    field_ids = fields.map { |field| field.id.to_s }

    raise ValidationError, 'Question invalide pour cet exercice.' unless (values.keys - field_ids).empty?

    overflows = {}
    responses = fields.map do |field|
      value = values[field.id.to_s]
      content = content_for(field, value)

      if content.length > MAX_CONTENT_LENGTH
        unless field.single_line_list?
          raise ValidationError, "Une réponse ne doit pas dépasser #{MAX_CONTENT_LENGTH} caractères."
        end

        overflows[field.id] = content.length - MAX_CONTENT_LENGTH
      end

      [field.id, content]
    end

    raise ListLengthError.new(overflows) unless overflows.empty?

    responses
  end

  def self.content_for(field, value)
    if field.single_line_list?
      lines = value.is_a?(Array) ? value : [value].compact
      unless lines.length <= field.nb_input &&
             lines.all? { |line| line.is_a?(String) && !line.match?(/[\r\n]/) }
        raise ValidationError, 'Liste de réponses invalide.'
      end

      return format_list(lines, field.nb_input)
    end

    raise ValidationError, 'Réponse invalide.' unless value.nil? || value.is_a?(String)

    value.to_s
  end

  def self.format_list(lines, input_count)
    input_count.times.map do |index|
      "#{list_marker(index)} #{lines[index]}"
    end.join(' / ')
  end
  private_class_method :content_for, :format_list

  def self.create_for_form(form_id, values)
    fields = Field.all_for_form(form_id)
    responses = validate_values!(fields, values)
    input_counts = fields.to_h { |field| [field.id, field.nb_input] }

    DB.query('START TRANSACTION')
    begin
      # every submission creates a take, and all answers are tied to that take
      DB.prepare('INSERT INTO takes (take_datetime, form_id) VALUES (?, ?)').execute(Time.now, form_id)
      take_id = DB.last_id

      statement = DB.prepare('INSERT INTO answers (answer_content, field_id, take_id, nb_input) VALUES (?, ?, ?, ?)')
      responses.each do |field_id, content|
        statement.execute(content, field_id, take_id, input_counts.fetch(field_id))
      end
      DB.query('COMMIT')
    rescue StandardError
      DB.query('ROLLBACK')
      raise
    end
  end

  # 1 take = 1 line, in chronological order, with all answers tied to each question
  def self.result_rows_for_form(form_id)
    all_for_form(form_id).group_by(&:take_id).map do |take_id, answers|
      {
        id: take_id,
        date: answers.first.take_datetime,
        answers: answers.to_h { |answer| [answer.field_id, answer] }
      }
    end
  end

  def self.update_attempt(form_id, take_id, values)
    DB.query('START TRANSACTION')
    begin
      # Vérification du statut de l'exercice
      form_row = DB.prepare(
        'SELECT status FROM forms WHERE id = ? FOR UPDATE'
      ).execute(form_id).first

      raise ValidationError, 'Exercice introuvable.' unless form_row
      raise ValidationError, 'Cet exercice est clôturé : modification interdite.' unless form_row['status'] == 'Answering'

      # La tentative doit appartenir à cet exercice
      take_row = DB.prepare('SELECT id FROM takes WHERE id = ? AND form_id = ?').execute(take_id, form_id).first
      raise ValidationError, 'Tentative introuvable.' unless take_row

      fields = Field.all_for_form(form_id)
      responses = validate_values!(fields, values)
      input_counts = fields.to_h { |field| [field.id, field.nb_input] }

      # Nouvelle date de modification
      DB.prepare('UPDATE takes SET take_datetime = ? WHERE id = ?').execute(Time.now, take_row['id'])

      # Grâce à la contrainte UNIQUE (take_id, field_id), une réponse existante est
      # mise à jour, et une réponse manquante est créée.
      statement = DB.prepare(<<~SQL)
        INSERT INTO answers (answer_content, field_id, take_id, nb_input) VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE answer_content = VALUES(answer_content), nb_input = VALUES(nb_input)
      SQL
      responses.each do |field_id, content|
        statement.execute(content, field_id, take_row['id'], input_counts.fetch(field_id))
      end

      DB.query('COMMIT')
    rescue StandardError
      DB.query('ROLLBACK')
      raise
    end
  end

  def empty?
    @status == 'empty'
  end

  def long?
    @status == 'answered_long'
  end

  def list_values(input_count)
    content = @answer_content.to_s
    input_count.times.map do |index|
      prefix = "#{Answer.list_marker(index)} "
      start = content.start_with?(prefix) ? prefix.length : 0
      next_marker = " / #{Answer.list_marker(index + 1)} "
      stop = index < input_count - 1 ? content.index(next_marker, start) : nil
      value = stop ? content[start...stop] : content[start..]
      content = stop ? content[(stop + 3)..] : ''
      value.to_s
    end
  end

  def detail_content
    return if empty? && @answer_content.to_s.match?(/\A[[:space:]]*\z/)

    @answer_content
  end
end

