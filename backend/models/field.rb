class Field
  MAX_LIST_INPUTS = 50

  attr_reader :id, :label, :type, :form_id, :nb_input

  def initialize(attributes)
    @id = attributes['id']
    @label = attributes['label']
    @type = attributes['type']
    @form_id = attributes['form_id']
    @nb_input = attributes.fetch('nb_input', 1)
  end

  def self.all_for_form(form_id)
    rows = DB.prepare('SELECT id, label, type, form_id, nb_input FROM fields WHERE form_id = ? ORDER BY id').execute(form_id)
    rows.map { |row| Field.new(row) }
  end

  def self.find(field_id, form_id)
    row = DB.prepare('SELECT id, label, type, form_id, nb_input FROM fields WHERE id = ? AND form_id = ?').execute(field_id, form_id).first
    row ? Field.new(row) : nil
  end

  def self.validate!(label, type)
    label = label.to_s.strip
    type = type.to_s.strip

    raise ValidationError, 'Veuillez saisir un libellé.' if label.empty?
    raise ValidationError, 'Le libellé ne doit pas dépasser 50 caractères.' if label.length > 50
    raise ValidationError, 'Type de valeur invalide.' unless FIELD_TYPES.include?(type)
  end

  def self.validated_input_count(type, value)
    return 1 unless type == 'single_line_list'

    count = Integer((value || 1).to_s, 10, exception: false)
    unless (1..MAX_LIST_INPUTS).cover?(count)
      raise ValidationError, "Le nombre de champs de saisie doit être compris entre 1 et #{MAX_LIST_INPUTS}."
    end
    count
  end

  def self.create(label, type, form_id, nb_input = 1)
    label = label.to_s.strip
    type = type.to_s.strip
    validate!(label, type)
    nb_input = validated_input_count(type, nb_input)

    DB.prepare('INSERT INTO fields (label, type, form_id, nb_input) VALUES (?, ?, ?, ?)').execute(label, type, form_id, nb_input)
    Field.new('id' => DB.last_id, 'label' => label, 'type' => type, 'form_id' => form_id, 'nb_input' => nb_input)
  end

  def update(label, type, nb_input = @nb_input)
    label = label.to_s.strip
    type = type.to_s.strip
    Field.validate!(label, type)
    nb_input = Field.validated_input_count(type, nb_input)

    DB.prepare('UPDATE fields SET label = ?, type = ?, nb_input = ? WHERE id = ? AND form_id = ?').execute(label, type, nb_input, @id, @form_id)
    @label = label
    @nb_input = nb_input
    @type = type
  end

  def single_line_list?
    @type == 'single_line_list'
  end

  def delete
    DB.prepare('DELETE FROM fields WHERE id = ? AND form_id = ?').execute(@id, @form_id)
  end
end
