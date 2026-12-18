class Field
  TYPES = %w[single_line single_line_list multi_line].freeze
  TYPE_LABELS = {
    'single_line' => 'Single line text',
    'single_line_list' => 'List of single lines',
    'multi_line' => 'Multi-line text'
  }.freeze
  MAX_LABEL_LENGTH = 50
  MAX_LIST_INPUTS = 10
  COLUMNS = 'id, label, type, form_id, nb_input'.freeze

  attr_reader :id, :label, :type, :form_id, :nb_input

  # attributes is a row of the database
  def initialize(attributes)
    @id = attributes['id']
    @label = attributes['label']
    @type = attributes['type']
    @form_id = attributes['form_id']
    @nb_input = attributes.fetch('nb_input', 1)
  end

  # fields of an exercise, in creation order
  def self.all_for_form(form_id)
    rows = DB.prepare("SELECT #{COLUMNS} FROM fields WHERE form_id = ? ORDER BY id").execute(form_id)
    rows.map { |row| Field.new(row) }
  end

  # returns the field only if it belongs to this exercise, otherwise nil
  def self.find(field_id, form_id)
    row = DB.prepare("SELECT #{COLUMNS} FROM fields WHERE id = ? AND form_id = ?").execute(field_id, form_id).first
    row ? Field.new(row) : nil
  end

  # returns the cleaned-up label and type, or raises a ValidationError
  def self.validate!(label, type)
    label = label.to_s.strip
    type = type.to_s.strip

    raise ValidationError, 'Enter a label.' if label.empty?
    raise ValidationError, "The label must be #{MAX_LABEL_LENGTH} characters or fewer." if label.length > MAX_LABEL_LENGTH
    raise ValidationError, 'Invalid question type.' unless TYPES.include?(type)

    [label, type]
  end

  # only a list has several inputs ; every other type always has exactly one
  def self.validate_input_count!(type, value)
    return 1 unless type == 'single_line_list'

    count = Integer((value || 1).to_s, 10, exception: false)
    unless (1..MAX_LIST_INPUTS).cover?(count)
      raise ValidationError, "The number of inputs must be between 1 and #{MAX_LIST_INPUTS}."
    end
    count
  end

  # validates and saves a new field
  def self.create(label, type, form_id, nb_input = 1)
    label, type = validate!(label, type)
    nb_input = validate_input_count!(type, nb_input)

    DB.prepare('INSERT INTO fields (label, type, form_id, nb_input) VALUES (?, ?, ?, ?)').execute(label, type, form_id, nb_input)
    Field.new('id' => DB.last_id, 'label' => label, 'type' => type, 'form_id' => form_id, 'nb_input' => nb_input)
  end

  # validates and saves the new values of the field
  def update(label, type, nb_input = @nb_input)
    label, type = Field.validate!(label, type)
    nb_input = Field.validate_input_count!(type, nb_input)

    DB.prepare('UPDATE fields SET label = ?, type = ?, nb_input = ? WHERE id = ? AND form_id = ?').execute(label, type, nb_input, @id, @form_id)
    @label = label
    @nb_input = nb_input
    @type = type
  end

  # true for a list of single lines, which has several inputs
  def single_line_list?
    @type == 'single_line_list'
  end

  # its answers are deleted by the database (ON DELETE CASCADE)
  def delete
    DB.prepare('DELETE FROM fields WHERE id = ? AND form_id = ?').execute(@id, @form_id)
  end
end
