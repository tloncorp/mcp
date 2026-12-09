::  api-tools: MCP tools and HTTP requests from OpenAPI and Discovery schemas
::
/+  jut=json-utils, url-utils
|%
++  http-methods  (silt ~['get' 'post' 'put' 'patch' 'delete'])
::
++  normalize-method
  |=  method=@t
  ^-  @t
  (crip (cass (trip method)))
::
++  spec-to-tools
  |=  spec=json
  ^-  (list json)
  ::  detect format: Google Discovery vs OpenAPI
  =/  kind=@t  (get-json-string:jut spec 'kind')
  ?:  =(kind 'discovery#restDescription')
    (discovery-to-tools spec)
  (openapi-to-tools spec)
::
++  discovery-to-tools
  |=  spec=json
  ^-  (list json)
  =/  resources=json  (get-json-field:jut spec 'resources')
  ?.  ?=(%o -.resources)  ~
  =/  res  (mule |.((walk-discovery-resources spec resources)))
  ?:(?=(%& -.res) p.res ~)
::
++  walk-discovery-resources
  |=  [spec=json resources=json]
  ^-  (list json)
  ?~  resources  ~
  ?.  ?=(%o -.resources)  ~
  %-  zing
  %+  turn  ~(tap by p.resources)
  |=  [rname=@t robj=json]
  ?~  robj  ~
  ?.  ?=(%o -.robj)  ~
  =/  methods=json  (get-json-field:jut robj 'methods')
  =/  method-tools=(list json)
    ?~  methods  ~
    ?.  ?=(%o -.methods)  ~
    %+  murn  ~(tap by p.methods)
    |=  [mname=@t mobj=json]
    ^-  (unit json)
    ?~  mobj  ~
    ?.  ?=(%o -.mobj)  ~
    =/  op-id=@t  (get-json-string:jut mobj 'id')
    ?:  =('' op-id)  ~
    =/  desc=@t  (get-json-string:jut mobj 'description')
    =/  params-obj=json  (get-json-field:jut mobj 'parameters')
    =/  props=(map @t json)  ~
    =/  reqs=(list json)  ~
    =?  props  &(?=(^ params-obj) ?=(%o -.params-obj))
      %-  ~(gas by props)
      %+  murn  ~(tap by p.params-obj)
      |=  [pname=@t pobj=json]
      ^-  (unit [@t json])
      ?~  pobj  ~
      ?.  ?=(%o -.pobj)  ~
      =/  schema=json  (discovery-schema spec pobj op-id 12)
      ?>  ?=(%o -.schema)
      =/  fields=(map @t json)  p.schema
      =.  fields  (~(del by fields) 'required')
      =.  fields  (~(del by fields) 'location')
      =.  fields  (~(del by fields) 'repeated')
      ::  Keep the scalar parameter fallback without constraining any/objects.
      =?  fields
        ?&  =('' (get-json-string:jut pobj 'type'))
            =('' (get-json-string:jut pobj '$ref'))
            !(~(has by fields) 'type')
            !(~(has by fields) 'properties')
            !(~(has by fields) 'items')
            !(~(has by fields) 'additionalProperties')
        ==
        (~(put by fields) 'type' s+'string')
      =/  repeated=json  (get-json-field:jut pobj 'repeated')
      =/  prop=json
        ?:  =(b+.y repeated)
          =/  desc=@t  (get-json-string:jut [%o fields] 'description')
          =/  array=(map @t json)
            %-  malt
            ^-  (list [@t json])
            :~  ['type' s+'array']
                ['items' [%o (~(del by fields) 'description')]]
            ==
          =?  array  !=('' desc)
            (~(put by array) 'description' s+desc)
          [%o array]
        [%o fields]
      `[pname prop]
    =?  reqs  &(?=(^ params-obj) ?=(%o -.params-obj))
      %+  murn  ~(tap by p.params-obj)
      |=  [pname=@t pobj=json]
      ?~  pobj  ~
      ?.  ?=(%o -.pobj)  ~
      ?.  =([~ %b %.y] (~(get by p.pobj) 'required'))  ~
      `s+pname
    =/  has-req=?  (~(has by p.mobj) 'request')
    =?  props  has-req
      (~(put by props) 'body' (discovery-schema spec (get-json-field:jut mobj 'request') op-id 12))
    =?  reqs  has-req  (snoc reqs s+'body')
    %-  some
    %-  pairs:enjs:format
    :~  ['name' s+op-id]
        ['description' s+desc]
        ['annotations' (method-annotations (get-json-string:jut mobj 'httpMethod'))]
        :-  'inputSchema'
        %-  pairs:enjs:format
        :~  ['type' s+'object']
            ['properties' [%o props]]
            ['required' [%a reqs]]
        ==
    ==
  =/  sub-resources=json  (get-json-field:jut robj 'resources')
  =/  sub-tools=(list json)
    ?~  sub-resources  ~
    ?.  ?=(%o -.sub-resources)  ~
    (walk-discovery-resources spec sub-resources)
  (weld method-tools sub-tools)
::
++  discovery-schema
  |=  [spec=json schema=json method-id=@t depth=@ud]
  ^-  json
  ::  Discovery references are names in schemas, not JSON pointers.
  ::  Bound expansion so recursive Google schemas remain finite.
  ?:  =(0 depth)  [%o ~]
  ?~  schema  [%o ~]
  ?.  ?=(%o -.schema)  [%o ~]
  =/  ref=@t  (get-json-string:jut schema '$ref')
  ?:  !=('' ref)
    =/  target=json  (get-json-field:jut (get-json-field:jut spec 'schemas') ref)
    =/  resolved=json  (discovery-schema spec target method-id (sub depth 1))
    =/  desc=@t  (get-json-string:jut schema 'description')
    ?:  =('' desc)  resolved
    ?>  ?=(%o -.resolved)
    [%o (~(put by p.resolved) 'description' s+desc)]
  =/  fields=(map @t json)  p.schema
  =.  fields  (~(del by fields) 'id')
  =.  fields  (~(del by fields) 'annotations')
  ::  Draft-03 property flags become required names on the parent object.
  =/  required=json  (get-json-field:jut schema 'required')
  =?  fields  ?&(?=(^ required) ?=(%b -.required))
    (~(del by fields) 'required')
  =?  fields  =('any' (get-json-string:jut schema 'type'))
    (~(del by fields) 'type')
  ::  Discovery parameter bounds are strings; JSON Schema needs numbers.
  =/  bounds=(list @t)  ~['minimum' 'maximum']
  =.  fields
    |-
    ?~  bounds  fields
    =/  bound=json  (get-json-field:jut [%o fields] i.bounds)
    ?~  bound  $(bounds t.bounds)
    ?.  ?=(%s -.bound)  $(bounds t.bounds)
    =/  next=(map @t json)
      =/  parsed=(unit json)  (de:json:html p.bound)
      ?~  parsed  (~(del by fields) i.bounds)
      ?.  ?=(%n -.u.parsed)  (~(del by fields) i.bounds)
      (~(put by fields) i.bounds u.parsed)
    $(bounds t.bounds, fields next)
  =/  typ=@t  (get-json-string:jut schema 'type')
  =?  fields  (~(has by fields) 'default')
    ?:  !(~(has in (silt ~['integer' 'number' 'boolean'])) typ)  fields
    =/  value=json  (get-json-field:jut schema 'default')
    =?  value  ?&(?=(^ value) ?=(%s -.value))
      (fall (de:json:html p.value) ~)
    ?.  (valid-discovery-default typ value)  (~(del by fields) 'default')
    (~(put by fields) 'default' value)
  =/  props=json  (get-json-field:jut schema 'properties')
  =?  fields  ?&(?=(^ props) ?=(%o -.props))
    =/  reqs=(list json)  (get-json-array:jut schema 'required')
    =/  required-props=(list json)
      %+  murn  ~(tap by p.props)
      |=  [name=@t prop=json]
      =/  methods=(list json)
        (get-json-array:jut (get-json-field:jut prop 'annotations') 'required')
      ?.  ?|  =(b+.y (get-json-field:jut prop 'required'))
              (lien methods |=(method=json =(method s+method-id)))
          ==
        ~
      ?:  (lien reqs |=(req=json =(req s+name)))  ~
      `s+name
    =?  fields  ?=(^ required-props)
      (~(put by fields) 'required' a+(weld reqs required-props))
    =/  expanded=(map @t json)
      %-  ~(run by p.props)
      |=  prop=json
      (discovery-schema spec prop method-id (sub depth 1))
    (~(put by fields) 'properties' [%o expanded])
  =/  items=json  (get-json-field:jut schema 'items')
  =?  fields  ?&(?=(^ items) ?=(%o -.items))
    (~(put by fields) 'items' (discovery-schema spec items method-id (sub depth 1)))
  =/  extra=json  (get-json-field:jut schema 'additionalProperties')
  =?  fields  ?&(?=(^ extra) ?=(%o -.extra))
    (~(put by fields) 'additionalProperties' (discovery-schema spec extra method-id (sub depth 1)))
  [%o fields]
::
++  valid-discovery-default
  |=  [typ=@t value=json]
  ^-  ?
  ?~  value  %.n
  ?:  =('boolean' typ)  ?=(%b -.value)
  ?.  ?=(%n -.value)  %.n
  ?:  =('number' typ)  %.y
  ::  Omit fractional/exponent integer defaults rather than emit a bad hint.
  =/  digits=tape  (trip p.value)
  ?&  =(~ (find "." digits))
      =(~ (find "e" digits))
      =(~ (find "E" digits))
  ==
::
++  method-annotations
  |=  method=@t
  ^-  json
  ::  Remote specs cannot grant read-only status to a mutating HTTP method.
  =/  read-only=?  =('get' (normalize-method method))
  (pairs:enjs:format ~[['readOnlyHint' b+read-only]])
::
++  openapi-to-tools
  |=  spec=json
  ^-  (list json)
  =/  paths=json  (get-json-field:jut spec 'paths')
  ?.  ?=(%o -.paths)  ~
  =/  result=(list json)  ~
  =/  items=(list [@t json])  ~(tap by p.paths)
  |-
  ?~  items  (flop result)
  =/  [path-str=@t path-item=json]  i.items
  ?.  ?=(%o -.path-item)  $(items t.items)
  =/  meths=(list [@t json])  ~(tap by p.path-item)
  =/  path-tools=(list json)
    =/  ml=(list [@t json])  meths
    |-
    ?~  ml  ~
    =/  [meth=@t op=json]  i.ml
    ?.  (~(has in http-methods) meth)  $(ml t.ml)
    ?.  ?=(%o -.op)  $(ml t.ml)
    =/  op-id=@t  (get-json-string:jut op 'operationId')
    ?:  =('' op-id)  $(ml t.ml)
    =/  desc=@t  (get-json-string:jut op 'summary')
    =?  desc  =('' desc)  (get-json-string:jut op 'description')
    ::  skip streaming/webhook by tag
    =/  skip=?
      =/  tags=(unit json)  (~(get by p.op) 'tags')
      ?~  tags  %.n
      ?.  ?=(%a -.u.tags)  %.n
      %+  lien  p.u.tags
      |=  tag=json
      ?.  ?=(%s -.tag)  %.n
      =/  lo=tape  (cass (trip p.tag))
      ?|  !=(~ (find "stream" lo))
          !=(~ (find "webhook" lo))
      ==
    ?:  skip  $(ml t.ml)
    ::  build a tool schema from path/query parameters and requestBody
    =/  tool=json
      %-  pairs:enjs:format
      :~  ['name' s+op-id]
          ['description' s+desc]
          ['annotations' (method-annotations meth)]
          ['inputSchema' (operation-input-schema spec path-str path-item op)]
      ==
    [tool $(ml t.ml)]
  $(items t.items, result (weld path-tools result))
::
++  find-operation
  |=  [spec=json op-id=@t]
  ^-  (unit [path=@t method=@t operation=json])
  =/  kind=@t  (get-json-string:jut spec 'kind')
  ?:  =(kind 'discovery#restDescription')
    (find-discovery-operation spec op-id)
  =/  paths=json  (get-json-field:jut spec 'paths')
  ?.  ?=(%o -.paths)  ~
  =/  items=(list [@t json])  ~(tap by p.paths)
  |-
  ?~  items  ~
  =/  [path-str=@t path-item=json]  i.items
  ?.  ?=(%o -.path-item)
    $(items t.items)
  =/  methods=(list [@t json])  ~(tap by p.path-item)
  =/  found=(unit [path=@t method=@t operation=json])
    =/  ml=(list [@t json])  methods
    |-
    ?~  ml  ~
    =/  [m=@t op=json]  i.ml
    ?.  (~(has in http-methods) m)  $(ml t.ml)
    ?.  ?=(%o -.op)  $(ml t.ml)
    =/  this-id=@t  (get-json-string:jut op 'operationId')
    ?:  =(this-id op-id)  `[path-str m op]
    $(ml t.ml)
  ?^  found  found
  $(items t.items)
::
++  find-discovery-operation
  |=  [spec=json op-id=@t]
  ^-  (unit [path=@t method=@t operation=json])
  =/  resources=json  (get-json-field:jut spec 'resources')
  ?~  resources  ~
  ?.  ?=(%o -.resources)  ~
  (search-discovery-resources resources op-id)
::
++  search-discovery-resources
  |=  [resources=json op-id=@t]
  ^-  (unit [path=@t method=@t operation=json])
  ?~  resources  ~
  ?.  ?=(%o -.resources)  ~
  =/  items=(list [@t json])  ~(tap by p.resources)
  |-
  ?~  items  ~
  =/  [rname=@t robj=json]  i.items
  ?~  robj  $(items t.items)
  ?.  ?=(%o -.robj)  $(items t.items)
  ::  check methods
  =/  methods=json  (get-json-field:jut robj 'methods')
  =/  found=(unit [path=@t method=@t operation=json])
    ?~  methods  ~
    ?.  ?=(%o -.methods)  ~
    =/  ml=(list [@t json])  ~(tap by p.methods)
    |-
    ?~  ml  ~
    =/  [mname=@t mobj=json]  i.ml
    ?~  mobj  $(ml t.ml)
    ?.  ?=(%o -.mobj)  $(ml t.ml)
    =/  mid=@t  (get-json-string:jut mobj 'id')
    ?.  =(mid op-id)  $(ml t.ml)
    =/  http-method=@t  (get-json-string:jut mobj 'httpMethod')
    =/  mpath=@t
      =/  fp=@t  (get-json-string:jut mobj 'flatPath')
      ?:(=('' fp) (get-json-string:jut mobj 'path') fp)
    `[mpath http-method mobj]
  ?^  found  found
  ::  recurse sub-resources
  =/  sub=json  (get-json-field:jut robj 'resources')
  =/  sub-found=(unit [path=@t method=@t operation=json])
    ?~  sub  ~
    ?.  ?=(%o -.sub)  ~
    (search-discovery-resources sub op-id)
  ?^  sub-found  sub-found
  $(items t.items)
::
++  build-api-url
  |=  [base=@t path-template=@t args=json]
  ^-  @t
  ::  substitute {param} in the path with values from args
  =/  base-t=tape  (trip base)
  ::  strip trailing / from base
  =?  base-t  &(!=(~ base-t) =('/' (rear base-t)))
    (snip base-t)
  =/  path-t=tape  (trip path-template)
  ::  ensure a '/' separator between base and path. discovery spec
  ::  paths (e.g. "users/{userId}/profile") omit the leading slash.
  =?  path-t  &(!=(~ path-t) !=('/' -.path-t))
    ['/' path-t]
  =/  result=tape  base-t
  =/  i=@ud  0
  |-
  ?:  (gte i (lent path-t))
    (crip result)
  =/  c=@  (snag i path-t)
  ?.  =(c '{')
    $(result (snoc result c), i +(i))
  ::  find closing }
  =/  rest=tape  (slag +(i) path-t)
  =/  close=(unit @ud)  (find "}" rest)
  ?~  close
    $(result (snoc result c), i +(i))
  =/  param-name=@t  (crip (scag u.close rest))
  =/  param-val=@t  (get-json-string:jut args param-name)
  =/  val-tape=tape  (trip (percent-encode:url-utils param-val))
  $(result (weld result val-tape), i (add i (add 2 u.close)))
::
++  build-query-string
  |=  [params=(list json) args=json]
  ^-  @t
  ?.  ?=(%o -.args)  ''
  =/  query-parts=(list @t)
    %+  murn  params
    |=  param=json
    ^-  (unit @t)
    ?~  param  ~
    ?.  ?=(%o -.param)  ~
    =/  pin=@t  (get-json-string:jut param 'in')
    ?.  =(pin 'query')  ~
    =/  pname=@t  (get-json-string:jut param 'name')
    =/  val=(unit json)  (~(get by p.args) pname)
    ?~  val  ~
    =/  v=@t  (json-query-value u.val)
    ?:  =('' v)  ~
    =/  part=@t
      %+  rap  3
      :~  (percent-encode:url-utils pname)  '='  (percent-encode:url-utils v)
      ==
    `part
  ?~  query-parts  ''
  =/  result=@t  i.query-parts
  =/  rest=(list @t)  t.query-parts
  |-
  ?~  rest  (cat 3 '?' result)
  $(result (cat 3 result (cat 3 '&' i.rest)), rest t.rest)
::
++  get-spec-base-url
  |=  spec=json
  ^-  @t
  =/  kind=@t  (get-json-string:jut spec 'kind')
  ?:  =(kind 'discovery#restDescription')
    ::  Google Discovery: use baseUrl or rootUrl
    =/  base=@t  (get-json-string:jut spec 'baseUrl')
    ?:(=('' base) (get-json-string:jut spec 'rootUrl') base)
  ::  Swagger 2.0: compose scheme+host+basePath when available;
  ::  fall back to just basePath (a path the caller will append to
  ::  the operator-supplied upstream URL).
  ::
  =/  swagger-version=@t  (get-json-string:jut spec 'swagger')
  ?:  !=('' swagger-version)
    =/  base-path=@t  (get-json-string:jut spec 'basePath')
    =/  host=@t  (get-json-string:jut spec 'host')
    ?:  =('' host)  base-path
    =/  schemes=json  (get-json-field:jut spec 'schemes')
    =/  scheme=@t
      ?.  ?=(%a -.schemes)  'https'
      ?~  p.schemes  'https'
      ::  pull out the first scheme as the default; then walk t.p.schemes
      ::  (which keeps its full list type including the empty case) to
      ::  see if any element prefers 'https' — if so, use it.
      ::
      =/  first-scheme=@t
        ?:  ?=(%s -.i.p.schemes)  p.i.p.schemes
        'https'
      ?:  =('https' first-scheme)  'https'
      =/  has-https=?
        =/  rest  t.p.schemes
        |-  ^-  ?
            ?~  rest  %.n
            ?:  ?=(%s -.i.rest)
              ?:  =('https' p.i.rest)  %.y
              $(rest t.rest)
            $(rest t.rest)
      ?:  has-https  'https'
      first-scheme
    %+  rap  3
    :~  scheme  '://'  host  base-path
    ==
  ::  OpenAPI 3.0: use servers[0].url
  =/  servers=json  (get-json-field:jut spec 'servers')
  ?.  ?=([%a *] servers)  ''
  ?~  p.servers  ''
  (get-json-string:jut i.p.servers 'url')
::
++  extract-path-params
  |=  path-template=@t
  ^-  (set @t)
  =/  t=tape  (trip path-template)
  =/  result=(set @t)  ~
  |-
  ?~  t  result
  ?.  =(i.t '{')  $(t t.t)
  =/  rest=tape  t.t
  =/  close=(unit @ud)  (find "}" rest)
  ?~  close  result
  =/  param=@t  (crip (scag u.close rest))
  $(t (slag +(u.close) rest), result (~(put in result) param))
::
++  build-args-query
  |=  [args=json exclude=(set @t) repeated=(set @t)]
  ^-  @t
  ?.  ?=(%o -.args)  ''
  =/  items=(list [@t json])  ~(tap by p.args)
  =/  parts=(list @t)
    %-  zing
    %+  turn  items
    |=  [key=@t val=json]
    ^-  (list @t)
    ?:  (~(has in exclude) key)  ~
    ::  skip null values — json `~` is the atom 0 and crashes -.val
    ?~  val  ~
    =/  values=(list json)
      ?:  &((~(has in repeated) key) ?=(%a -.val))  p.val
      ~[val]
    %+  murn  values
    |=  value=json
    ^-  (unit @t)
    =/  v=@t  (json-query-value value)
    ?:  =('' v)  ~
    %-  some
    %+  rap  3
    :~  (percent-encode:url-utils key)  '='  (percent-encode:url-utils v)
    ==
  ?~  parts  ''
  =/  result=@t  i.parts
  =/  rest=(list @t)  t.parts
  |-
  ?~  rest  (cat 3 '?' result)
  $(result (cat 3 result (cat 3 '&' i.rest)), rest t.rest)
::
++  get-request-body-json
  |=  args=json
  ^-  json
  ?.  ?=(%o -.args)  [%o ~]
  =/  body=(unit json)  (~(get by p.args) 'body')
  ?~  body  args
  u.body
::
++  request-body-error
  |=  [spec=json op=json args=json]
  ^-  (unit @t)
  =/  discovery=?
    =('discovery#restDescription' (get-json-string:jut spec 'kind'))
  =/  declaration=json
    ?:  discovery  (get-json-field:jut op 'request')
    (resolve-openapi-ref spec (get-json-field:jut op 'requestBody'))
  ?~  declaration  ~
  =/  body=(unit json)
    ?.  ?=([%o *] args)  ~
    (~(get by p.args) 'body')
  ?~  body
    ?.  |(discovery (request-body-required spec op))  ~
    `'body is required. Use describe to get the current input schema.'
  =/  schema=json
    ?:  discovery
      (discovery-schema spec declaration (get-json-string:jut op 'id') 12)
    (request-body-schema spec declaration)
  ::  Enforce the body container before serializing it as JSON. Scalar and
  ::  union schemas retain their own wire representation.
  =/  typ=@t  (get-json-string:jut schema 'type')
  ?:  ?&  =(~ u.body)
          =(b+.y (get-json-field:jut schema 'nullable'))
      ==
    ~
  ?:  &(=('object' typ) !?=([%o *] u.body))
    `'body must be a JSON object. Use describe to get the current input schema.'
  ?:  &(=('array' typ) !?=([%a *] u.body))
    `'body must be a JSON array. Use describe to get the current input schema.'
  ?.  ?=([%o *] u.body)  ~
  =/  required=(list json)  (get-json-array:jut schema 'required')
  |-
  ?~  required  ~
  ?.  ?=([%s *] i.required)  $(required t.required)
  ?:  (~(has by p.u.body) p.i.required)  $(required t.required)
  `(cat 3 'body.' (cat 3 p.i.required ' is required.'))
::
++  operation-input-schema
  |=  [spec=json path-template=@t path-item=json op=json]
  ^-  json
  =/  params=(list json)
    %+  weld
      (get-json-array:jut path-item 'parameters')
    (get-json-array:jut op 'parameters')
  =/  props=(map @t json)
    %-  ~(gas by *(map @t json))
    %+  murn  params
    |=  param=json
    (parameter-property spec param)
  =/  reqs=(list json)
    %+  murn  params
    |=  param=json
    (parameter-required spec param)
  =/  fallback-paths=(list @t)
    %+  skim  ~(tap in (extract-path-params path-template))
    |=  pname=@t
    !(~(has by props) pname)
  =?  props  ?=(^ fallback-paths)
    %-  ~(gas by props)
    %+  turn  fallback-paths
    |=  pname=@t
    ^-  [@t json]
    [pname (simple-schema-property 'string' 'Path parameter.')]
  =?  reqs  ?=(^ fallback-paths)
    %+  weld  reqs
    %+  turn  fallback-paths
    |=  pname=@t
    ^-  json
    s+pname
  =/  body-prop=(unit [name=@t prop=json])
    (request-body-property spec op)
  =?  props  ?=(^ body-prop)
    =/  [body-name=@t body-json=json]  u.body-prop
    (~(put by props) body-name body-json)
  =?  reqs  &(?=(^ body-prop) (request-body-required spec op))
    (snoc reqs s+'body')
  =/  defs=(map @t json)  (input-schema-definitions spec [%o props])
  %-  pairs:enjs:format
  :*  ['type' s+'object']
      ['properties' [%o props]]
      ['required' a+reqs]
      ?~  defs  ~
      ~[['components' (frond:enjs:format 'schemas' [%o defs])]]
  ==
::
::  The inputSchema is a standalone document. Keep local JSON pointers
::  resolvable there, copying each reachable component once even for cycles.
++  input-schema-definitions
  |=  [spec=json root=json]
  ^-  (map @t json)
  =/  pending=(list json)  ~[root]
  =/  defs=(map @t json)  ~
  |-
  ?~  pending  defs
  =/  node=json  i.pending
  =/  rest=(list json)  t.pending
  ?~  node  $(pending rest)
  ?+  -.node  $(pending rest)
    %a  $(pending (weld p.node rest))
    %o
      =.  rest  (weld (turn ~(tap by p.node) tail) rest)
      =/  ref=@t  (get-json-string:jut node '$ref')
      ?:  =('' ref)  $(pending rest)
      =/  chars=tape  (trip ref)
      ?.  ?=([@ @ *] chars)  $(pending rest)
      ?.  &(=('#' i.chars) =('/' i.t.chars))  $(pending rest)
      =/  parts=(list @t)  (split-json-pointer:jut t.t.chars)
      ?.  ?=([%components %schemas @ *] parts)  $(pending rest)
      =/  name=@t  i.t.t.parts
      ?:  (~(has by defs) name)  $(pending rest)
      =/  value=(unit json)
        (json-pointer-walk:jut spec ~['components' 'schemas' name])
      ?~  value  $(pending rest)
      $(defs (~(put by defs) name u.value), pending [u.value rest])
  ==
::
++  resolve-openapi-ref
  |=  [spec=json jon=json]
  ^-  json
  (resolve-openapi-ref-depth spec jon 8)
::
++  resolve-openapi-ref-depth
  |=  [spec=json jon=json depth=@ud]
  ^-  json
  ?:  =(0 depth)  jon
  ?~  jon  ~
  ?.  ?=(%o -.jon)  jon
  =/  ref=@t  (get-json-string:jut jon '$ref')
  ?:  =('' ref)  jon
  =/  target=(unit json)  (json-pointer-get:jut spec ref)
  ?~  target  jon
  (resolve-openapi-ref-depth spec u.target (sub depth 1))
::
++  parameter-property
  |=  [spec=json param=json]
  ^-  (unit [@t json])
  =/  param=json  (resolve-openapi-ref spec param)
  ?~  param  ~
  ?.  ?=(%o -.param)  ~
  =/  pin=@t  (get-json-string:jut param 'in')
  ?.  |(=(pin 'path') =(pin 'query'))  ~
  =/  pname=@t  (get-json-string:jut param 'name')
  ?:  =('' pname)  ~
  =/  desc=@t  (get-json-string:jut param 'description')
  =/  schema=json  (get-json-field:jut param 'schema')
  =/  typ=@t  (get-json-string:jut param 'type')
  =/  prop=json
    ?~  schema
      (simple-schema-property ?:(=('' typ) 'string' typ) desc)
    ?.  ?=(%o -.schema)
      (simple-schema-property ?:(=('' typ) 'string' typ) desc)
    (schema-with-description spec schema desc)
  `[pname prop]
::
++  parameter-required
  |=  [spec=json param=json]
  ^-  (unit json)
  =/  param=json  (resolve-openapi-ref spec param)
  ?~  param  ~
  ?.  ?=(%o -.param)  ~
  =/  pin=@t  (get-json-string:jut param 'in')
  ?.  |(=(pin 'path') =(pin 'query'))  ~
  =/  pname=@t  (get-json-string:jut param 'name')
  ?:  =('' pname)  ~
  ?:  =(pin 'path')  `s+pname
  =/  req=json  (get-json-field:jut param 'required')
  ?~  req  ~
  ?.  ?=(%b -.req)  ~
  ?.  p.req  ~
  `s+pname
::
++  request-body-property
  |=  [spec=json op=json]
  ^-  (unit [name=@t prop=json])
  =/  body=json  (resolve-openapi-ref spec (get-json-field:jut op 'requestBody'))
  ?~  body  ~
  ?.  ?=(%o -.body)  ~
  =/  desc=@t  (get-json-string:jut body 'description')
  =/  schema=json  (request-body-schema spec body)
  =/  prop=json
    ?~  schema
      (simple-schema-property 'object' desc)
    ?.  ?=(%o -.schema)
      (simple-schema-property 'object' desc)
    (schema-with-description spec schema desc)
  `['body' prop]
::
++  request-body-required
  |=  [spec=json op=json]
  ^-  ?
  =/  body=json  (resolve-openapi-ref spec (get-json-field:jut op 'requestBody'))
  ?~  body  %.n
  ?.  ?=(%o -.body)  %.n
  =/  req=json  (get-json-field:jut body 'required')
  ?~  req  %.n
  ?.  ?=(%b -.req)  %.n
  p.req
::
++  request-body-schema
  |=  [spec=json body=json]
  ^-  json
  ?~  body  ~
  ?.  ?=(%o -.body)  ~
  =/  content=json  (get-json-field:jut body 'content')
  ?~  content  ~
  ?.  ?=(%o -.content)  ~
  =/  media=(unit json)  (~(get by p.content) 'application/json')
  ?~  media  ~
  (resolve-openapi-ref spec (get-json-field:jut u.media 'schema'))
::
++  schema-with-description
  |=  [spec=json schema=json desc=@t]
  ^-  json
  =/  schema=json  (resolve-openapi-ref spec schema)
  ?~  schema  ~
  ?.  ?=(%o -.schema)  schema
  =/  prop=(map @t json)  p.schema
  =?  prop  &(!=('' desc) !(~(has by prop) 'description'))
    (~(put by prop) 'description' s+desc)
  [%o prop]
::
++  simple-schema-property
  |=  [typ=@t desc=@t]
  ^-  json
  =/  fields=(list [@t json])
    :~  ['type' s+typ]
    ==
  =?  fields  !=('' desc)
    (snoc fields ['description' s+desc])
  [%o (malt fields)]
::
++  json-query-value
  |=  val=json
  ^-  @t
  ?~  val  ''
  ?+  -.val  (en:json:html val)
    %s  p.val
    %n  p.val
    %b  ?:(p.val 'true' 'false')
  ==
::
++  resolve-base-url
  |=  [spec=json override=@t]
  ^-  @t
  =/  spec-base=@t  (get-spec-base-url spec)
  ::  if the spec only declares a relative path (Swagger 2.0
  ::  basePath without a host), append it to the operator's
  ::  upstream URL. Otherwise prefer the operator override; fall
  ::  back to the spec's full URL.
  ::
  =/  spec-base-t=tape  (trip spec-base)
  =/  spec-is-relative=?
    ?~  spec-base-t  %.n
    =('/' i.spec-base-t)
  ?:  &(!=('' override) spec-is-relative)
    =/  override-t=tape  (trip override)
    =?  override-t  &(!=(~ override-t) =('/' (rear override-t)))
      (snip override-t)
    (cat 3 (crip override-t) spec-base)
  ?:  !=('' override)  override
  spec-base
::
++  build-request
  |=  $:  base-url=@t
          op=[path=@t method=@t operation=json]
          args=json
          out-headers=(list [key=@t value=@t])
      ==
  ^-  request:http
  =/  path-params=(set @t)  (extract-path-params path.op)
  =/  repeated=(set @t)
    =/  params=json  (get-json-field:jut operation.op 'parameters')
    ?~  params  ~
    ?.  ?=(%o -.params)  ~
    %-  silt
    %+  murn  ~(tap by p.params)
    |=  [key=@t param=json]
    ?.  =(b+.y (get-json-field:jut param 'repeated'))  ~
    `key
  =/  api-url=@t
    =/  base-with-path=@t  (build-api-url base-url path.op args)
    =/  excluded=(set @t)  (~(put in path-params) 'body')
    =/  qs=@t  (build-args-query args excluded repeated)
    (cat 3 base-with-path qs)
  ::  build body for POST/PUT/PATCH
  =/  normalized-method=@t  (normalize-method method.op)
  =/  req-method=method:http
    ?+  normalized-method  %'GET'
      %'get'  %'GET'  %'post'  %'POST'  %'put'  %'PUT'
      %'patch'  %'PATCH'  %'delete'  %'DELETE'
    ==
  =/  has-body=?
    ?|  =(req-method %'POST')
        =(req-method %'PUT')
        =(req-method %'PATCH')
    ==
  =/  body=(unit octs)
    ?.  has-body  ~
    `(as-octs:mimes:html (en:json:html (get-request-body-json args)))
  =?  out-headers  has-body
    [['content-type' 'application/json'] out-headers]
  [req-method api-url out-headers body]
--
