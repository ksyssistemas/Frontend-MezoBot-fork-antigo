class Api::V1::Accounts::AiPromptController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def show
    render json: {
      system_prompt: Current.account.custom_attributes['ai_system_prompt'] || '',
      ai_enabled: Current.account.custom_attributes['ai_enabled'] || false
    }
  end

  def update
    custom_attrs = Current.account.custom_attributes || {}
    custom_attrs['ai_system_prompt'] = params[:system_prompt] if params.key?(:system_prompt)
    custom_attrs['ai_enabled'] = params[:ai_enabled] if params.key?(:ai_enabled)
    Current.account.update!(custom_attributes: custom_attrs)

    render json: {
      system_prompt: custom_attrs['ai_system_prompt'],
      ai_enabled: custom_attrs['ai_enabled']
    }
  end
end
