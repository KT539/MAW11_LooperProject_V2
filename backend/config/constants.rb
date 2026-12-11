# Shared constants loaded by config.ru before the models and controllers.
# A Ruby constant starts with an uppercase letter and represents configuration here.
# __dir__ refers to backend/config, so ../views leads to backend/views.
# expand_path produces an absolute path so templates can be found regardless
# of the directory from which the server was started.
VIEWS_FOLDER = File.expand_path('../views', __dir__)
# %w builds an array of strings without repeating quotation marks.
# These values are the technical identifiers accepted by question validation.
# freeze prevents changes to the array's structure after it has been created.
FIELD_TYPES = %w[single_line single_line_list multi_line].freeze
# This hash maps each identifier to the readable label shown in the select menus.
# The keys match the values stored in the fields.type column.
FIELD_TYPE_LABELS = {
  'single_line' => 'Single line text',
  'single_line_list' => 'List of single lines',
  'multi_line' => 'Multi-line text'
}.freeze
