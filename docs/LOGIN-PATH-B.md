# Path B — SUPERSEDED, and why

> **This document is kept for history, not as instructions.** It argued for handing the
> ticket to the app over the script-message channel. That route was later measured to be
> impossible in this build: the only listener for `user_ticket_login`
> (`WebUserLoginDialog.cpp:121`) is bound to the webview that loads
> `bambulab.cn/sign-in`, and a cross-origin page opens in a new tab with `noopener`
> instead of loading there. Three frames accepted the post and the app received nothing.
>
> **Current guidance is `HOW-TO-SIGN-IN.md`.** The ticket goes to the callback server,
> which calls `agentd ticket_login` — the same plugin sequence the app would have run.

Earlier I assumed the ticket had to come back to *our* callback server and then be
poked into agentd. For a while I believed reading the app changed that. It did not:
reading `GUI_App.cpp:6026` shows what the app *would* do with a ticket, but not how to
get one to it.

## What the app actually does with a ticket

`GUI_App.cpp:6026`:

```cpp
if (cmd == "user_ticket_login") {
    std::string ticket = j["data"]["ticket"];
    TicketLoginTask::perform_async(ticket, [this](TicketLoginTask::Result result) {
        if (m_agent && result.status == TicketLoginTask::Status::Success) {
            m_agent->change_user(result.login_info);
            if (m_agent->is_user_login()) { request_user_login(1); }
        }
    });
}
```

So the correct division of labour is:

```
browser tab: user signs in on bambulab.cn      (their account, their credentials)
   |
   v  ticket
page posts: {command:"user_ticket_login", data:{ticket:"..."}}
   |
   v
app's own TicketLoginTask -> m_agent->change_user() -> plugin
```

**The exchange is the app's job, not ours.** `TicketLoginTask` is not in the
open-source tree — it lives behind `libbambu_networking.so`, which is exactly the
closed component the project exists to keep. Trying to reimplement that exchange
would have been the "private scheme" I was told not to invent.

## What our bridge should therefore do

One thing: deliver a `user_ticket_login` message to the page when a ticket arrives.
Nothing about tokens, nothing about `get_my_token`.

## Where the ticket can come from

| Source | Requires | Status |
|---|---|---|
| the user's browser reaching `/cloud-login/callback?ticket=...` | Bambu honouring a redirect to us | **unverified** — needs a real account |
| the user pasting a ticket into `b3dCloudLogin(t)` | a ticket from anywhere | works today |
| reading it out of the official sign-in tab manually | the user watching the URL bar | works today, no code |

## Why redirect support is uncertain

Bambu's sign-in page is behind Cloudflare and its redirect expectations are not
documented. I can construct `?redirect_url=...` and it may be ignored, or rejected,
or require a whitelisted origin. **I will not claim it works until a real sign-in
proves it**, because a plausible-looking URL is not evidence — the same mistake as
the `get_localhost_url` handshake that turned out not to exist in the source.

## What is already correct

`b3dCloudLogin(ticket)` posts `user_ticket_login` with the right shape, and the
server side can already accept a ticket through `agentd`. So path C is functional
today; path B is path C plus an automated way to obtain the ticket.
