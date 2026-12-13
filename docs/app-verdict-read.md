# The printer list: reading the app's own verdict instead of guessing

The app prints its own judgement, and `docs/PLUGIN-VERDICT.md` explains how to read it. This round used
it, and the result corrects what the two previous diagnosis documents implied.

## What the app says (real browser on 202, `?log=info`)

    [GUI_App.cpp:2258 is_compatibility_version] m_networking_compatible=1     (5 times)
    can not find function bambu_network_<name>                                 (22 names, once each)
    canvases: 37, 14925 console lines captured

`m_networking_compatible=1` is the application asserting it can reach the cloud. It is not a proxy string
in a binary - it is the program's own verdict, which the earlier documents treat as the strongest signal.

## The 22 missing names, checked against the stub table

`wasm-bridge/lan_printer_agent.cpp` owns 107 names. **None of the 22 reported-missing names is one of
them**, which per `docs/ACCEPTANCE-CRITERION.md` is the acceptable case ('names outside the table may
remain; only table names must stop being reported').

That matters because three of the 22 look alarming and are not:

    bambu_network_get_my_token        - the wasm side never calls it; agentd has its own ticket_login
    bambu_network_get_my_profile        path via api.get_my_token, resolved inside the plugin
    bambu_network_user_logout

An earlier reading of `ticket_login` in agentd confirmed this: it needs `get_my_token`, `get_my_profile`,
`change_user` on the **plugin handle**, not on the wasm table. So their absence from the table is not the
fault. I had started to call `get_my_token` missing 'the direct cause' - that was wrong, and the table
split is what disproves it.

## How a cloud command actually travels

Reading `cloud_call` (wasm-bridge:142) settles what a caller can and cannot conclude:

    page_send("<id>\t<cmd>\t<payload>")     -> bridge -> gateway -> agentd -> plugin
    // do NOT block: the GUI thread is the one that must deliver the reply, so a blocking
    // wait holds the thread that would answer it
    returns the last CACHED value; refresh happens in the background

So every cloud widget shows the **previous** round's answer, and the first paint shows nothing. Any
diagnosis that fires a command once and reads the reply is measuring the cache, not the call.

`b3d_cloud_srv_connected` forwards to agentd's `server_connected` and requires the string `"1"`.
`b3d_cloud_query_bind_status` forwards `query_bind` and parses `<rc>\t<code>\t<body>`. The 404 observed
earlier is the third field of that parse - the body the plugin returned from the Bambu API.

## What is established, and what is still a hypothesis

Established by measurement:

- the app reports the plugin compatible (1)
- the stub table is complete for every name the app complained about; the complaints are the by-design set
- the 404 is not synthesized by the bridge: no 404 in wasm-bridge, only in gateway/admin.mjs and
  gateway/login.mjs for ordinary HTTP, unreachable from this path
- agentd's plugin is loaded and its calls resolve (8 mappings in /proc/<pid>/maps, 98 node names in agentd)

Still a hypothesis: that the plugin's `query_bind` reaches the Bambu API and is refused because the route
has moved on. `docs/plugin-provenance.md` showed there is no newer Linux copy to test against, and the
plugin's own strings are obfuscated, so the request path cannot be read out.

## Next step that would settle it

Capture the plugin's outbound HTTP rather than infer it. The container has no `tcpdump` or `strace`, but
the request goes to `api.bambulab.cn` over TLS; a local TLS-terminating proxy plus `SSL_CERT_FILE` would
make the real path visible, and that is a contained change on 202 only, with a rollback of one environment
variable.