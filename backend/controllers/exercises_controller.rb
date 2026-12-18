# exercises themselves : list, creation and changes of status
class ExercisesController < ApplicationController
  get '/exercises' do
    @forms_by_status = Form.all.group_by { |form| form.status }
    erb :'exercises/index.html'
  end

  get '/exercises/new' do
    erb :'exercises/new.html'
  end

  get '/exercises/answering' do
    @answering_forms = Form.all.select { |form| form.answering? }
    erb :'exercises/answering.html'
  end

  post '/exercises' do
    exercise = params['exercise']
    @exercise_title = exercise['title'] if exercise.is_a?(Hash)
    form = Form.create(@exercise_title)
    redirect "/exercises/#{form.id}/fields"
  rescue ValidationError => error
    render_validation_error(error, :'exercises/new.html')
  end

  post '/exercises/:form_id/complete' do
    form = find_form_with_status!('Building')
    form.complete
    redirect '/exercises'
  end

  post '/exercises/:form_id/delete' do
    form = find_form_with_status!('Building', 'Closed')
    form.delete
    redirect '/exercises'
  end

  post '/exercises/:form_id/close' do
    form = find_form_with_status!('Answering')
    form.update_status('Closed')
    redirect '/exercises'
  end
end
