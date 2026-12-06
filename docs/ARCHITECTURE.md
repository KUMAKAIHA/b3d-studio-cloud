# Architecture

## The three layers

```
┌────────────────────────────────────────────────────────────┐
│ browser                                                    │
│   BambuStudio compiled to wasm (GUI, slicer, everything)   │
│   + lan-printer-link.js: one outbound WebSocket            │
└───────────────────────┬────────────────────────────────────┘
                        │ ws
┌───────────────────────┴────────────────────────────────────┐
│ nginx (211)  TLS, auth, routing                            │
└───────────────────────┬────────────────────────────────────┘
                        │ unix socket
┌───────────────────────┴────────────────────────────────────┐
│ agentd                                                     │
│   parent : dlopen plugin once, accept, fork per session     │
│   child  : create_agent() -> real Bambu Cloud              │
└───────────────────────┬────────────────────────────────────┘
                        │ TLS
                   api.bambulab.cn
```

## Why the plugin cannot live in the wasm build

`libbambu_networking.so` is an **x86-64 ELF**. A wasm module cannot `dlopen` it.
That is the hard reason the cloud has to be a server-side process, and it is why
`slicers.wasm` replaces the plugin with a LAN-only stub instead.

## Why one process per user

Measured, not assumed:

```
create_agent() call #1 -> 0x...610
create_agent() call #2 -> 0x...610     <- same pointer
create_agent() call #3 -> 0x...610     <- same pointer
```

The plugin keeps one agent in process globals. Threads share it; only a new
**process** gets its own. `fork()` after `dlopen` is the cheap way to get that:

| | RSS |
|---|---|
| parent after dlopen | 52.9 MB |
| each forked child, agent started | +2.6 MB |

The 64 MB of plugin text/rodata stays shared read-only.

## Consequence: no account system

Because each user gets a private child process with its own config dir, the
**user's Bambu account is the identity**. There is nothing to administer:

- no credential store on the server
- no multi-tenant toggle
- no admin account management
- user A cannot see user B's printers — they are not in the same address space

This was the user's stated preference ("最好不要这个独立的账户登录功能"), and the
singleton discovery is what makes it possible rather than a compromise.

## Init sequence (must match GUI_App::on_init_network)

```
set_config_dir
init_log
set_cert_file          <- resources/cert/slicer_base64.cer
set_extra_http_header  <- X-BBL-Client-*, X-BBL-Device-ID
set_country_code
set_queue_on_main_fn   <- real loop thread, not inline
callbacks (message, user_login, server_connected, ssdp, ...)
start
```

## Login

Official chain, copied from `HttpServer.cpp::TicketLoginTask`:

```
ticket --get_my_token--> {accessToken, refreshToken, expiresIn}
       --get_my_profile(accessToken)--> {uidStr, name, account, avatar}
       --change_user(login_info)--> signed in
```

agentd implements that chain verbatim and exposes it as `ticket_login`.
