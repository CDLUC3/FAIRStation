Rails.application.routes.draw do
  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "reserves/:rams_reserve_id/leads", to: "leads#index", as: :reserve_leads, constraints: { rams_reserve_id: /[1-9]\d*/ }
      resources :leads, only: :show, param: :match_id, constraints: { match_id: /[1-9]\d*/ } do
        post :decision, on: :member
      end
    end
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  root "pages#home"
end
