require_relative 'tests_helper'

# Tests question label and type validation without querying MySQL.
class FieldTest < Minitest::Test

  # A nonempty label and a recognized type pass validation.
  def test_valid_label
    assert_nil Field.validate!('Question 1', 'single_line')
  end

  # Rejects an empty label.
  def test_empty_label
    assert_raises(ValidationError) do
      Field.validate!('', 'single_line')
    end
  end

  # Checks that trimming whitespace makes this label empty.
  def test_label_with_only_spaces
    assert_raises(ValidationError) do
      Field.validate!('   ', 'single_line')
    end
  end

  # Checks that the first character beyond the label limit triggers a rejection.
  def test_label_too_long
    assert_raises(ValidationError) do
      Field.validate!('a' * 51, 'single_line')
    end
  end

  # Accepts a label at the 50-character limit.
  def test_label_at_maximum_length
    assert_nil Field.validate!('a' * 50, 'single_line')
  end

  # Checks each question type supported by the application.
  def test_all_valid_types
    FIELD_TYPES.each do |type|
      assert_nil Field.validate!('Question', type)
    end
  end

  # Rejects a type outside the supported set.
  def test_invalid_type
    assert_raises(ValidationError) do
      Field.validate!('Question', 'number')
    end
  end

  # A valid label still requires a question type.
  def test_empty_type
    assert_raises(ValidationError) do
      Field.validate!('Question', '')
    end
  end

end