Rails.application.routes.draw do
  root "projects#index"
  get "up" => "rails/health#show", as: :rails_health_check
  resource :session, only: %i[new create destroy]
  resources :projects, only: %i[index new create show destroy] do
    resources :snapshots, only: :create
    get :compare, to: "comparisons#show", on: :member
    post :replace_archive, on: :member
  end

  resources :snapshots, only: :destroy do
    get :universe, to: "universes#show", on: :member
    get :findings, to: "findings#index", on: :member
    post :sarif_imports, to: "findings#create", on: :member
  end

  namespace :admin do
    resource :settings, only: :show do
      get :directories
      patch :retention
      post :register_source
      post :create_user
    end
    patch "users/:id", to: "settings#update_user", as: :user
  end

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resources :projects, only: %i[index create show destroy] do
        resources :snapshots, only: %i[index create]
        get :history, to: "history#index", on: :member
        get :compare, to: "history#compare", on: :member
      end
      resources :snapshots, only: %i[show destroy] do
        resources :nodes, only: %i[index show], param: :node_id
        member do
          get :graph, to: "graphs#show"
          get :findings, to: "findings#index"
          post :sarif_imports, to: "findings#create"
          get :export, to: "exports#show"
          get "files/:file_id/content", to: "files#content", as: :file_content
        end
      end
    end
  end
end
