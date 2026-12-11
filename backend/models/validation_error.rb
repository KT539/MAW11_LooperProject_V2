# Indicates that data violates a business rule, such as an empty exercise title.
# Inheriting from StandardError provides Ruby's exception behavior and error message.
# Models raise this error with raise without having to generate an HTML page.
# ParentController handles it by displaying error422.html with HTTP status 422.
# Other validations can define a subclass to carry additional information,
# such as Answer::ListLengthError, which stores the overflow amounts for list answers.
class ValidationError < StandardError
end
