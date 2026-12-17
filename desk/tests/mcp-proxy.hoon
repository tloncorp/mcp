::  The proxy exposes only configured upstreams.
::
/-  p=mcp-proxy
/=  proxy  /app/mcp-proxy
|%
++  env  %*(. *bowl:gall our ~zod, src ~zod, dap %mcp-proxy)
::
++  snapshot
  |=  app=agent:gall
  !<(state-5:p ~(on-save app env))
::
++  test-empty-proxy
  ^-  tang
  =/  app  +:~(on-init proxy env)
  =/  initial  (snapshot app)
  =/  act=action:p  [%set-client-key 'new-key']
  =/  updated  +:(~(on-poke app env) %mcp-proxy-action !>(act))
  =/  saved  (snapshot updated)
  ?:  ?&  =(~ servers.initial)
          =(~ server-order.initial)
          =(saved initial(client-key `'new-key'))
          =(saved (snapshot +:(~(on-load proxy env) !>(saved))))
      ==
    ~
  ~[leaf+"Initialization, key changes and reload leave the proxy empty"]
::
++  test-restore-upstreams
  ^-  tang
  =/  native=mcp-server:p
    ['Urbit MCP server' 'http://localhost:8080/mcp' ~[['x-api-key' 'key']] %.y ~ %proxy ~]
  =/  remote=mcp-server:p
    ['Example' 'https://example.test/mcp' ~ %.y ~ %proxy ~]
  =/  expected=state-5:p
    :*  %5
        (my ~[[%one remote] [%two remote(enabled %.n)]])
        ~[%two %one]
        (my ~[[%one %allow (sy ~['ping'])]])
        `'key'  ~  %.y
    ==
  =/  saved  expected
  =.  servers.saved  (~(put by servers.saved) %zod native)
  =.  servers.saved  (~(put by servers.saved) %urbit-mcp native)
  =.  server-order.saved  ~[%zod %two %urbit-mcp %one]
  =.  tool-filters.saved  (~(put by tool-filters.saved) %zod [%allow (sy ~['native-only'])])
  =/  [cards=(list card:agent:gall) app=agent:gall]
    (~(on-load proxy env) !>(saved))
  =/  primes
    %+  skim  cards
    |=(c=card:agent:gall ?=([%pass [%iris %init *] *] c))
  ?:  ?&  =(expected (snapshot app))
          ?=([[%pass [%iris %init %one ~] *] ~] primes)
      ==
    ~
  ~[leaf+"Only configured servers survive reload and only enabled servers initialize"]
::
++  test-configured-upstreams
  ^-  tang
  =/  local=mcp-server:p
    ['Urbit MCP server' 'http://localhost:8080/mcp' ~[['x-api-key' 'key']] %.y ~ %proxy ~]
  =/  remote=mcp-server:p
    local(url 'https://example.test/mcp')
  =/  saved=state-5:p
    :*  %5
        (my ~[[%zod remote] [%native local] [%urbit-mcp local(headers ~)]])
        ~[%zod %native %urbit-mcp]
        (my ~[[%zod %allow (sy ~['ping'])]])
        `'key'  ~  %.y
    ==
  ?:  =(saved (snapshot +:(~(on-load proxy env) !>(saved))))  ~
  ~[leaf+"Configured upstreams can share the ship's ID, name or URL"]
--
