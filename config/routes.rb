resources :projects do
  get 'task_weight_report', to: 'task_weights#index'
  post 'task_weight_settings', to: 'project_task_weight_settings#save', as: 'task_weight_settings'
end
