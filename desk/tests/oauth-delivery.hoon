::  Stub only the scries and HTTP peers. Exercise the agents' real cards.
/-  oauth, mp=mcp-proxy
/+  *test-agent
/=  auth  /app/oauth
/=  proxy  /app/mcp-proxy
/=  examples  /tests/oauth
|%
++  prepare
  =/  m  (mare ,~)
  ^-  form:m
  ;<  ~  bind:m  (jab-bowl |=(b=bowl b(our ~zod, src ~zod)))
  %-  set-scry-gate
  |=  p=path
  ^-  (unit vase)
  ?+  p  ~
    [%j *]  `!>(`@p`~zod)
    [%e *]  `!>(`[@ud (unit @ud)]`[8.080 ~])
    [%gx @ %oauth @ %auth-header %docs %noun ~]  `!>(`@t`'Bearer next')
  ==
++  sent
  |=  cards=(list card)
  ^-  (list wire)
  %+  murn  cards
  |=  c=card
  ^-  (unit wire)
  ?.  ?=([%pass * %arvo %i %request *] c)  ~
  `p.c
++  only
  |=  cards=(list card)
  =/  wires  (sent cards)
  ?>  ?=([* ~] wires)
  i.wires
++  updated
  =/  g  original:examples
  g(access-token 'next')
++  deposit
  |=  key=@ta
  =/  grant=json
    (pairs:enjs:format ~[['accessToken' s+'next']])
  =/  action=json
    %-  pairs:enjs:format
    :~  ['action' s+'receive-refresh']  ['providerId' s+'docs']
        ['refreshId' s+key]  ['grant' grant]
    ==
  (do-poke %json !>(action))
++  test-only-the-pending-relay-id-can-renew
  %-  eval-mare
  =/  m  (mare ,~)
  ;<  ~  bind:m  prepare
  ;<  *  bind:m  (do-init %oauth auth)
  ;<  *  bind:m  (do-poke %oauth-action !>(`action:oauth`[%set-relay-url `'https://relay.test']))
  ;<  *  bind:m  (do-poke %oauth-action !>(`action:oauth`[%receive-grant %docs original:examples]))
  =/  force  !>(`action:oauth`[%force-refresh %docs])
  ;<  first=(list card)  bind:m  (do-poke %oauth-action force)
  =/  =wire  (only first)
  ?>  ?=([%iris %relay-refresh %docs @ ~] wire)
  ;<  more=(list card)  bind:m  (do-poke %oauth-action force)
  ;<  ~  bind:m  (ex-equal !>(more) !>(~))
  ;<  wrong=(list card)  bind:m  (deposit 'wrong')
  ;<  ~  bind:m  (ex-equal !>(wrong) !>(~))
  ;<  *  bind:m  (do-arvo wire [%iris %http-response %finished [204 ~] ~])
  ;<  good=(list card)  bind:m  (deposit i.t.t.t.wire)
  ;<  ~  bind:m  (ex-equal !>((notified:examples good [%grant-refreshed %docs updated])) !>(&))
  ;<  again=(list card)  bind:m  (deposit i.t.t.t.wire)
  (ex-equal !>(again) !>(~))
::
++  setup-proxy
  =/  m  (mare ,~)
  ^-  form:m
  ;<  ~  bind:m  prepare
  ;<  *  bind:m  (do-init %mcp-proxy proxy)
  ;<  *  bind:m  (do-poke %mcp-proxy-action !>(`action:mp`[%set-client-key 'test']))
  =/  server=mcp-server:mp  ['Docs' 'https://example.test' ~ & `%docs %proxy ~]
  ;<  *  bind:m  (do-poke %mcp-proxy-action !>(`action:mp`[%config-oauth-server %docs server]))
  (pure:m ~)
++  call
  |=  url=@t
  =/  body=@t  '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"docs_lookup","arguments":{}}}'
  =/  req=request:http
    :*  ?:(=('/apps/mcp/api/tools/docs' url) %'GET' %'POST')  url
        ~[['host' 'localhost'] ['content-type' 'application/json'] ['x-api-key' 'test']]
        `(as-octs:mimes:html body)
    ==
  =/  incoming=inbound-request:eyre  [& | [%ipv4 .127.0.0.1] req]
  (do-poke %handle-http-request !>([`@ta`'fixture' incoming]))
++  update
  |=  evt=update:oauth
  (do-agent /oauth/grants [~zod %oauth] [%fact %oauth-update !>(evt)])
++  unauthorized
  |=  cards=(list card)
  %+  lien  cards
  |=  c=card
  ?.  ?=([%give %fact * %http-response-header *] c)  |
  =/  [%give %fact * %http-response-header data=vase]  c
  =(401 status-code:!<(response-header:http data))
++  test-only-401-waiters-retry-and-only-once
  %-  eval-mare
  =/  m  (mare ,~)
  ;<  ~  bind:m  setup-proxy
  ;<  started=(list card)  bind:m  (call '/apps/mcp/mcp')
  =/  renewal  `update:oauth`[%grant-refreshed %docs updated]
  ;<  early=(list card)  bind:m  (update renewal)
  ;<  ~  bind:m  (ex-equal !>((sent early)) !>(~))
  =/  rejection=sign-arvo  [%iris %http-response %finished [401 ~] ~]
  ;<  *  bind:m  (do-arvo (only started) rejection)
  ;<  retried=(list card)  bind:m  (update renewal)
  ;<  failed=(list card)  bind:m  (do-arvo (only retried) rejection)
  ;<  ~  bind:m  (ex-equal !>((unauthorized failed)) !>(&))
  ;<  again=(list card)  bind:m  (update renewal)
  (ex-equal !>((sent again)) !>(~))
::
++  test-switch-cancels-queued-retry
  %-  eval-mare
  =/  m  (mare ,~)
  ;<  ~  bind:m  setup-proxy
  ;<  request=(list card)  bind:m  (call '/apps/mcp/mcp')
  ;<  *  bind:m  (do-arvo (only request) [%iris %http-response %finished [401 ~] ~])
  ;<  failed=(list card)  bind:m  (update [%grant-added %docs updated])
  ;<  ~  bind:m  (ex-equal !>((unauthorized failed)) !>(&))
  ;<  late=(list card)  bind:m  (update [%grant-refreshed %docs updated])
  (ex-equal !>((sent late)) !>(~))
::
++  test-disconnect-cancels-scheduled-discovery
  %-  eval-mare
  =/  m  (mare ,~)
  ;<  ~  bind:m  setup-proxy
  ;<  added=(list card)  bind:m  (update [%grant-added %docs updated])
  ?>  ?=([[%pass * %arvo %b %wait *] ~] added)
  ;<  ~  bind:m  (wait ~s1)
  ;<  *  bind:m  (update [%grant-removed %docs])
  ;<  late=(list card)  bind:m  (do-arvo p.i.added [%behn %wake ~])
  (ex-equal !>(late) !>(~))
::
++  check-late-response
  |=  url=@t
  %-  eval-mare
  =/  m  (mare ,~)
  ;<  ~  bind:m  setup-proxy
  ;<  request=(list card)  bind:m  (call url)
  ;<  failed=(list card)  bind:m  (update [%grant-removed %docs])
  ;<  ~  bind:m  (ex-equal !>((unauthorized failed)) !>(&))
  =/  body=@t  '{"result":{"tools":[{"name":"private"}]}}'
  ;<  late=(list card)  bind:m
    (do-arvo (only request) [%iris %http-response %finished [200 ~] `['application/json' (as-octs:mimes:html body)]])
  (ex-equal !>(late) !>(~))
++  test-disconnect-discards-old-tools  (check-late-response '/apps/mcp/api/tools/docs')
++  test-disconnect-discards-old-direct-result  (check-late-response '/apps/mcp/mcp/docs')
--
