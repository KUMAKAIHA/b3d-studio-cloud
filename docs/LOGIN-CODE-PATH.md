# The login path, end to end in the app's own code

`GUI_App::handle_script_message` (`GUI_App.cpp:6012`) is where a ticket becomes a session.
Reading it settles what the 16 missing symbols are actually for.

## The handler

```cpp
if (cmd == "user_ticket_login") {
    std::string ticket = j["data"]["ticket"];
    TicketLoginTask::perform_async(ticket, [this](TicketLoginTask::Result result) {
        if (m_agent && result.status == TicketLoginTask::Status::Success) {
            m_agent->change_user(result.login_info);          // <-- change_user
            if (m_agent->is_user_login()) { request_user_login(1); }
        }
    });
}
```

So the chain is:

```
ticket
  -> TicketLoginTask::perform_async        (inside libbambu_networking.so)
  -> get_my_token / get_my_profile          (the plugin talks to Bambu)
  -> result.login_info
  -> m_agent->change_user(login_info)       <-- one of the 16 missing symbols
  -> is_user_login()
  -> request_user_login(1)
```

**`change_user` is not a side path — it is the step that installs the session.** Without
it, a successful token exchange leaves the app still logged out.

## Which of the 16 sit on this path

| Symbol | Role |
|---|---|
| `connect_server` | brings the plugin's HTTP stack up (`GUI_App.cpp:6251`, the only caller) |
| `refresh_connection` | keeps the session alive |
| `send_message` | the request/response channel to Bambu |
| `change_user` | **installs the logged-in user** |
| `get_user_name`, `get_user_avatar` | what the UI shows once signed in |
| `start/stop/add/del_subscribe`, `enable_multi_machine` | device and job updates after login |
| `user_logout` | the reverse |

Every one of them is on the path or immediately after it. **The 16 are not a random
subset — they are the login path and its consequences.**

## Why the studio cannot sign in with the stock bundle

Not because a message is misrouted, and not because the plugin is absent. Because the app
asks for `change_user` by name, the lookup table is empty, `dlsym` returns `nullptr`, and
`NetworkAgent`'s wrapper returns its "not supported" default. `TicketLoginTask` may even
succeed — and then `change_user` does nothing.

## And why the ticket callback route still worked in testing

Because that route does not go through the app at all: `login.mjs:97` calls
`agentd ticket_login`, and **agentd** calls the real plugin symbols from the native host —
where `libbambu_networking.so` is actually loaded and its symbols are real, not a table.

Two different paths to the same plugin:

| Path | Symbols come from | Works today |
|---|---|---|
| app (`wx` script message) | the wasm table | no — table empty in stock bundle |
| gateway -> agentd | the real `.so` via `dlopen` | **yes — verified with a bad ticket** |

That asymmetry is the whole design: the app needs the stub, the server does not.