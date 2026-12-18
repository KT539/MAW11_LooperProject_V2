class PagesController < ApplicationController
  # home page
  get '/' do
    erb :'index.html'
  end
end
