class Answer
  MAX_CONTENT_LENGTH = 2000
  LONG_CONTENT_THRESHOLD = 100
  LIST_LABEL_LENGTH = "a) ".length # length of the marker and its space before each line of a list
  LIST_SEPARATOR = " / ".freeze

  class ListLengthError < ValidationError
    attr_reader :overflows

    def initialize(overflows)
      @overflows = overflows
      super("A list exceeds the #{MAX_CONTENT_LENGTH}-character limit.")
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
    @list_input_lengths = attributes['list_input_lengths']
    @status = attributes['status']
    @status = list_status(attributes.fetch('nb_input')) if attributes['field_type'] == 'single_line_list'
  end

  def self.all_for_form(form_id)
    rows = DB.prepare(<<~SQL).execute(form_id)
      SELECT answers.id, answers.field_id, answers.take_id, takes.take_datetime,
             answers.answer_content, answers.status, answers.nb_input,
             answers.list_input_lengths, fields.type AS field_type
      FROM answers
      INNER JOIN takes ON takes.id = answers.take_id
      INNER JOIN fields ON fields.id = answers.field_id
      WHERE takes.form_id = ?
      ORDER BY takes.take_datetime, takes.id, answers.field_id
    SQL
    rows.map { |row| Answer.new(row) }
  end

  def self.validate_values!(fields, values)
    validated_rows(fields, values).map { |field_id, content| [field_id, content] }
  end

  def self.validated_rows(fields, values)
    raise ValidationError, 'Invalid answers.' unless values.is_a?(Hash)

    field_ids = fields.map { |field| field.id.to_s }

    raise ValidationError, 'Invalid question for this exercise.' unless (values.keys - field_ids).empty?

    overflows = {}
    responses = fields.map do |field|
      value = values[field.id.to_s]
      content, input_lengths = content_and_lengths_for(field, value)

      if content.length > MAX_CONTENT_LENGTH
        unless field.single_line_list?
          raise ValidationError, "An answer must be #{MAX_CONTENT_LENGTH} characters or fewer."
        end

        overflows[field.id] = content.length - MAX_CONTENT_LENGTH
      end

      [field.id, content, field.nb_input, input_lengths]
    end

    raise ListLengthError.new(overflows) unless overflows.empty?

    responses
  end

  def self.content_and_lengths_for(field, value)
    if field.single_line_list?
      lines = value.is_a?(Array) ? value : [value].compact
      unless lines.length <= field.nb_input &&
             lines.all? { |line| line.is_a?(String) && !line.match?(/[\r\n]/) }
        raise ValidationError, 'Invalid list of answers.'
      end

      # Keep the template readable while recording which characters belong to each input.
      lengths = field.nb_input.times.map { |index| lines[index].to_s.length }
      return [format_list(lines, field.nb_input), lengths.join(',')]
    end

    raise ValidationError, 'Invalid answer.' unless value.nil? || value.is_a?(String)

    [value.to_s, nil]
  end

  def self.format_list(lines, input_count)
    input_count.times.map do |index|
      "#{list_marker(index)} #{lines[index]}"
    end.join(LIST_SEPARATOR)
  end
  private_class_method :validated_rows, :content_and_lengths_for, :format_list

  def self.create_for_form(form_id, values)
    fields = Field.all_for_form(form_id)
    responses = validated_rows(fields, values)

    DB.query('START TRANSACTION')
    begin
      # every submission creates a take, and all answers are tied to that take
      DB.prepare('INSERT INTO takes (take_datetime, form_id) VALUES (?, ?)').execute(Time.now, form_id)
      take_id = DB.last_id

      statement = DB.prepare(<<~SQL)
        INSERT INTO answers (answer_content, field_id, take_id, nb_input, list_input_lengths)
        VALUES (?, ?, ?, ?, ?)
      SQL
      responses.each do |field_id, content, input_count, input_lengths|
        statement.execute(content, field_id, take_id, input_count, input_lengths)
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

  def self.update_take(form_id, take_id, values)
    DB.query('START TRANSACTION')
    begin
      # Vérification du statut de l'exercice
      form_row = DB.prepare(
        'SELECT status FROM forms WHERE id = ? FOR UPDATE'
      ).execute(form_id).first

      raise ValidationError, 'Exercise not found.' unless form_row
      raise ValidationError, 'This exercise is closed for editing.' unless form_row['status'] == 'Answering'

      # La tentative doit appartenir à cet exercice
      take_row = DB.prepare('SELECT id FROM takes WHERE id = ? AND form_id = ?').execute(take_id, form_id).first
      raise ValidationError, 'Take not found.' unless take_row

      fields = Field.all_for_form(form_id)
      responses = validated_rows(fields, values)

      # Nouvelle date de modification
      DB.prepare('UPDATE takes SET take_datetime = ? WHERE id = ?').execute(Time.now, take_row['id'])

      # Grâce à la contrainte UNIQUE (take_id, field_id), une réponse existante est
      # mise à jour, et une réponse manquante est créée.
      statement = DB.prepare(<<~SQL)
        INSERT INTO answers (answer_content, field_id, take_id, nb_input, list_input_lengths)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE answer_content = VALUES(answer_content),
                                nb_input = VALUES(nb_input),
                                list_input_lengths = VALUES(list_input_lengths)
      SQL
      responses.each do |field_id, content, input_count, input_lengths|
        statement.execute(content, field_id, take_row['id'], input_count, input_lengths)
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
    values = list_values_from_lengths(content, input_count)
    return values if values

    input_count.times.map do |index|
      prefix = "#{Answer.list_marker(index)} "
      start = content.start_with?(prefix) ? prefix.length : 0
      next_marker = "#{LIST_SEPARATOR}#{Answer.list_marker(index + 1)} "
      stop = index < input_count - 1 ? content.index(next_marker, start) : nil
      value = stop ? content[start...stop] : content[start..]
      content = stop ? content[(stop + LIST_SEPARATOR.length)..] : ''
      value.to_s
    end
  end

  def detail_content
    return if empty? && @answer_content.to_s.match?(/\A[[:space:]]*\z/)

    @answer_content
  end

  private

  def list_values_from_lengths(content, input_count)
    return unless @list_input_lengths&.match?(/\A[0-9]+(?:,[0-9]+)*\z/)

    lengths = @list_input_lengths.split(',').map(&:to_i)
    return unless lengths.length == input_count

    template_length = input_count * LIST_LABEL_LENGTH + (input_count - 1) * LIST_SEPARATOR.length
    return unless content.length == template_length + lengths.sum

    offset = LIST_LABEL_LENGTH
    lengths.map do |length|
      value = content[offset, length]
      offset += length + LIST_SEPARATOR.length + LIST_LABEL_LENGTH
      value
    end
  end

  def list_status(input_count)
    values = list_values(input_count)
    return 'empty' if values.all? { |value| value.match?(/\A[[:space:]]*\z/) }
    return 'answered_long' if values.sum(&:length) > LONG_CONTENT_THRESHOLD

    'answered'
  end
end

