require_relative 'tests_helper'

# Tests exercise validation and status transitions without connecting to MySQL.
class FormTest < Minitest::Test

  # A nonempty title and a recognized status pass validation.
  def test_valid_title
    assert_nil Form.validate!('Mathématiques', 'Building')
  end

  # An empty string triggers a validation error.
  def test_empty_title
    assert_raises(ValidationError) do
      Form.validate!('', 'Building')
    end
  end

  # A title made entirely of spaces becomes empty after trimming.
  def test_title_with_only_spaces
    assert_raises(ValidationError) do
      Form.validate!('   ', 'Building')
    end
  end

  # Checks the first length that exceeds the title limit.
  def test_title_too_long
    assert_raises(ValidationError) do
      Form.validate!('a' * 31, 'Building')
    end
  end

  # Checks that a 30-character title is accepted.
  def test_title_at_maximum_length
    assert_nil Form.validate!('a' * 30, 'Building')
  end

  # Uses the same title for all three states to isolate status validation.
  def test_valid_statuses
    ['Building', 'Answering', 'Closed'].each do |status|
      assert_nil Form.validate!('Test', status)
    end
  end

  # An unknown status is rejected before any database write.
  def test_invalid_status
    assert_raises(ValidationError) do
      Form.validate!('Test', 'Pending')
    end
  end

  # Checks the status predicates for an exercise under construction.
  def test_building?
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building')

    assert form.building?
    refute form.answering?
  end

  # Checks the status predicates for an exercise that is open for answers.
  def test_answering?
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Answering')

    assert form.answering?
    refute form.building?
  end

  # Checks that the count returned by MySQL is exposed as a Ruby integer.
  def test_fields_count_is_integer
    form = Form.new(
      'id' => 1,
      'name' => 'Test',
      'status' => 'Building',
      'fields_count' => '3'
    )

    assert_equal 3, form.fields_count
  end

  # Checks that a missing value does not match an allowed status.
  def test_nil_status
    assert_raises(ValidationError) do
      Form.validate!('Test', nil)
    end
  end

  # A rejected transition leaves the exercise in its original state.
  def test_update_status_with_invalid_status
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building')

    assert_raises(ValidationError) do
      form.update_status('Pending')
    end
    assert_equal 'Building', form.status
  end

  # Publication fails when the exercise has no questions.
  def test_complete_without_fields
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building', 'fields_count' => 0)

    assert_raises(ValidationError) do
      form.complete
    end
    assert_equal 'Building', form.status
  end

end
