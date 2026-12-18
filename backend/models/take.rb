class Take
  # 1 take = 1 row, in chronological order, with all answers tied to each question
  def self.all_for_form(form_id)
    group_by_take(Answer.all_for_form(form_id))
  end

  # one take of the exercise, or nil if it doesn't exist or belongs to another exercise
  def self.find(take_id, form_id)
    group_by_take(Answer.all_for_form(form_id, take_id: take_id)).first
  end

  # validates the answers, then saves a new take and its answers in one transaction
  def self.create(form_id, values)
    rows = Answer.validate_rows!(Field.all_for_form(form_id), values)

    transaction do
      DB.prepare('INSERT INTO takes (take_datetime, form_id) VALUES (?, ?)').execute(Time.now, form_id)
      Answer.save_all(DB.last_id, rows)
    end
  end

  # validates and saves the new answers of a take, in one transaction
  def self.update(form_id, take_id, values)
    transaction do
      # locks the exercise so it can't be closed while the take is being edited
      form_row = DB.prepare('SELECT status FROM forms WHERE id = ? FOR UPDATE').execute(form_id).first
      raise ValidationError, 'Exercise not found.' unless form_row
      raise ValidationError, 'This exercise is closed for editing.' unless form_row['status'] == 'Answering'

      # the take must belong to this exercise
      take_row = DB.prepare('SELECT id FROM takes WHERE id = ? AND form_id = ?').execute(take_id, form_id).first
      raise ValidationError, 'Take not found.' unless take_row

      rows = Answer.validate_rows!(Field.all_for_form(form_id), values)

      # the date of the take becomes the date of its last edition
      DB.prepare('UPDATE takes SET take_datetime = ? WHERE id = ?').execute(Time.now, take_row['id'])
      Answer.save_all(take_row['id'], rows)
    end
  end

  # runs the block in a database transaction : everything is saved, or nothing is
  def self.transaction
    DB.query('START TRANSACTION')
    begin
      yield
      DB.query('COMMIT')
    rescue StandardError
      DB.query('ROLLBACK')
      raise
    end
  end

  # groups answers by take, keeping the chronological order of the query
  def self.group_by_take(answers)
    answers.group_by(&:take_id).map do |take_id, take_answers|
      {
        id: take_id,
        date: take_answers.first.take_datetime,
        answers: take_answers.to_h { |answer| [answer.field_id, answer] }
      }
    end
  end
  private_class_method :transaction, :group_by_take
end
