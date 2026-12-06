# Can the official login dialog actually run in this wasm build?

> **Status note.** This file records an investigation; the current instructions are in
> `HOW-TO-SIGN-IN.md`. Where the two differ, that file is right — the in-app dialog is
> not reachable in this build (see `WHY-TICKET-CANNOT-REACH-APP.md`), and the working
> route is the callback server calling `agentd ticket_login`.


The previous note corrected *which* path is real. This one answers whether that
path can work here at all, because the answer is not obvious: the dialog is a
modal nested event loop plus an embedded webview, and neither is free in a browser.

Three things have to be true, so each was checked in the wx wasm port.

## 1. Nested modal loops

`ShowUserLogin` does `login_dlg->ShowModal()` — a blocking nested loop while the
whole app is a single-threaded wasm module.

`owx/src/wasm/evtloop.cpp:149`:

```
// a modal loop takes input even when it was started from a yield (z15)
// a modal loop nests like on the desktop. Each pass hands the thread back to the
```

**Supported.** The port deliberately implements nesting by yielding back to the
browser between passes.

## 2. A webview backend

`WebView::CreateWebView` needs a real backend in wasm.

`owx/src/wasm/webview_wasm.cpp` — 310 lines:

```cpp
extern WXDLLIMPEXP_DATA_WEBVIEW(const char) wxWebViewBackendWasm[] = "wxWebViewWasm";
wxIMPLEMENT_DYNAMIC_CLASS(wxWebViewWasm, wxWebView);
bool wxWebViewWasm::Create(wxWindow* parent, wxWindowID id, const wxString& url, ...)
```

**Supported.** It is a genuine implementation, not a stub, and it requires a
top-level parent — which `ZUserLogin` is.

## 3. The dialog is actually instantiated

`GUI_App.cpp:4827`:

```cpp
if (!login_dlg) login_dlg = new ZUserLogin();
else { delete login_dlg; login_dlg = new ZUserLogin(); }
login_dlg->ShowModal();
```

**Reached** when the app asks the user to sign in.

## Conclusion

The official login path is viable in this build:

```
app -> ShowUserLogin -> ZUserLogin (modal) -> wxWebViewWasm -> bambulab.cn/sign-in
    -> user signs in -> page posts user_login/user_ticket_login
    -> handle_script_message -> m_agent->change_user(...)
```

The last hop is the one this project changed: `m_agent` is our stub, so
`change_user` forwards the ticket to agentd, which runs the real plugin.

## What is still unproven, stated plainly

- I have not watched that dialog open in a browser. The build with the cloud
  bridge is still compiling.
- Cloudflare sits in front of `bambulab.cn/sign-in`; a normal browser usually
  clears it, a headless one may not.
- The main-page `HandleStudio` I injected is a fallback for commands posted to the
  main window; the real conversation happens inside the webview frame with its own
  handler.

So: the mechanism is sound by construction and each prerequisite is present in the
port, but "I read the source and the pieces exist" is weaker than "I watched it
work". That last step needs the bundle and a human.
