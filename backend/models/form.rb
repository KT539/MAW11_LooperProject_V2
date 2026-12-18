class Form
  MAX_NAME_LENGTH = 30

  # life cycle of an exercise, in order : questions are edited, then answered, then the exercise is closed
  STATUSES = %w[Building Answering Closed].freeze

  # fields_count lets the exercise list know which exercises can be published, without loading their fields, from Claude
  SELECT_SQL = <<~SQL.freeze
    SELECT forms.id, forms.name, forms.status,
           (SELECT COUNT(*) FROM fields WHERE fields.form_id = forms.id) AS fields_count
    FROM forms
  SQL

  attr_reader :id, :name, :status, :fields_count

  # attributes is a row of the database
  def initialize(attributes)
    @id = attributes['id']
    @name = attributes['name']
    @status = attributes['status']
    @fields_count = attributes['fields_count'].to_i
  end

  # all exercises, in creation order
  def self.all
    rows = DB.prepare("#{SELECT_SQL} ORDER BY forms.id").execute
    rows.map { |row| Form.new(row) }
  end

  # exercises with this status, in creation order
  def self.with_status(status)
    rows = DB.prepare("#{SELECT_SQL} WHERE forms.status = ? ORDER BY forms.id").execute(status)
    rows.map { |row| Form.new(row) }
  end

  # returns the exercise, or nil if it doesn't exist
  def self.find(form_id)
    row = DB.prepare("#{SELECT_SQL} WHERE forms.id = ?").execute(form_id).first
    row ? Form.new(row) : nil
  end

  # returns the cleaned-up name, or raises a ValidationError
  def self.validate!(name)
    name = name.to_s.strip

    raise ValidationError, 'Enter a title.' if name.empty?
    raise ValidationError, "The title must be #{MAX_NAME_LENGTH} characters or fewer." if name.length > MAX_NAME_LENGTH

    name
  end

  # a new exercise always starts in the Building status
  def self.create(name)
    name = validate!(name)
    status = STATUSES.first

    DB.prepare('INSERT INTO forms (name, status) VALUES (?, ?)').execute(name, status)
    Form.new('id' => DB.last_id, 'name' => name, 'status' => status, 'fields_count' => 0)
  end

  # fields of the exercise, in creation order
  def fields
    Field.all_for_form(@id)
  end

  # takes of the exercise with their answers, in chronological order
  def takes
    Take.all_for_form(@id)
  end

  # true while the fields of the exercise can be edited
  def building?
    @status == 'Building'
  end

  # true while the exercise can be answered
  def answering?
    @status == 'Answering'
  end

  # opens the exercise to answers ; its fields can then no longer be edited
  def publish
    raise ValidationError, 'Add at least one question before publishing the exercise.' if @fields_count.zero?

    update_status('Answering')
  end

  # saves the new status of the exercise
  def update_status(status)
    raise ValidationError, 'Invalid status.' unless STATUSES.include?(status)

    DB.prepare('UPDATE forms SET status = ? WHERE id = ?').execute(status, @id)
    @status = status
  end

  # the fields, takes and answers of the exercise are deleted by the database (ON DELETE CASCADE)
  def delete
    DB.prepare('DELETE FROM forms WHERE id = ?').execute(@id)
  end
end
