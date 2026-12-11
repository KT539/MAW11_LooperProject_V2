# Represents a response in the answers table and processes answers for an exercise.
# Class methods such as Answer.method_name work with SQL data or form submissions.
# Methods without self. read a particular response already loaded into an Answer object.
class Answer
  # Maximum length of the stored answer text, including the markers used in a list.
  MAX_CONTENT_LENGTH = 2000

  # Specialized error for one or more lists that exceed the length limit.
  # This ValidationError also carries the identifiers of the affected questions.
  class ListLengthError < ValidationError
    # The error.overflows reader exposes overflow amounts to the form controller.
    attr_reader :overflows

    # overflows is a Hash mapping each question id to its excess character count.
    # The controller can preserve the inputs and display an error beside each affected list.
    def initialize(overflows)
      @overflows = overflows
      # super calls the inherited error constructor and passes it the shared message.
      # String interpolation inserts the limit defined in Answer into that message.
      super("Une liste dépasse la limite de #{MAX_CONTENT_LENGTH} caractères.")
    end
  end

  # Calculates the space available for the text in a list with input_count entries.
  # The empty template already contains letters and separators, which count toward the total limit.
  def self.list_text_limit(input_count)
    MAX_CONTENT_LENGTH - format_list([], input_count).length
  end

  # These readers expose attributes through answer.id, answer.status and the other names.
  # field_id links the response to a question, which in turn belongs to an exercise.
  attr_reader :id, :field_id, :answer_content, :answer_datetime, :status

  # Initializes a response from the attributes Hash, usually obtained from a SQL row.
  # Its keys are strings, and the @... variables store this object's data.
  def initialize(attributes)
    @id = attributes['id']
    @field_id = attributes['field_id']
    @answer_content = attributes['answer_content']
    @answer_datetime = attributes['answer_datetime']
    @status = attributes['status']
  end

  # Loads answers to the questions belonging to the exercise identified by form_id.
  # Returns an array of Answer objects, or an empty array if there are no responses.
  def self.all_for_form(form_id)
    # The <<~SQL heredoc defines a multiline query with its common indentation removed.
    # INNER JOIN links each response to its question so the query can filter by exercise.
    # execute supplies form_id to ?, keeping the value separate from the prepared SQL text.
    # answers.nb_input preserves the entry count stored with the response.
    # field_type is an alias for the question's type, used after reading the rows.
    # The ordering puts populated dates before NULL dates, then sorts by date and id.
    rows = DB.prepare(<<~SQL).execute(form_id)
      SELECT answers.id, answers.field_id, answers.answer_content, answers.answer_datetime,
             answers.status, answers.nb_input, fields.type AS field_type
      FROM answers
      INNER JOIN fields ON fields.id = answers.field_id
      WHERE fields.form_id = ?
      ORDER BY answers.answer_datetime IS NULL, answers.answer_datetime, answers.id
    SQL
    # map processes each SQL Hash and builds the object that replaces it in the returned array.
    rows.map do |row|
      # A list may contain only its markers, without any text entered by the user.
      # SQL counts these markers as content, so the model adjusts the status for display.
      if row['field_type'] == 'single_line_list'
        # gsub removes whitespace before comparing the content with the empty template.
        # fetch uses the nb_input stored with this response, rather than the question's current count.
        content_without_spaces = row['answer_content'].to_s.gsub(/[[:space:]]+/, '')
        empty_template = format_list([], row.fetch('nb_input')).delete(' ')
        # Only the in-memory Hash changes, without an UPDATE to the status stored in SQL.
        row['status'] = 'empty' if content_without_spaces == empty_template
      end
      Answer.new(row)
    end
  end

  # Validates the values received for the exercise's questions in fields.
  # fields is an array of Field objects, and values must be a Hash keyed by question id strings.
  # Returns an array of pairs mapping each numeric question id to the content to store.
  def self.validate_values!(fields, values)
    # Rejects a string or an array supplied instead of the expected Hash.
    raise ValidationError, 'Réponses invalides.' unless values.is_a?(Hash)

    # HTTP parameter keys are strings, so the allowed question ids are converted to strings too.
    field_ids = fields.map { |field| field.id.to_s }

    # Array subtraction keeps received keys that are not in the allowed set.
    # A nonempty result means the submission refers to a question outside this exercise.
    raise ValidationError, 'Question invalide pour cet exercice.' unless (values.keys - field_ids).empty?

    # Collects oversized lists so several validation errors can be reported together.
    overflows = {}
    # map visits every question, including those omitted from the submission.
    # A missing value becomes nil, and content_for handles it according to the question type.
    responses = fields.map do |field|
      value = values[field.id.to_s]
      content = content_for(field, value)

      # The length check applies to the final text, including list markers and separators.
      if content.length > MAX_CONTENT_LENGTH
        # An oversized simple response immediately raises a ValidationError.
        # Lists follow a separate path so the overflow amount can be recorded for each question.
        unless field.single_line_list?
          raise ValidationError, "Une réponse ne doit pas dépasser #{MAX_CONTENT_LENGTH} caractères."
        end

        # The overflow is the difference between the generated length and the allowed limit.
        overflows[field.id] = content.length - MAX_CONTENT_LENGTH
      end

      # This pair becomes an element of responses and is later reused by the SQL statements.
      [field.id, content]
    end

    # This exception carries every list overflow found during the iteration.
    # No SQL records have been written during this validation phase.
    raise ListLengthError.new(overflows) unless overflows.empty?

    responses
  end

  # Prepares the text to store for question field from the submitted value.
  # For a list, value may be an array of lines or a single value.
  # For another question type, only a string or an absent value is accepted.
  def self.content_for(field, value)
    if field.single_line_list?
      # Keeps an array as received. Otherwise, creates an array and removes a possible nil.
      lines = value.is_a?(Array) ? value : [value].compact
      # The received array must contain between zero and nb_input entries.
      # all? requires each entry to be a string without carriage returns or line feeds.
      unless lines.length <= field.nb_input &&
             lines.all? { |line| line.is_a?(String) && !line.match?(/[\r\n]/) }
        raise ValidationError, 'Liste de réponses invalide.'
      end

      # return ends the method here for a list after adding all its markers.
      return format_list(lines, field.nb_input)
    end

    # Arrays, Hash values and other types are not valid simple responses.
    raise ValidationError, 'Réponse invalide.' unless value.nil? || value.is_a?(String)

    # nil becomes an empty string, allowing an unanswered question to be stored.
    value.to_s
  end

  # Formats the text in lines as a string with exactly input_count markers.
  # Missing entries are interpolated as empty text while preserving their letter markers.
  def self.format_list(lines, input_count)
    # times.map visits indices from zero to input_count minus one and collects the strings.
    input_count.times.map do |index|
      # ord gets the code for the letter a, then chr converts the offset code back into a letter.
      letter = ('a'.ord + index).chr
      "#{letter}) #{lines[index]}"
    end.join(' / ')
  end
  # These two methods remain internal helpers called without an explicit receiver.
  # Controllers use the public validation and persistence methods instead.
  private_class_method :content_for, :format_list

  # Stores a complete submission for exercise form_id.
  # values is the Hash of submitted inputs, keyed by question id strings.
  # Returns the number of stored responses, including questions left blank.
  def self.create_for_form(form_id, values)
    fields = Field.all_for_form(form_id)
    responses = validate_values!(fields, values)
    # to_h builds a direct lookup from each question id to its entry count.
    input_counts = fields.to_h { |field| [field.id, field.nb_input] }

    # The responses in this submission share one timestamp so they can be grouped later.
    submitted_at = Time.now
    # The transaction groups all writes into one operation to commit or roll back.
    DB.query('START TRANSACTION')
    begin
      # The statement is prepared once, then reused for every response.
      statement = DB.prepare('INSERT INTO answers (answer_content, answer_datetime, field_id, nb_input) VALUES (?, ?, ?, ?)')
      # Each pair in responses supplies the question id and the validated text.
      # fetch looks up the entry count and reports a missing key instead of returning nil.
      responses.each do |field_id, content|
        statement.execute(content, submitted_at, field_id, input_counts.fetch(field_id))
      end
      # COMMIT makes all INSERT operations permanent if none has failed.
      DB.query('COMMIT')
    rescue StandardError
      # An error in the block rolls back the writes, then raise propagates the same error.
      DB.query('ROLLBACK')
      raise
    end
    responses.length
  end

  # Prepares the result table rows for exercise form_id.
  # The schema has no separate submissions table, so grouping relies on timestamps.
  def self.result_rows_for_form(form_id)
    # group_by maps each exact timestamp to the array of responses with that timestamp.
    # A possible nil timestamp would have its own group without inventing a replacement date.
    answers_by_date = all_for_form(form_id).group_by { |answer| answer.answer_datetime }
    result_rows = []

    # Each iteration handles the responses for one timestamp.
    answers_by_date.each do |date, answers|
      # A second grouping keeps an array per question to preserve duplicate responses.
      answers_by_field = answers.group_by { |answer| answer.field_id }
      # values gets these arrays, map(&:length) gets their sizes, and max selects the largest size.
      # times prepares that many rows so no responses sharing a timestamp are lost.
      # Each group is nonempty, so its maximum size is defined.
      answers_by_field.values.map(&:length).max.times do |index|
        # For this index, keeps one response per question, or nil if its array is shorter.
        attempt_answers = answers_by_field.transform_values { |values| values[index] }
        # << appends a row to the final array with a link id, its timestamp and its responses.
        result_rows << {
          # compact removes nil values, map(&:id) collects the ids, and min selects the smallest one.
          # This response id identifies the result row, rather than a participant.
          id: attempt_answers.values.compact.map(&:id).min,
          date: date,
          answers: attempt_answers
        }
      end
    end

    result_rows
  end

  # Replaces the responses in row attempt_id for exercise form_id.
  # attempt_id is the id selected by result_rows_for_form, not a reference to an attempts table.
  # values contains the new inputs, keyed by question id strings.
  # Returns the number of processed responses after the transaction is committed.
  def self.update_attempt(form_id, attempt_id, values)
    DB.query('START TRANSACTION')
    begin
      # FOR UPDATE locks the exercise during the transaction so its status can be checked
      # without allowing another transaction to modify that row before this operation ends.
      # The ? placeholder receives the exercise id, and first retrieves its row if present.
      form_row = DB.prepare(
        'SELECT status FROM forms WHERE id = ? FOR UPDATE'
      ).execute(form_id).first

      # These checks distinguish a missing exercise from one that is no longer open.
      # Any error reaches rescue and triggers a transaction rollback.
      raise ValidationError, 'Exercice introuvable.' unless form_row
      raise ValidationError, 'Cet exercice est clôturé : modification interdite.' unless form_row['status'] == 'Answering'

      fields = Field.all_for_form(form_id)

      # find visits the result rows and returns the first one with a matching id.
      # The to_s conversions make the numeric id and the HTTP parameter comparable.
      attempt = result_rows_for_form(form_id).find do |row|
        row[:id].to_s == attempt_id.to_s
      end

      raise ValidationError, 'Tentative introuvable.' unless attempt

      responses = validate_values!(fields, values)

      # The new shared timestamp moves the modified responses together in the results.
      submitted_at = Time.now

      # Prepares the questions' current entry counts to copy into the responses.
      input_counts = fields.to_h { |field| [field.id, field.nb_input] }

      # Statements are prepared before the loop, then selected according to whether a response exists.
      # The UPDATE checks both the response id and its association with the question.
      statement_update = DB.prepare(
        'UPDATE answers SET answer_content = ?, answer_datetime = ?, nb_input = ? WHERE id = ? AND field_id = ?'
      )

      statement_insert = DB.prepare(
        'INSERT INTO answers (answer_content, answer_datetime, field_id, nb_input) VALUES (?, ?, ?, ?)'
      )

      # Each validated response is matched with the corresponding cell in the existing row.
      responses.each do |field_id, content|
        answer = attempt[:answers][field_id]

        if answer
          # An existing response is replaced with the new text, timestamp and entry count.
          statement_update.execute(
            content,
            submitted_at,
            input_counts.fetch(field_id),
            answer.id,
            field_id
          )
        else
          # A cell without a stored response requires a new INSERT.
          statement_insert.execute(
            content,
            submitted_at,
            field_id,
            input_counts.fetch(field_id)
          )
        end
      end

      # The final commit preserves all the changes together.
      DB.query('COMMIT')
      responses.length

    rescue StandardError
      # A SQL or validation error rolls back the transaction, then the error is propagated.
      DB.query('ROLLBACK')
      raise
    end
  end


  # Checks whether this response's status indicates no content, without taking any parameters.
  # The status comes from SQL or from the empty-template adjustment in all_for_form.
  def empty?
    @status == 'empty'
  end

  # Checks the long-response status used for the double check mark, without any parameters.
  # SQL computes answered_long above 100 characters, without recalculating the length here.
  def long?
    @status == 'answered_long'
  end

  # Reconstructs input_count input values from the stored text of a list response.
  # input_count comes from the question and determines the number of fields in the editing form.
  def list_values(input_count)
    content = @answer_content.to_s
    # Each iteration extracts an entry and keeps the remaining text for the next one.
    input_count.times.map do |index|
      # The expected prefix follows the alphabet, such as a) followed by b).
      prefix = "#{('a'.ord + index).chr}) "
      # If the prefix is present, extraction starts after it. Otherwise, it starts at the beginning.
      start = content.start_with?(prefix) ? prefix.length : 0
      next_marker = " / #{('a'.ord + index + 1).chr}) "
      # Searches for the next separator, except for the last entry, which takes the rest of the text.
      stop = index < input_count - 1 ? content.index(next_marker, start) : nil
      # The ... range excludes stop so the extracted value does not include the separator.
      value = stop ? content[start...stop] : content[start..]
      # The three removed characters are a space, / and the following space.
      # The next letter is preserved so it can be recognized in the next loop iteration.
      content = stop ? content[(stop + 3)..] : ''
      # map collects a string for every entry, even when no text remains.
      value.to_s
    end
  end

  # Returns the content used by this response's detail pages, without any parameters.
  # A response marked empty and containing only whitespace returns nil.
  # An empty list template stays readable because its letters are not whitespace.
  def detail_content
    # \A and \z anchor the entire string, and [[:space:]]* allows zero or more whitespace characters.
    # A return without a value ends the method with nil when both conditions are true.
    return if empty? && @answer_content.to_s.match?(/\A[[:space:]]*\z/)

    @answer_content
  end
end

