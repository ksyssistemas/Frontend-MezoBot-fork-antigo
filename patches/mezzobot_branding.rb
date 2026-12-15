# [MEZZOBOT] Fixa a marca do cliente independente do banco.
#
# Motivo: no plano community, Internal::ReconcilePlanConfigService roda todo dia
# as 12:00 UTC (via Internal::CheckNewVersionsJob) e reescreve os
# installation_configs de marca com os valores padrao da Chatwoot. Em vez de
# alterar aquele codigo, que fica em enterprise/ e tem licenca propria, este
# initializer intercepta a leitura no GlobalConfig, que e MIT (lib/).
#
# O DashboardController monta window.globalConfig via GlobalConfig.get, entao
# isso cobre o titulo da aba, o nome exibido e as logos da aplicacao de uma vez.
# O banco continua sendo resetado, so que ninguem mais le a marca de la.

MEZZOBOT_BRANDING = {
  'INSTALLATION_NAME' => 'Mezzobot',
  'BRAND_NAME'        => 'Mezzobot',
  'LOGO'              => '/brand-assets/ksys_logo.png',
  'LOGO_DARK'         => '/brand-assets/ksys_logo_dark.png',
  'LOGO_THUMBNAIL'    => '/brand-assets/ksys_logo_thumbnail.png'
}.freeze

module MezzobotBrandingOverride
  def get_value(arg)
    MEZZOBOT_BRANDING.fetch(arg.to_s) { super }
  end

  def get(*args)
    config = super
    MEZZOBOT_BRANDING.each { |key, value| config[key] = value if config.key?(key) }
    config
  end
end

Rails.application.config.to_prepare do
  GlobalConfig.singleton_class.prepend(MezzobotBrandingOverride)
end
