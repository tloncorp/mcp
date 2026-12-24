::  oauth: types for OAuth 2.0 + PKCE agent
::
|%
+$  provider-id  @tas
::
::  $provider-config: OAuth provider endpoint configuration
::
::  .auth-url: authorization endpoint
::  .token-url: token exchange endpoint
::  .revoke-url: optional revocation endpoint
::  .client-id: OAuth client identifier
::  .client-secret: OAuth client secret
::  .redirect-uri: callback URL on this ship
::  .scopes: space-separated scope string
::  .token-resource: optional MCP/RFC8707 resource indicator
::  .token-auth: where token endpoint client credentials are sent
::
+$  token-auth-mode  ?(%basic %body)
::
+$  provider-config-1
  $:  auth-url=@t
      token-url=@t
      revoke-url=(unit @t)
      client-id=@t
      client-secret=@t
      redirect-uri=@t
      scopes=@t
  ==
::
+$  provider-config
  $:  auth-url=@t
      token-url=@t
      revoke-url=(unit @t)
      client-id=@t
      client-secret=@t
      redirect-uri=@t
      scopes=@t
      token-resource=(unit @t)
      token-auth=token-auth-mode
  ==
::
::  $grant: stored OAuth token set
::
::  .access-token: bearer token
::  .refresh-token: optional refresh token
::  .token-type: e.g. "Bearer"
::  .expires-at: absolute expiry time (or ~)
::  .scopes: granted scopes
::  .provider-id: which provider this grant is for
::
+$  grant
  $:  access-token=@t
      refresh-token=(unit @t)
      token-type=@t
      expires-at=(unit @da)
      scopes=@t
      =provider-id
  ==
::
::  $pending-auth: in-flight OAuth authorization
::
::  .state: random state parameter (lookup key)
::  .verifier: PKCE code verifier
::  .provider-id: which provider
::
+$  pending-auth
  $:  state=@t
      verifier=@t
      =provider-id
  ==
::
+$  state-0
  $:  %0
      providers=(map provider-id provider-config-1)
      grants=(map provider-id grant)
      pending=(map @t pending-auth)
  ==
::
::  state-1 adds relay-url for remote-connect flows through oauth-proxy.
::  when set, providers can be "managed" (client credentials live on
::  the relay, ship just signs requests with its +code).
::
+$  state-1
  $:  %1
      providers=(map provider-id provider-config-1)
      grants=(map provider-id grant)
      pending=(map @t pending-auth)
      relay-url=(unit @t)         ::  e.g. https://oauth.tlon.network
  ==
::
+$  state-2
  $:  %2
      providers=(map provider-id provider-config)
      grants=(map provider-id grant)
      pending=(map @t pending-auth)
      relay-url=(unit @t)
  ==
::
+$  versioned-state
  $%  state-0
      state-1
      state-2
  ==
::
+$  action
  $%  [%add-provider id=provider-id config=provider-config]
      [%remove-provider id=provider-id]
      [%update-provider id=provider-id config=provider-config]
      [%config-provider id=provider-id config=provider-config]
      [%connect id=provider-id]
      [%disconnect id=provider-id]
      [%revoke id=provider-id]
      [%force-refresh id=provider-id]
      [%remote-connect id=provider-id return-to=@t]
      [%set-relay-url url=(unit @t)]
      [%receive-grant =provider-id =grant]
      [%receive-refresh =provider-id refresh-id=@ta =grant]
      [%show-providers ~]
      [%show-grants ~]
      [%show-relay ~]
      [%show-config ~]
  ==
::
+$  update
  $%  [%grant-added =provider-id =grant]
      [%grant-removed =provider-id]
      [%grant-refreshed =provider-id =grant]
      [%token-expired =provider-id]
  ==
--
