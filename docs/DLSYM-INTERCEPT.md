# How the stub answers dlsym, and why "can not find function" is the expected signal

The application does not link against the plugin. It calls `dlopen` then `dlsym` for each
symbol by name. In this build both are intercepted.

## The interception

`wasm-bridge/lan_printer_agent.cpp:677` (linker flag `-Wl,--wrap=dlsym`):

```cpp
void *__wrap_dlsym(void *handle, const char *name)
{
    if (handle == &g_agent_handle) {
        auto &t = agent_calls();
        auto  it = t.find(name);
        return it == t.end() ? nullptr : it->second;
    }
    if (handle == &g_source_handle) return b3d_lan_camera_symbol(name);
    return __real_dlsym(handle, name);
}
```

So for the network plugin handle, **the entire plugin API is a lookup table**. A name in
the table returns a function pointer; a name missing from it returns `nullptr`, and the
application logs:

```
get_network_function  can not find function bambu_network_<name>
```

That message therefore means exactly one thing: **the name is not in the table**.

## What this implies for accepting a bundle

| Observation | Meaning |
|---|---|
| `can not find function bambu_network_x` | `x` is not in the 61-entry table |
| no such line for `x` | the table has it, and the app got a pointer |

It is a clean binary fact per symbol — no inference needed.

## And it explains the earlier count

The stock bundle has **no** working table at all (`b3d_cloud` string count = 0), so every
lookup fails: 84 distinct names the running app asked for.

With the stub linked, the 61 table entries answer. The names that remain missing will be:

* the ones the app uses that are **not** in the table (they need adding), and
* nothing else — there is no third possibility in this design.

That is why the acceptance signal is trustworthy: the mechanism has one failure mode and
it names it.

## A detail worth keeping

`__wrap_dlclose` returns 0 for both fake handles, so the application's cleanup does not
accidentally unload anything. And `__real_dlopen`/`__real_dlsym` still serve every other
handle, so nothing else in the app is affected by the interception.