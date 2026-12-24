::  A refresh continues one grant. Authorization always replaces it.
/-  oauth
/+  oauth-json
/=  oauth-agent  /app/oauth
|%
++  env
  %*(. *bowl:gall our ~zod, src ~zod, dap %oauth, now ~2026.12.22, eny 0v1)
++  original  `grant:oauth`['old' `'r1' 'Bearer' ~ 'repo read' %docs]
++  poke
  |=  [app=agent:gall act=action:oauth]
  (~(on-poke app env) %oauth-action !>(act))
++  grant
  |=  app=agent:gall
  =/  saved  !<(state-2:oauth ~(on-save app env))
  (~(get by grants.saved) %docs)
++  cfg
  ^-  provider-config:oauth
  ['https://example.test' 'https://example.test/token' ~ 'id' '' '' 'repo read' ~ %basic]
++  configured
  +:(poke +:~(on-init oauth-agent env) [%config-provider %docs cfg])
++  initial
  +:(poke configured [%receive-grant %docs original])
++  request
  |=  app=agent:gall
  ^-  [path agent:gall]
  =/  [cards=(list card:agent:gall) next=agent:gall]
    (poke app [%force-refresh %docs])
  =/  requests
    %+  murn  cards
    |=  c=card:agent:gall
    ^-  (unit wire)
    ?.  ?=([%pass [%iris %token-refresh %docs @ ~] %arvo %i %request *] c)  ~
    `p.c
  ?>  ?=([* ~] requests)
  [i.requests next]
++  respond
  |=  [app=agent:gall =wire code=@ud body=@t]
  %+  ~(on-arvo app env)  wire
  [%iris %http-response %finished [code ~] `['application/json' (as-octs:mimes:html body)]]
++  notified
  |=  [cards=(list card:agent:gall) event=update:oauth]
  ^-  ?
  %+  lien  cards
  |=  c=card:agent:gall
  ?.  ?=([%give %fact * %oauth-update *] c)  |
  =/  [%give %fact * %oauth-update data=vase]  c
  =(event !<(update:oauth data))
::
++  begin
  |=  [app=agent:gall pid=provider-id:oauth nonce=@uv]
  ^-  agent:gall
  =/  bowl  env
  =.  eny.bowl  nonce
  +:(~(on-poke app bowl) %oauth-action !>(`action:oauth`[%connect pid]))
::
::  Deliver a successful local exchange after the owner has moved on.
::  It must neither change the saved grant nor publish a second change.
++  ignored
  |=  [app=agent:gall expected=(unit grant:oauth)]
  ^-  ?
  =/  late  (respond app /iris/token-exchange/0v1 200 '{"access_token":"old-login"}')
  &(=(~ -.late) =(expected (grant +.late)))
::
++  stops
  ^-  (list action:oauth)
  ~[[%disconnect %docs] [%remove-provider %docs] [%revoke %docs]]
::
++  test-disconnect-cancels-even-the-first-sign-in
  ^-  tang
  =/  app  (begin configured %docs 0v1)
  =/  success
    %+  levy  stops
    |=  act=action:oauth
    =/  off  (poke app act)
    &(=(~ -.off) (ignored +.off ~))
  ?:  success  ~
  ~[leaf+"A late exchange cannot create a first grant after disconnect"]
::
++  test-disconnect-remove-and-revoke-cancel-pending-sign-in
  ^-  tang
  =/  app  (begin initial %docs 0v1)
  =/  success
    %+  levy  stops
    |=  act=action:oauth
    =/  off  (poke app act)
    &((notified -.off [%grant-removed %docs]) (ignored +.off ~))
  ?:  success  ~
  ~[leaf+"Stopping a provider retires outstanding sign-ins with its grant"]
::
++  test-newest-login-wins-without-cancelling-another-provider
  ^-  tang
  =/  app  +:(poke configured [%config-provider %mail cfg])
  =.  app  (begin (begin (begin app %docs 0v1) %mail 0v3) %docs 0v2)
  =/  fresh  (respond app /iris/token-exchange/0v2 200 '{"access_token":"new-login"}')
  =/  winner  (need (grant +.fresh))
  =/  other  (respond +.fresh /iris/token-exchange/0v3 200 '{"access_token":"mail"}')
  =/  saved  !<(state-2:oauth ~(on-save +.other env))
  ?:  ?&  (ignored app ~)
          =('new-login' access-token.winner)
          (notified -.fresh [%grant-added %docs winner])
          (ignored +.fresh `winner)
          =('mail' access-token:(~(got by grants.saved) %mail))
      ==
    ~
  ~[leaf+"Only the newest local sign-in for each provider can complete"]
::
++  test-success-retires-older-logins-from-a-previous-save
  ^-  tang
  =/  app  (begin configured %docs 0v2)
  =/  saved  !<(state-2:oauth ~(on-save app env))
  ::  Older versions could save more than one exchange for a provider.
  =.  pending.saved  (~(put by pending.saved) '0v1' ['0v1' 'earlier' %docs])
  =/  restored  +:(~(on-load oauth-agent env) !>(saved))
  =/  fresh  (respond restored /iris/token-exchange/0v2 200 '{"access_token":"winner"}')
  =/  winner  (need (grant +.fresh))
  ?:  &(=('winner' access-token.winner) (ignored +.fresh `winner))  ~
  ~[leaf+"Success must retire all prior logins, including those saved before upgrade"]
::
++  test-replacement-grant-retires-a-local-exchange
  ^-  tang
  =/  app  (begin configured %docs 0v1)
  =/  current  +:(poke app [%receive-grant %docs original])
  =/  restored  +:(~(on-load oauth-agent env) ~(on-save current env))
  ?:  (ignored restored `original)  ~
  ~[leaf+"A local response cannot overwrite a delivered grant across reload"]
::
++  test-renewal-leaves-an-intentional-sign-in-pending
  ^-  tang
  =/  [=wire app=agent:gall]  (request (begin initial %docs 0v1))
  =/  updated  +:(respond app wire 200 '{"access_token":"renewed"}')
  =/  fresh  (respond updated /iris/token-exchange/0v1 200 '{"access_token":"new-login"}')
  =/  current  (need (grant +.fresh))
  ?:  &(=('new-login' access-token.current) (notified -.fresh [%grant-added %docs current]))  ~
  ~[leaf+"Refreshing the old account cannot cancel the owner's new sign-in"]
::
++  test-refresh-preserves-omitted-fields
  ^-  tang
  =/  [=wire app=agent:gall]  (request initial)
  =/  [cards=(list card:agent:gall) next=agent:gall]
    (respond app wire 200 '{"access_token":"new"}')
  =/  base  original
  =/  expected  base(access-token 'new')
  ?:  &(=(`expected (grant next)) (notified cards [%grant-refreshed %docs expected]))
    ~
  ~[leaf+"Refresh must retain omitted credentials and scopes"]
::
++  test-refresh-rotates-token-without-changing-scope-order
  ^-  tang
  =/  [=wire app=agent:gall]  (request initial)
  =/  [cards=(list card:agent:gall) next=agent:gall]
    (respond app wire 200 '{"access_token":"new","refresh_token":"r2","scope":"read  repo"}')
  =/  base  original
  =/  expected  base(access-token 'new', refresh-token `'r2')
  ?:  ?&  =(`expected (grant next))
          (notified cards [%grant-refreshed %docs expected])
          =(`expected (grant +:(respond next wire 400 '{"error":"invalid_grant"}')))
      ==
    ~
  ~[leaf+"Order is immaterial and a refresh may complete only once"]
::
++  test-changed-scopes-announce-new-grant
  ^-  tang
  =/  [=wire app=agent:gall]  (request initial)
  =/  [cards=(list card:agent:gall) next=agent:gall]
    (respond app wire 200 '{"access_token":"new","scope":"read"}')
  =/  base  original
  =/  expected  base(access-token 'new', scopes 'read')
  ?:  &(=(`expected (grant next)) (notified cards [%grant-added %docs expected]))  ~
  ~[leaf+"Changed authorization requires fresh consent"]
::
++  test-new-login-does-not-inherit-refresh-token
  ^-  tang
  =/  [=wire app=agent:gall]  (request initial)
  =/  base  original
  =/  other  base(access-token 'other', refresh-token ~)
  =/  [cards=(list card:agent:gall) next=agent:gall]
    (poke app [%receive-grant %docs other])
  =/  late  (respond next wire 200 '{"access_token":"stale"}')
  =/  failed  (respond next wire 400 '{"error":"invalid_grant"}')
  ?:  ?&  (notified cards [%grant-added %docs other])
          =(`other (grant next))
          =(~ -.late)  =(`other (grant +.late))
          =(~ -.failed)  =(`other (grant +.failed))
      ==
    ~
  ~[leaf+"Neither late success nor invalid_grant may change a replacement"]
::
++  test-late-refresh-cannot-undo-disconnect-or-reload
  ^-  tang
  =/  [=wire app=agent:gall]  (request initial)
  =/  off  +:(poke app [%disconnect %docs])
  =/  restored  +:(~(on-load oauth-agent env) ~(on-save app env))
  =/  body  '{"access_token":"stale"}'
  ?:  ?&  =(~ (grant +:(respond off wire 200 body)))
          =(`original (grant +:(respond restored wire 200 body)))
      ==
    ~
  ~[leaf+"An old request cannot restore a grant or survive a reload"]
::
++  test-unmatched-relay-delivery-is-inert
  ^-  tang
  =/  jon
    (need (de:json:html '{"action":"receive-refresh","providerId":"docs","refreshId":"0v1","grant":{"accessToken":"foreign"}}'))
  =/  act  (need (action-from-json:oauth-json jon))
  =/  result  (poke initial act)
  =/  bad
    (need (de:json:html '{"action":"receive-refresh","providerId":"docs","grant":{"accessToken":"foreign"}}'))
  ?:  ?&  ?=([%receive-refresh %docs %'0v1' *] act)
          =(~ -.result)  =(`original (grant +.result))
          =(~ (action-from-json:oauth-json bad))
      ==
    ~
  ~[leaf+"An unsolicited or malformed refresh must not fall back to login"]
--
