# frozen_string_literal: true
#
# [KSYS] Assinatura automatica do nome do atendente nas mensagens de texto
# de saida da API oficial WhatsApp Cloud (Meta), replicando o comportamento
# "signMsg" da Evolution API usada nas outras inboxes do ksys.
#
# So age no(s) numero(s) Cloud API listado(s) abaixo (hoje: +55 47 9752-2236 /
# phone_number_id 1231466776710957). Para qualquer outro numero cai em `super`
# (codigo original da imagem), entao e seguro mesmo com a imagem compartilhada
# entre ksys/benever/rotary.
#
# Este arquivo e montado APENAS na stack do ksys via bind-mount no
# docker-compose.yaml (patches/). Remover o volume e recriar desativa tudo.
module KsysWhatsappSignMsg
  # phone_number_id(s) da(s) inbox(es) Cloud API onde o nome deve ser prefixado.
  SIGN_MSG_PHONE_NUMBER_IDS = ['1231466776710957'].freeze

  def send_text_message(phone_number, message)
    return super unless ksys_sign_with_agent_name?(message)

    response = HTTParty.post(
      "#{phone_id_path}/messages",
      headers: api_headers,
      body: {
        messaging_product: 'whatsapp',
        context: whatsapp_reply_context(message),
        to: phone_number,
        text: { body: "*#{message.sender.name}:*\n#{message.outgoing_content}" },
        type: 'text'
      }.to_json
    )

    process_response(response, message)
  end

  private

  def ksys_sign_with_agent_name?(message)
    SIGN_MSG_PHONE_NUMBER_IDS.include?(whatsapp_channel.provider_config['phone_number_id'].to_s) &&
      message.outgoing? &&
      !message.private? &&
      message.sender.is_a?(User) &&
      message.content_attributes['automation_rule_id'].blank? &&
      message.additional_attributes['campaign_id'].blank?
  end
end

Rails.application.config.to_prepare do
  Whatsapp::Providers::WhatsappCloudService.prepend(KsysWhatsappSignMsg)
end
