resources :projects do
  get 'task_weight_report', to: 'task_weights#index', as: 'task_weight_report'
  post 'task_weight_settings', to: 'project_task_weight_settings#save', as: 'task_weight_settings'
  post 'task_weight_recalculate', to: 'project_task_weight_settings#recalculate', as: 'task_weight_recalculate'
end

post 'task_weight_field_visibility', to: 'task_weight_settings#field_visibility', as: 'task_weight_field_visibility'
