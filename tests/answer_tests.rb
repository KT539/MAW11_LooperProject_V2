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
      '1' => 'a' * 250
    }

    assert_equal 250, Answer.validate_values!(@fields, values)[0][1].length
  end

  def test_answer_too_long
    values = {
      '1' => 'a' * 251
    }

    assert_raises(ValidationError) do
      Answer.validate_values!(@fields, values)
    end
  end

  def test_empty_answer
    answer = Answer.new('status' => 'empty')

    assert answer.empty?
    refute answer.long?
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
  def test_result_rows_groups_one_submission_into_one_row
    date = Time.at(1_000)
    answers = [
      build_answer(10, 1, date),
      build_answer(11, 2, date)
    ]

    Answer.stub(:all_for_form, answers) do
      rows = Answer.result_rows_for_form(1)

      assert_equal 1, rows.length
      assert_equal 10, rows[0][:id]
      assert_equal date, rows[0][:date]
      assert_equal [1, 2], rows[0][:answers].keys
    end
  end

  def test_result_rows_separates_submissions_with_different_dates
    first_date = Time.at(1_000)
    second_date = Time.at(2_000)
    answers = [
      build_answer(10, 1, first_date),
      build_answer(11, 2, first_date),
      build_answer(12, 1, second_date),
      build_answer(13, 2, second_date)
    ]

    Answer.stub(:all_for_form, answers) do
      rows = Answer.result_rows_for_form(1)

      assert_equal [10, 12], rows.map { |row| row[:id] }
      assert_equal [first_date, second_date], rows.map { |row| row[:date] }
    end
  end

  def test_result_rows_separates_submissions_with_same_date
    date = Time.at(1_000)
    answers = [
      build_answer(10, 1, date),
      build_answer(11, 2, date),
      build_answer(12, 1, date),
      build_answer(13, 2, date)
    ]

    Answer.stub(:all_for_form, answers) do
      rows = Answer.result_rows_for_form(1)

      assert_equal 2, rows.length
      assert_equal [10, 12], rows.map { |row| row[:id] }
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

  def build_answer(id, field_id, date)
    Answer.new(
      'id' => id,
      'field_id' => field_id,
      'answer_content' => "Réponse #{id}",
      'answer_datetime' => date,
      'status' => 'answered'
    )
  end

end
