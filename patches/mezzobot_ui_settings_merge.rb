# frozen_string_literal: true
#
# [KSYS] PUT /api/v1/profile grava ui_settings por MESCLA, nao por substituicao.
#
# O frontend manda o bloco ui_settings inteiro que a aba tinha quando abriu.
# Uma aba antiga (ou outro computador logado no mesmo usuario) regravava o
# bloco velho e apagava o que foi salvo na outra (ex.: "Enter para enviar",
# caso da Testo Sistemas em 10/11/2026). Aqui as chaves recebidas sao
# mescladas sobre o que ja esta no banco; chave nao enviada fica como esta.
module MezzobotUiSettingsMerge
  private

  def profile_params
    permitted = super
    if permitted.key?(:ui_settings) && @user
      novos = permitted[:ui_settings].respond_to?(:to_h) ? permitted[:ui_settings].to_h : {}
      permitted[:ui_settings] = (@user.ui_settings || {}).merge(novos.stringify_keys)
    end
    permitted
  end
end

Rails.application.config.to_prepare do
  unless Api::V1::ProfilesController.ancestors.include?(MezzobotUiSettingsMerge)
    Api::V1::ProfilesController.prepend(MezzobotUiSettingsMerge)
  end
end
