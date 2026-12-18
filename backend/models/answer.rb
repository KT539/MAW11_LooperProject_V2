class Answer
  MAX_CONTENT_LENGTH = 2000
  LONG_CONTENT_THRESHOLD = 100
  LIST_LABEL_LENGTH = "a) ".length # length of the marker and its space before each line of a list
  LIST_SEPARATOR = " / ".freeze

  # raised when one or more lists are too long ; overflows gives the number of extra characters by field id
  class ListLengthError < ValidationError
    attr_reader :overflows

    # overflows : { field_id => number of characters over the limit }
    def initialize(overflows)
      @overflows = overflows
      super("A list exceeds the #{MAX_CONTENT_LENGTH}-character limit.")
    end

    # message shown under each list that is too long, by field id
    def field_messages
      @overflows.transform_values do |excess|
        characters = excess == 1 ? 'character' : 'characters'
        "Remove #{excess} #{characters} from this list. The #{MAX_CONTENT_LENGTH}-character limit includes labels and separators."
      end
    end
  end

  # letter shown before each input of a list, and stored before each of its lines : 'a)', 'b)', ... ; from Claude
  def self.list_marker(index)
    "#{('a'.ord + index).chr})"
  end

  # number of characters left for the text of a list, once its markers and separators are counted
  def self.list_text_limit(input_count)
    MAX_CONTENT_LENGTH - format_list([], input_count).length
  end

  attr_reader :id, :field_id, :take_id, :take_datetime, :answer_content, :status

  # attributes is a row of the database ; the status of a list is computed from its entered text only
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

  # answers of an exercise ; take_id and field_id narrow them down to one take or one field
  def self.all_for_form(form_id, take_id: nil, field_id: nil)
    conditions = ['takes.form_id = ?']
    values = [form_id]
    if take_id
      conditions << 'takes.id = ?'
      values << take_id
    end
    if field_id
      conditions << 'answers.field_id = ?'
      values << field_id
    end

    rows = DB.prepare(<<~SQL).execute(*values)
      SELECT answers.id, answers.field_id, answers.take_id, takes.take_datetime,
             answers.answer_content, answers.status, answers.nb_input,
             answers.list_input_lengths, fields.type AS field_type
      FROM answers
      INNER JOIN takes ON takes.id = answers.take_id
      INNER JOIN fields ON fields.id = answers.field_id
      WHERE #{conditions.join(' AND ')}
      ORDER BY takes.take_datetime, takes.id, answers.field_id
    SQL
    rows.map { |row| Answer.new(row) }
  end

  # same validation as validate_rows!, but returns only [field_id, content] for each field
  def self.validate_values!(fields, values)
    validate_rows!(fields, values).map { |field_id, content| [field_id, content] }
  end

  # returns one row per field : [field_id, content, nb_input, list_input_lengths], ready to be saved
  def self.validate_rows!(fields, values)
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

  # returns the content to store, and the length of each input for a list (nil otherwise)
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

  # builds the stored text of a list, e.g. 'a) first / b) second'
  def self.format_list(lines, input_count)
    input_count.times.map do |index|
      "#{list_marker(index)} #{lines[index]}"
    end.join(LIST_SEPARATOR)
  end
  private_class_method :content_and_lengths_for, :format_list

  # saves the validated rows of a take ; thanks to the UNIQUE (take_id, field_id) constraint,
  # an existing answer is updated and a missing one is created
  def self.save_all(take_id, rows)
    statement = DB.prepare(<<~SQL)
      INSERT INTO answers (answer_content, field_id, take_id, nb_input, list_input_lengths)
      VALUES (?, ?, ?, ?, ?)
      ON DUPLICATE KEY UPDATE answer_content = VALUES(answer_content),
                              nb_input = VALUES(nb_input),
                              list_input_lengths = VALUES(list_input_lengths)
    SQL
    rows.each do |field_id, content, input_count, input_lengths|
      statement.execute(content, field_id, take_id, input_count, input_lengths)
    end
  end

  # true when nothing was entered
  def empty?
    @status == 'empty'
  end

  # true when more than LONG_CONTENT_THRESHOLD characters were entered
  def long?
    @status == 'answered_long'
  end

  # text of each input of a list ; old answers without stored lengths are split on their markers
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

  # content shown on the detail pages, or nil when there is no answer
  def detail_content
    return if empty? && @answer_content.to_s.match?(/\A[[:space:]]*\z/)

    @answer_content
  end

  private

  # cuts the stored text with the stored lengths ; returns nil if they don't match the content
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

  # status of a list, based on the text of its inputs without markers and separators
  def list_status(input_count)
    values = list_values(input_count)
    return 'empty' if values.all? { |value| value.match?(/\A[[:space:]]*\z/) }
    return 'answered_long' if values.sum(&:length) > LONG_CONTENT_THRESHOLD

    'answered'
  end
end

