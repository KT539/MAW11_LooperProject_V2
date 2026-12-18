class PagesController < ApplicationController
  get '/' do
    erb :'index.html'
  end
end
