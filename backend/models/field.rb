# Represents a question in the fields table, linked to an exercise through form_id.
# The type selects the input mode, and nb_input specifies the number of entries in a list.
class Field
  # Business limit on the number of entries allowed in a list question.
  MAX_LIST_INPUTS = 10

  # attr_reader exposes attributes such as field.label and field.nb_input.
  # It does not add public methods for replacing these values directly.
  attr_reader :id, :label, :type, :form_id, :nb_input

  # Builds a Field from the attributes Hash, usually returned by a SQL query.
  # The keys are strings, and the @... variables belong to this question.
  def initialize(attributes)
    @id = attributes['id']
    @label = attributes['label']
    @type = attributes['type']
    @form_id = attributes['form_id']
    # fetch uses 1 only when the key is missing. Any value already present is preserved.
    @nb_input = attributes.fetch('nb_input', 1)
  end

  # Loads all questions for the exercise identified by form_id.
  # self. indicates a class method called with Field.all_for_form(form_id).
  def self.all_for_form(form_id)
    # prepare and execute supply form_id to the ? placeholder as SQL data.
    # WHERE limits the query to this exercise, and ORDER BY keeps identifier order.
    rows = DB.prepare('SELECT id, label, type, form_id, nb_input FROM fields WHERE form_id = ? ORDER BY id').execute(form_id)
    # The map block turns each SQL row into a Field and returns the complete array.
    rows.map { |row| Field.new(row) }
  end

  # Finds question field_id while checking that it belongs to exercise form_id.
  # Using both identifiers prevents selecting a question from another exercise.
  def self.find(field_id, form_id)
    # The execute arguments fill the ? placeholders in order, then first retrieves one row.
    row = DB.prepare('SELECT id, label, type, form_id, nb_input FROM fields WHERE id = ? AND form_id = ?').execute(field_id, form_id).first
    # Returns an object if a row exists, or nil for the controller to handle.
    row ? Field.new(row) : nil
  end

  # Checks the question text label and the input mode type.
  # Creation and editing reuse the same validation rules.
  def self.validate!(label, type)
    # These conversions allow missing parameters to be validated and remove
    # leading and trailing whitespace from the received values.
    label = label.to_s.strip
    type = type.to_s.strip

    # raise stops the operation before the SQL write and supplies a business error message.
    # The ! in the name conventionally indicates that validation may raise an error.
    raise ValidationError, 'Veuillez saisir un libellé.' if label.empty?
    raise ValidationError, 'Le libellé ne doit pas dépasser 50 caractères.' if label.length > 50
    # FIELD_TYPES is defined in the configuration and lists the allowed types.
    raise ValidationError, 'Type de valeur invalide.' unless FIELD_TYPES.include?(type)
  end

  # Determines the entry count to store from the question type and the value parameter.
  # value usually comes from the form and may be a string or may be absent.
  def self.validated_input_count(type, value)
    # A simple input type always has one entry, regardless of the requested value.
    return 1 unless type == 'single_line_list'

    # A missing value becomes 1. Integer then reads a whole number in base 10.
    # exception: false returns nil when conversion fails instead of raising a Ruby error.
    count = Integer((value || 1).to_s, 10, exception: false)
    # The range includes both endpoints, and cover? checks whether the number is within it.
    # A nil value or an out-of-range number triggers the validation message.
    unless (1..MAX_LIST_INPUTS).cover?(count)
      raise ValidationError, "Le nombre de champs de saisie doit être compris entre 1 et #{MAX_LIST_INPUTS}."
    end
    # The final expression returns the validated count to the caller.
    count
  end

  # Creates a question with label as its text and type as its input mode.
  # form_id identifies its exercise, and nb_input requests the entry count for a list.
  # The nb_input argument defaults to 1 when omitted.
  def self.create(label, type, form_id, nb_input = 1)
    label = label.to_s.strip
    type = type.to_s.strip
    validate!(label, type)
    # The chosen value is validated and becomes 1 for types other than a list.
    nb_input = validated_input_count(type, nb_input)

    # The parameters fill the four ? placeholders in the same order as the columns.
    DB.prepare('INSERT INTO fields (label, type, form_id, nb_input) VALUES (?, ?, ?, ?)').execute(label, type, form_id, nb_input)
    # DB.last_id retrieves the SQL-generated identifier, and the Hash initializes the returned object.
    Field.new('id' => DB.last_id, 'label' => label, 'type' => type, 'form_id' => form_id, 'nb_input' => nb_input)
  end

  # Updates this question with the new label text and the new input mode type.
  # nb_input specifies the desired entry count or keeps the current count when omitted.
  # No id argument is needed because the object already knows @id and @form_id.
  def update(label, type, nb_input = @nb_input)
    label = label.to_s.strip
    type = type.to_s.strip
    Field.validate!(label, type)
    nb_input = Field.validated_input_count(type, nb_input)

    # The WHERE clause checks both the question and its exercise before updating the row.
    DB.prepare('UPDATE fields SET label = ?, type = ?, nb_input = ? WHERE id = ? AND form_id = ?').execute(label, type, nb_input, @id, @form_id)
    # These assignments synchronize the in-memory values with those written to the database.
    @label = label
    @nb_input = nb_input
    @type = type
  end

  # Reports whether this question expects a list of single-line inputs, without any parameters.
  # The true or false result selects the appropriate validation and input controls.
  def single_line_list?
    @type == 'single_line_list'
  end

  # Deletes this question without parameters, while also checking its exercise.
  # With the db_create.sql schema, the ON DELETE CASCADE foreign key deletes its answers.
  def delete
    DB.prepare('DELETE FROM fields WHERE id = ? AND form_id = ?').execute(@id, @form_id)
  end
end
