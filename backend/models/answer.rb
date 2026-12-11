class Answer
  MAX_CONTENT_LENGTH = 2000

  class ListLengthError < ValidationError
    attr_reader :overflows

    def initialize(overflows)
      @overflows = overflows
      super("Une liste dépasse la limite de #{MAX_CONTENT_LENGTH} caractères.")
    end
  end

  def self.list_text_limit(input_count)
    MAX_CONTENT_LENGTH - format_list([], input_count).length
  end

  attr_reader :id, :field_id, :answer_content, :answer_datetime, :status

  def initialize(attributes)
    @id = attributes['id']
    @field_id = attributes['field_id']
    @answer_content = attributes['answer_content']
    @answer_datetime = attributes['answer_datetime']
    @status = attributes['status']
  end

  def self.all_for_form(form_id)
    rows = DB.prepare(<<~SQL).execute(form_id)
      SELECT answers.id, answers.field_id, answers.answer_content, answers.answer_datetime,
             answers.status, answers.nb_input, fields.type AS field_type
      FROM answers
      INNER JOIN fields ON fields.id = answers.field_id
      WHERE fields.form_id = ?
      ORDER BY answers.answer_datetime IS NULL, answers.answer_datetime, answers.id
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
      letter = ('a'.ord + index).chr
      "#{letter}) #{lines[index]}"
    end.join(' / ')
  end
  private_class_method :content_for, :format_list

  def self.create_for_form(form_id, values)
    fields = Field.all_for_form(form_id)
    responses = validate_values!(fields, values)
    input_counts = fields.to_h { |field| [field.id, field.nb_input] }

    submitted_at = Time.now
    DB.query('START TRANSACTION')
    begin
      statement = DB.prepare('INSERT INTO answers (answer_content, answer_datetime, field_id, nb_input) VALUES (?, ?, ?, ?)')
      responses.each do |field_id, content|
        statement.execute(content, submitted_at, field_id, input_counts.fetch(field_id))
      end
      DB.query('COMMIT')
    rescue StandardError
      DB.query('ROLLBACK')
      raise
    end
    responses.length
  end

  def self.result_rows_for_form(form_id)
    answers_by_date = all_for_form(form_id).group_by { |answer| answer.answer_datetime }
    result_rows = []

    answers_by_date.each do |date, answers|
      answers_by_field = answers.group_by { |answer| answer.field_id }
      answers_by_field.values.map(&:length).max.times do |index|
        attempt_answers = answers_by_field.transform_values { |values| values[index] }
        result_rows << {
          # Une réponse de cette ligne fournit un identifiant unique au lien.
          id: attempt_answers.values.compact.map(&:id).min,
          date: date,
          answers: attempt_answers
        }
      end
    end

    result_rows
  end

  def self.update_attempt(form_id, attempt_id, values)
    DB.query('START TRANSACTION')
    begin
      # Vérification du statut de l'exercice
      form_row = DB.prepare(
        'SELECT status FROM forms WHERE id = ? FOR UPDATE'
      ).execute(form_id).first

      raise ValidationError, 'Exercice introuvable.' unless form_row
      raise ValidationError, 'Cet exercice est clôturé : modification interdite.' unless form_row['status'] == 'Answering'

      fields = Field.all_for_form(form_id)

      attempt = result_rows_for_form(form_id).find do |row|
        row[:id].to_s == attempt_id.to_s
      end

      raise ValidationError, 'Tentative introuvable.' unless attempt

      responses = validate_values!(fields, values)

      # Nouvelle date de modification
      submitted_at = Time.now

      input_counts = fields.to_h { |field| [field.id, field.nb_input] }

      statement_update = DB.prepare(
        'UPDATE answers SET answer_content = ?, answer_datetime = ?, nb_input = ? WHERE id = ? AND field_id = ?'
      )

      statement_insert = DB.prepare(
        'INSERT INTO answers (answer_content, answer_datetime, field_id, nb_input) VALUES (?, ?, ?, ?)'
      )

      responses.each do |field_id, content|
        answer = attempt[:answers][field_id]

        if answer
          statement_update.execute(
            content,
            submitted_at,
            input_counts.fetch(field_id),
            answer.id,
            field_id
          )
        else
          statement_insert.execute(
            content,
            submitted_at,
            field_id,
            input_counts.fetch(field_id)
          )
        end
      end

      DB.query('COMMIT')
      responses.length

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
      prefix = "#{('a'.ord + index).chr}) "
      start = content.start_with?(prefix) ? prefix.length : 0
      next_marker = " / #{('a'.ord + index + 1).chr}) "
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

