# Represents an exercise stored in the SQL forms table.
# The model reads and updates data, then the controllers prepare the HTTP response.
# It does not generate the HTML displayed by the views.
class Form
  # These readers expose the data through form.id, form.name and the other attribute names.
  # The @... variables belong to this particular object, rather than to every exercise.
  attr_reader :id, :name, :status, :fields_count

  # Initializes the object created by Form.new from the attributes parameter.
  # attributes is a Hash whose string keys correspond to SQL columns.
  def initialize(attributes)
    @id = attributes['id']
    @name = attributes['name']
    @status = attributes['status']
    # The query names this count fields_count, and to_i converts it to an integer.
    # It reflects the questions present when the object was loaded and is not refreshed automatically.
    @fields_count = attributes['fields_count'].to_i
  end

  # Loads all exercises without taking any parameters.
  # self. defines a method called on the class, such as Form.all.
  def self.all
    # prepare prepares the SQL statement, and execute runs the query.
    # The COUNT(*) subquery counts the questions associated with each forms.id.
    # AS names the result fields_count, and ORDER BY sorts the exercises by identifier.
    rows = DB.prepare('SELECT forms.id, forms.name, forms.status, (SELECT COUNT(*) FROM fields WHERE fields.form_id = forms.id) AS fields_count FROM forms ORDER BY forms.id').execute
    # map visits the SQL rows and returns an array of Form objects.
    # A query with no matching rows therefore produces an empty array.
    rows.map { |row| Form.new(row) }
  end

  # Finds the exercise identified by form_id.
  # Returns a Form if it exists, or nil so the controller can handle a missing exercise.
  def self.find(form_id)
    # execute supplies form_id to the ? placeholder without adding it to the SQL text.
    # first retrieves the first matching row, if any, rather than a collection of rows.
    row = DB.prepare('SELECT forms.id, forms.name, forms.status, (SELECT COUNT(*) FROM fields WHERE fields.form_id = forms.id) AS fields_count FROM forms WHERE forms.id = ?').execute(form_id).first
    # The ternary expression chooses between creating the object and returning nil.
    row ? Form.new(row) : nil
  end

  # Checks the title name and the status value before creating an exercise.
  # By convention, ! indicates that a failed check may be reported by an exception.
  def self.validate!(name, status)
    # to_s converts nil to an empty string, and strip removes leading and trailing whitespace.
    name = name.to_s.strip

    # Each raise stops the operation as soon as a rule fails.
    # ValidationError lets the controllers return an HTTP 422 error.
    raise ValidationError, 'Veuillez saisir un titre.' if name.empty?
    raise ValidationError, 'Le titre ne doit pas dépasser 30 caractères.' if name.length > 30
    # %w[...] creates the list of allowed statuses, and include? checks for membership.
    # unless raises the error when the status does not appear in this list.
    raise ValidationError, 'Statut invalide.' unless %w[Building Answering Closed].include?(status)
  end

  # Creates an exercise with the title name and the status value.
  # If status is omitted, Ruby uses Building to start the exercise in its construction phase.
  def self.create(name, status = 'Building')
    name = name.to_s.strip
    validate!(name, status)

    # The name and status values fill the two ? placeholders in the same order.
    # SQL automatically assigns the new row its identifier.
    DB.prepare('INSERT INTO forms (name, status) VALUES (?, ?)').execute(name, status)
    # DB.last_id reads that identifier from the connection used for the INSERT.
    # The Hash supplies the new object's data, with no questions attached yet.
    Form.new('id' => DB.last_id, 'name' => name, 'status' => status, 'fields_count' => 0)
  end

  # Returns the questions for this exercise without taking an additional parameter.
  # This instance method is called with form.fields because the object already knows @id.
  def fields
    Field.all_for_form(@id)
  end

  # Asks Answer to prepare the result rows for this exercise.
  # The stored identifier is enough, so the caller does not supply any parameters.
  def result_rows
    Answer.result_rows_for_form(@id)
  end

  # Checks whether this exercise is being built, without taking any parameters.
  # The ? in the method name indicates a boolean result, true or false.
  def building?
    @status == 'Building'
  end

  # Checks whether this exercise currently accepts answers, without taking any parameters.
  def answering?
    @status == 'Answering'
  end

  # Publishes this exercise without taking any parameters.
  # The count loaded with the object must show at least one question.
  # If the check fails, raise prevents the status change below.
  def complete
    raise ValidationError, 'Ajoutez au moins un champ avant de publier l\'exercice.' if @fields_count.zero?

    # Reuses the validation and SQL update performed by update_status.
    update_status('Answering')
  end

  # Replaces this exercise's status with the status parameter.
  # This method checks the status name without enforcing a transition sequence itself.
  def update_status(status)
    raise ValidationError, 'Statut invalide.' unless %w[Building Answering Closed].include?(status)

    # UPDATE changes only the row identified by @id, then the assignment updates the Ruby object.
    DB.prepare('UPDATE forms SET status = ? WHERE id = ?').execute(status, @id)
    @status = status
  end

  # Deletes this exercise without a parameter, using its stored @id.
  # With the foreign keys in db_create.sql, ON DELETE CASCADE also deletes
  # its questions and their answers directly in the database.
  def delete
    DB.prepare('DELETE FROM forms WHERE id = ?').execute(@id)
  end
end
