# The table is deliberately split: local symbols here, cloud symbols not

`wasm-bridge/lan_printer_agent.cpp:559` says it in a comment:

```cpp
// The table NetworkAgent's dlsym look-ups read. Names not here are calls for the cloud:
// they stay unset, and NetworkAgent.cpp's wrappers then return their "not supported"
// defaults. ft_* = the refusing tunnel above.
const std::map<std::string, void *> &agent_calls()
{
    static const std::map<std::string, void *> t = { ... };
    return t;
}
```

So a name missing from the table is **not necessarily a bug**. It can be one of two
things, and the difference matters for reading the acceptance output:

| Missing name | Meaning | Correct behaviour |
|---|---|---|
| a cloud call (mall, HMS snapshot, AMS sync…) | deliberately absent | `get_network_function` warns once; the feature is unavailable |
| a **local** call the stub should own | a real gap | would show as a broken local feature |

The comment above `connect_server` in the table shows the cloud ones **are** present — that
one is in the table, forwarding to `b3d_cloud_connect_server`, because the native plugin
hosts the session. So the split is not "local vs cloud" but "**does this need the native
plugin**".

## Initialisation order is not a hazard

The table is a **function-local static**, so it is constructed on first call and complete
from then on. There is no window in which `dlsym` could see a partial table.

That rules out a failure mode I wanted to exclude: a build where the symbols exist but a
late lookup sees an empty map.

## What to read in the acceptance output, precisely

```
can not find function bambu_network_<name>
```

| For | Verdict |
|---|---|
| `connect_server`, `send_message`, `change_user`, `is_server_connected`, the subscribe family | **should be absent** after the patch — these are in the table |
| `get_hms_snapshot`, `sync_ams_filaments`, `get_mall_*` | **expected to remain** — never implemented, and the app degrades gracefully |

So the acceptance is not "zero missing symbols". It is: **the names that are in the table
must stop being reported missing**, and the rest may stay.

Stated as a check:

```
for each of the 61 table names:  must NOT appear as "can not find function"
for names outside the table:    appearing is acceptable
```

That is a precise, falsifiable criterion, and it avoids the trap of chasing the count to
zero when the design never intended zero.