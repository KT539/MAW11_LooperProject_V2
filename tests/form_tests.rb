require_relative 'tests_helper'

class FormTest < Minitest::Test

  def test_valid_title
    assert_equal 'Mathématiques', Form.validate!('Mathématiques')
  end

  def test_title_is_stripped
    assert_equal 'Mathématiques', Form.validate!('  Mathématiques  ')
  end

  def test_empty_title
    assert_raises(ValidationError) do
      Form.validate!('')
    end
  end

  def test_title_with_only_spaces
    assert_raises(ValidationError) do
      Form.validate!('   ')
    end
  end

  def test_title_too_long
    assert_raises(ValidationError) do
      Form.validate!('a' * (Form::MAX_NAME_LENGTH + 1))
    end
  end

  def test_title_at_maximum_length
    assert_equal 'a' * Form::MAX_NAME_LENGTH, Form.validate!('a' * Form::MAX_NAME_LENGTH)
  end

  def test_building?
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building')

    assert form.building?
    refute form.answering?
  end

  def test_answering?
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Answering')

    assert form.answering?
    refute form.building?
  end

  def test_fields_count_is_integer
    form = Form.new(
      'id' => 1,
      'name' => 'Test',
      'status' => 'Building',
      'fields_count' => '3'
    )

    assert_equal 3, form.fields_count
  end

  def test_update_status_with_nil_status
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building')

    assert_raises(ValidationError) do
      form.update_status(nil)
    end
    assert_equal 'Building', form.status
  end

  def test_update_status_with_invalid_status
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building')

    assert_raises(ValidationError) do
      form.update_status('Pending')
    end
    assert_equal 'Building', form.status
  end

  def test_complete_without_fields
    form = Form.new('id' => 1, 'name' => 'Test', 'status' => 'Building', 'fields_count' => 0)

    assert_raises(ValidationError) do
      form.complete
    end
    assert_equal 'Building', form.status
  end

end
