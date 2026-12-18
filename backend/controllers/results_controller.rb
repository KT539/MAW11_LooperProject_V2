# results of an exercise : all its takes, or all the answers to one of its fields
class ResultsController < ApplicationController
  get '/exercises/:form_id/results' do
    @form = find_form_with_status!('Answering', 'Closed')
    @form_id = @form.id
    @fields = @form.fields
    @result_rows = @form.result_rows
    erb :'results/index.html'
  end

  get '/exercises/:form_id/results/fields/:field_id' do
    @form = find_form_with_status!('Answering', 'Closed')
    @field = find_field!(@form)
    @form_id = @form.id
    @answer_rows = Answer.all_for_form(@form.id, field_id: @field.id).map do |answer|
      { take_id: answer.take_id, date: answer.take_datetime, answer: answer }
    end
    erb :'results/field.html'
  end
end
