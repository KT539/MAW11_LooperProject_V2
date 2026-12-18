class ExercisesController < ApplicationController
  # exercises grouped by status
  get '/exercises' do
    @forms_by_status = Form.all.group_by { |form| form.status }
    erb :'exercises/index.html'
  end

  # form to create an exercise
  get '/exercises/new' do
    erb :'exercises/new.html'
  end

  # exercises that can be answered
  get '/exercises/answering' do
    @answering_forms = Form.with_status('Answering')
    erb :'exercises/answering.html'
  end

  # creates an exercise, then opens its fields page
  post '/exercises' do
    exercise = params['exercise']
    @exercise_title = exercise['title'] if exercise.is_a?(Hash)
    form = Form.create(@exercise_title)
    redirect "/exercises/#{form.id}/fields"
  rescue ValidationError => error
    render_validation_error(error, :'exercises/new.html')
  end

  # publishes the exercise, updating its status to Answering
  post '/exercises/:form_id/complete' do
    form = find_form_with_status!('Building')
    form.publish
    redirect '/exercises'
  end

  # an exercise can't be deleted while it is being answered
  post '/exercises/:form_id/delete' do
    form = find_form_with_status!('Building', 'Closed')
    form.delete
    redirect '/exercises'
  end

  # closes the exercise, updating its status to Closed
  post '/exercises/:form_id/close' do
    form = find_form_with_status!('Answering')
    form.update_status('Closed')
    redirect '/exercises'
  end
end
