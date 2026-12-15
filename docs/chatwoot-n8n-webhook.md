# Chatwoot -> n8n Webhook

Este documento descreve a requisicao HTTP que o Chatwoot envia para o n8n quando um webhook de conta ou de inbox API esta configurado.

O objetivo aqui e documentar o payload real usado pela integracao de IA via n8n, com base no codigo deste projeto.

## Visao geral

No fluxo atual, o n8n recebe eventos do Chatwoot e filtra principalmente:

- `event = message_created`
- `message_type = incoming`

No workflow local, isso aparece no node `Receber Mensagem`, seguido da validacao:

- `{{$json.body.event}} === message_created`
- `{{$json.body.message_type}} === incoming`

Ou seja: o n8n espera uma chamada HTTP `POST` com JSON, e no node Webhook do n8n esse JSON fica disponivel em `body`.

## Como o Chatwoot envia a requisicao

Caracteristicas da chamada:

- Metodo: `POST`
- Body: `application/json`
- Header `Content-Type`: `application/json`
- Header `Accept`: `application/json`
- Timeout padrao: `5` segundos
- Timeout configuravel via `WEBHOOK_TIMEOUT`
- Sem assinatura HMAC nativa nesse envio
- Sem header de autenticacao adicional por padrao

Em outras palavras, o Chatwoot faz algo equivalente a:

```http
POST https://seu-n8n/webhook/atendente-ksys
Content-Type: application/json
Accept: application/json

{ ...payload json... }
```

## Quando esse webhook e disparado

Os eventos permitidos para webhooks de conta/inbox neste projeto sao:

- `conversation_status_changed`
- `conversation_updated`
- `conversation_created`
- `contact_created`
- `contact_updated`
- `message_created`
- `message_updated`
- `webwidget_triggered`
- `inbox_created`
- `inbox_updated`
- `conversation_typing_on`
- `conversation_typing_off`

Para a integracao com IA no n8n, o evento mais importante e:

- `message_created`

E, na pratica, o workflow costuma ignorar:

- mensagens `outgoing`
- mensagens `activity`
- outros eventos que nao sejam criacao de mensagem

## Estrutura do payload para `message_created`

Quando o evento e `message_created`, o payload enviado pelo Chatwoot segue esta estrutura base:

```json
{
  "event": "message_created",
  "id": 987,
  "content": "Ola, preciso de ajuda",
  "message_type": "incoming",
  "content_type": "text",
  "private": false,
  "source_id": null,
  "created_at": "2026-04-09T12:00:00.000Z",
  "additional_attributes": {},
  "content_attributes": {},
  "account": {
    "id": 1,
    "name": "Minha Conta"
  },
  "inbox": {
    "id": 3,
    "name": "WhatsApp"
  },
  "sender": {
    "id": 44,
    "name": "Cliente Teste",
    "email": null,
    "type": "contact"
  },
  "conversation": {
    "id": 1024,
    "inbox_id": 3,
    "status": "open",
    "can_reply": true,
    "channel": "Channel::Whatsapp",
    "custom_attributes": {},
    "additional_attributes": {},
    "labels": [],
    "snoozed_until": null,
    "unread_count": 1,
    "first_reply_created_at": null,
    "priority": null,
    "waiting_since": 1744200000,
    "contact_inbox": {
      "id": 55,
      "contact_id": 44,
      "inbox_id": 3,
      "source_id": "5511999999999",
      "hmac_verified": false
    },
    "meta": {
      "sender": {
        "id": 44,
        "name": "Cliente Teste",
        "email": null,
        "phone_number": "+5511999999999",
        "identifier": null,
        "thumbnail": null,
        "blocked": false,
        "type": "contact"
      },
      "assignee": null,
      "assignee_type": null,
      "team": null,
      "hmac_verified": false
    },
    "messages": [
      {
        "id": 987,
        "content": "Ola, preciso de ajuda"
      }
    ],
    "agent_last_seen_at": 0,
    "contact_last_seen_at": 0,
    "last_activity_at": 1744200000,
    "timestamp": 1744200000,
    "created_at": 1744200000,
    "updated_at": 1744200000.0
  },
  "attachments": []
}
```

## Campos mais importantes para o n8n

Para o fluxo de IA, normalmente basta usar estes campos:

- `body.event`: tipo do evento
- `body.message_type`: se a mensagem e `incoming` ou `outgoing`
- `body.content`: texto enviado pelo cliente
- `body.conversation.id`: identificador da conversa no Chatwoot
- `body.account.id`: conta do Chatwoot
- `body.inbox.id`: inbox de origem
- `body.sender.id`: contato/remetente
- `body.sender.type`: normalmente `contact` em mensagens do cliente

No workflow local, os campos usados hoje sao:

- `{{$json.body.content}}`
- `{{$json.body.conversation.id}}`
- `{{$json.body.event}}`
- `{{$json.body.message_type}}`

## Exemplo de validacao no n8n

Se o webhook do n8n for um node `Webhook`, a expressao mais comum para validar se deve seguir para a IA e:

```js
$json.body.event === 'message_created' &&
$json.body.message_type === 'incoming'
```

## Variacoes por evento

Nem todo evento tem o mesmo payload.

Resumo rapido:

- `message_created` e `message_updated`: payload centrado em mensagem, com `conversation`, `account`, `inbox` e `sender`
- `conversation_created`: payload centrado na conversa
- `conversation_updated` e `conversation_status_changed`: incluem `changed_attributes`
- `contact_created` e `contact_updated`: payload centrado no contato
- `inbox_created` e `inbox_updated`: payload centrado na inbox
- `conversation_typing_on` e `conversation_typing_off`: incluem `user`, `conversation` e `is_private`

## Falha de entrega

Se o endpoint do n8n falhar:

- o Chatwoot registra o erro no log
- para `message_created` e `message_updated` em webhook do tipo `api_inbox_webhook`, a mensagem pode ser marcada como `failed`
- para webhooks normais de conta, nao existe retry nativo neste trecho do codigo

Isso significa que vale a pena manter o endpoint do n8n rapido e resiliente.

## Onde isso esta no codigo

O disparo do webhook acontece nestes pontos:

- listener dos eventos: `app/listeners/webhook_listener.rb`
- job do webhook: `app/jobs/webhook_job.rb`
- transporte HTTP: `lib/webhooks/trigger.rb`
- lista de eventos permitidos: `app/models/webhook.rb`
- payload de mensagem: `app/models/message.rb`
- payload de conversa: `app/presenters/conversations/event_data_presenter.rb`
- payload de inbox: `app/presenters/inbox/event_data_presenter.rb`

O workflow local do n8n que consome esse payload esta em:

- `n8n-workflow-local.json`

## Recomendacao pratica

Para a IA responder apenas mensagens do cliente, configure o n8n para processar somente quando:

- `event = message_created`
- `message_type = incoming`
- `private = false`

Filtro sugerido:

```js
$json.body.event === 'message_created' &&
$json.body.message_type === 'incoming' &&
$json.body.private !== true
```

## Observacao importante sobre o n8n

No n8n, o node `Webhook` encapsula a requisicao recebida. Por isso o JSON enviado pelo Chatwoot aparece dentro de:

```js
$json.body
```

O Chatwoot nao envia um campo `body`; quem adiciona isso e o proprio node do n8n.