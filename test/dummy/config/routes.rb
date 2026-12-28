Rails.application.routes.draw do
  mount Infotable::Engine => "/infotable"

  # Demo routes
  root "home#index"
  resources :users, only: [ :index ] do
    member { get :details }
  end
  resources :products, only: [ :index ]
  resources :authors, only: [ :index ]
  resources :posts, only: [ :index ] do
    collection { match :batch, via: [ :get, :post, :patch, :delete ] }
  end
  resources :comments, only: [ :index ]
  resources :themes, only: [ :index ]
  resources :editing, only: [ :index ]
  resources :moderation, only: [ :index ]
  get "rows", to: "row_demos#index", as: :row_demos
end
