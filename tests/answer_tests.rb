require_relative 'tests_helper'
require 'minitest/mock'

class AnswerTest < Minitest::Test

  def setup
    @fields = [
      Field.new('id' => 1, 'label' => 'Question 1', 'type' => 'single_line', 'form_id' => 1),
      Field.new('id' => 2, 'label' => 'Question 2', 'type' => 'multi_line', 'form_id' => 1)
    ]
  end

  def test_valid_answers
    values = {
      '1' => 'Bonjour',
      '2' => 'Comment ça va ?'
    }

    result = Answer.validate_values!(@fields, values)

    assert_equal [
                   [1, 'Bonjour'],
                   [2, 'Comment ça va ?']
                 ], result
  end

  def test_missing_answer
    values = {
      '1' => 'Bonjour'
    }

    result = Answer.validate_values!(@fields, values)

    assert_equal [
                   [1, 'Bonjour'],
                   [2, '']
                 ], result
  end

  def test_empty_hash
    result = Answer.validate_values!(@fields, {})

    assert_equal [
                   [1, ''],
                   [2, '']
                 ], result
  end

  def test_invalid_data_type
    assert_raises(ValidationError) do
      Answer.validate_values!(@fields, ['Bonjour'])
    end
  end

  def test_unknown_field_id
    values = {
      '1' => 'Bonjour',
      '999' => 'Réponse'
    }

    assert_raises(ValidationError) do
      Answer.validate_values!(@fields, values)
    end
  end

  def test_integer_answer
    values = {
      '1' => 123
    }

    assert_raises(ValidationError) do
      Answer.validate_values!(@fields, values)
    end
  end

  def test_answer_at_maximum_length
    values = {
      '1' => 'é' * 2000
    }

    assert_equal 2000, Answer.validate_values!(@fields, values)[0][1].length
  end

  def test_answer_too_long
    values = {
      '1' => 'é' * 2001
    }

    assert_raises(ValidationError) do
      Answer.validate_values!(@fields, values)
    end
  end

  def test_list_answers_keep_order_and_empty_positions
    values = ['Un', 'Deux', 'Trois', 'Quatre', 'Cinq', 'Six', 'Sept', 'Huit', 'Neuf', 'Dix']
    labels = %w[a) b) c) d) e) f) g) h) i) j)]

    (1..10).each do |input_count|
      list = Field.new('id' => 42, 'type' => 'single_line_list', 'nb_input' => input_count)
      field_key = list.id.to_s
      selected_labels = labels.take(input_count)
      selected_values = values.take(input_count)
      full_content = selected_labels.zip(selected_values).map { |label, value| "#{label} #{value}" }.join(' / ')
      empty_slots = selected_labels.map { |label| "#{label} " }
      partial_content = ['a) Hello', *empty_slots.drop(1)].join(' / ')
      empty_content = empty_slots.join(' / ')

      assert_equal [[list.id, full_content]], Answer.validate_values!([list], field_key => selected_values), "Réponse complète avec #{input_count} champs"
      assert_equal [[list.id, partial_content]], Answer.validate_values!([list], field_key => ['Hello']), "Réponse partielle avec #{input_count} champs"
      assert_equal [[list.id, empty_content]], Answer.validate_values!([list], field_key => Array.new(input_count, '')), "Réponse vide avec #{input_count} champs"
      assert_equal [[list.id, empty_content]], Answer.validate_values!([list], {}), "Réponse absente avec #{input_count} champs"
    end
  end

  def test_list_answers_keep_a_blank_between_two_answers
    list = Field.new('id' => 42, 'type' => 'single_line_list', 'nb_input' => 3)

    result = Answer.validate_values!([list], list.id.to_s => ['Premier', '', 'Dernier'])

    assert_equal [[list.id, 'a) Premier / b)  / c) Dernier']], result
  end

  def test_list_answers_keep_values_in_the_last_slots
    list = Field.new('id' => 42, 'type' => 'single_line_list', 'nb_input' => 10)
    values = ['', '', '', '', '', '', '', 'Huit', '', 'Dix']

    result = Answer.validate_values!([list], list.id.to_s => values)

    assert_equal [[list.id, 'a)  / b)  / c)  / d)  / e)  / f)  / g)  / h) Huit / i)  / j) Dix']], result
  end

  def test_list_answers_respect_input_count_and_combined_length
    (1..10).each do |input_count|
      list = Field.new('id' => 42, 'type' => 'single_line_list', 'nb_input' => input_count)
      field_key = list.id.to_s

      assert_raises(ValidationError, "Trop de valeurs pour #{input_count} champs") do
        Answer.validate_values!([list], field_key => Array.new(input_count + 1, 'Réponse'))
      end

      values = Array.new(input_count, 'a' * (2000 / input_count))
      assert_raises(ValidationError, "Contenu trop long pour #{input_count} champs") do
        Answer.validate_values!([list], field_key => values)
      end
    end
  end

  def test_empty_answer
    answer = Answer.new('status' => 'empty')

    assert answer.empty?
    refute answer.long?
    assert_nil answer.detail_content
  end

  def test_empty_list_shows_its_stored_template_in_details
    template = 'a)  / b)  / c)  / d)  / e)  / f)  / g)  / h)  / i)  / j) '
    answer = Answer.new('status' => 'empty', 'answer_content' => template)

    assert answer.empty?
    assert_equal template, answer.detail_content
  end

  def test_long_answer
    answer = Answer.new('status' => 'answered_long')

    assert answer.long?
    refute answer.empty?
  end

  def test_short_answer
    answer = Answer.new('status' => 'answered')

    refute answer.long?
    refute answer.empty?
  end

  def test_list_status_counts_only_answer_values
    (1..10).each do |input_count|
      list = Field.new('id' => 42, 'type' => 'single_line_list', 'nb_input' => input_count)
      attributes = { 'field_type' => list.type, 'nb_input' => input_count }
      values = Array.new(input_count, ' ')
      empty_content = Answer.validate_values!([list], '42' => values).first.last
      empty_answer = Answer.new(attributes.merge('answer_content' => empty_content, 'status' => 'answered'))

      assert empty_answer.empty?, "Empty list with #{input_count} slots"
      assert_equal empty_content, empty_answer.detail_content

      { 100 => 'answered', 101 => 'answered_long' }.each do |length, status|
        values = Array.new(input_count, 'é')
        values[-1] += 'é' * (length - input_count)
        content = Answer.validate_values!([list], '42' => values).first.last
        answer = Answer.new(attributes.merge('answer_content' => content, 'status' => 'answered_long'))

        assert_equal status, answer.status, "#{length} characters in #{input_count} slots"
      end
    end
  end

  def test_list_values_reads_back_stored_list
    answer = Answer.new('answer_content' => 'a) Premier / b)  / c) Dernier')

    assert_equal ['Premier', '', 'Dernier'], answer.list_values(3)
  end

  def test_list_values_round_trip_with_validate_values
    list = Field.new('id' => 42, 'type' => 'single_line_list', 'nb_input' => 4)
    values = ['Un / deux', '', 'c) piège', 'Fin']
    content = Answer.validate_values!([list], '42' => values)[0][1]

    assert_equal values, Answer.new('answer_content' => content).list_values(4)
  end

  def test_list_values_of_plain_text_goes_in_first_slot
    answer = Answer.new('answer_content' => 'Ancienne réponse')

    assert_equal ['Ancienne réponse', '', ''], answer.list_values(3)
  end

  def test_explicit_nil_answer_becomes_empty_string
    values = {
      '1' => nil,
      '2' => 'Bonjour'
    }

    assert_equal [
                   [1, ''],
                   [2, 'Bonjour']
                 ], Answer.validate_values!(@fields, values)
  end

  def test_no_fields_and_no_answers
    assert_equal [], Answer.validate_values!([], {})
  end

  # used AI to understand how to create and use mock data
  def test_result_rows_groups_one_take_into_one_row
    date = Time.at(1_000)
    answers = [
      build_answer(10, 1, 5, date),
      build_answer(11, 2, 5, date)
    ]

    Answer.stub(:all_for_form, answers) do
      rows = Answer.result_rows_for_form(1)

      assert_equal 1, rows.length
      assert_equal 5, rows[0][:id]
      assert_equal date, rows[0][:date]
      assert_equal [1, 2], rows[0][:answers].keys
    end
  end

  def test_result_rows_separates_takes
    first_date = Time.at(1_000)
    second_date = Time.at(2_000)
    answers = [
      build_answer(10, 1, 5, first_date),
      build_answer(11, 2, 5, first_date),
      build_answer(12, 1, 6, second_date),
      build_answer(13, 2, 6, second_date)
    ]

    Answer.stub(:all_for_form, answers) do
      rows = Answer.result_rows_for_form(1)

      assert_equal [5, 6], rows.map { |row| row[:id] }
      assert_equal [first_date, second_date], rows.map { |row| row[:date] }
    end
  end

  def test_result_rows_separates_takes_with_same_date
    date = Time.at(1_000)
    answers = [
      build_answer(10, 1, 5, date),
      build_answer(11, 2, 5, date),
      build_answer(12, 1, 6, date),
      build_answer(13, 2, 6, date)
    ]

    Answer.stub(:all_for_form, answers) do
      rows = Answer.result_rows_for_form(1)

      assert_equal [5, 6], rows.map { |row| row[:id] }
      assert_equal 12, rows[1][:answers][1].id
      assert_equal 13, rows[1][:answers][2].id
    end
  end

  def test_result_rows_without_answers
    Answer.stub(:all_for_form, []) do
      assert_equal [], Answer.result_rows_for_form(1)
    end
  end

  private

  def build_answer(id, field_id, take_id, date)
    Answer.new(
      'id' => id,
      'field_id' => field_id,
      'take_id' => take_id,
      'take_datetime' => date,
      'answer_content' => "Réponse #{id}",
      'status' => 'answered'
    )
  end

end
