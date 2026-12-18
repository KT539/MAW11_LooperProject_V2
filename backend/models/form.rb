class Form
  MAX_NAME_LENGTH = 30

  # fields_count lets the exercise list know which exercises can be published, without loading their fields, from Claude
  SELECT_SQL = <<~SQL.freeze
    SELECT forms.id, forms.name, forms.status,
           (SELECT COUNT(*) FROM fields WHERE fields.form_id = forms.id) AS fields_count
    FROM forms
  SQL

  attr_reader :id, :name, :status, :fields_count

  def initialize(attributes)
    @id = attributes['id']
    @name = attributes['name']
    @status = attributes['status']
    @fields_count = attributes['fields_count'].to_i
  end

  def self.all
    rows = DB.prepare("#{SELECT_SQL} ORDER BY forms.id").execute
    rows.map { |row| Form.new(row) }
  end

  def self.find(form_id)
    row = DB.prepare("#{SELECT_SQL} WHERE forms.id = ?").execute(form_id).first
    row ? Form.new(row) : nil
  end

  # returns the cleaned-up name, or raises a ValidationError
  def self.validate!(name)
    name = name.to_s.strip

    raise ValidationError, 'Veuillez saisir un titre.' if name.empty?
    raise ValidationError, "Le titre ne doit pas dépasser #{MAX_NAME_LENGTH} caractères." if name.length > MAX_NAME_LENGTH

    name
  end

  # a new exercise always starts in the Building status
  def self.create(name)
    name = validate!(name)
    status = FORM_STATUSES.first

    DB.prepare('INSERT INTO forms (name, status) VALUES (?, ?)').execute(name, status)
    Form.new('id' => DB.last_id, 'name' => name, 'status' => status, 'fields_count' => 0)
  end

  def fields
    Field.all_for_form(@id)
  end

  def result_rows
    Answer.result_rows_for_form(@id)
  end

  def building?
    @status == 'Building'
  end

  def answering?
    @status == 'Answering'
  end

  def complete
    raise ValidationError, 'Ajoutez au moins un champ avant de publier l\'exercice.' if @fields_count.zero?

    update_status('Answering')
  end

  def update_status(status)
    raise ValidationError, 'Statut invalide.' unless FORM_STATUSES.include?(status)

    DB.prepare('UPDATE forms SET status = ? WHERE id = ?').execute(status, @id)
    @status = status
  end

  # the fields, takes and answers of the exercise are deleted by the database (ON DELETE CASCADE)
  def delete
    DB.prepare('DELETE FROM forms WHERE id = ?').execute(@id)
  end
end
