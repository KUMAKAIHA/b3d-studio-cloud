# The wasm <-> page contract, as this build actually implements it

Ten defects in this project came from assuming a contract instead of reading the
one the build uses. This file records what was verified, so nobody has to rediscover
it by watching a call hang.

## 1. Reaching wasm from the page

```js
const p = stringToNewUTF8(text);
if (!Module.wxCall || !Module.wxCall('_b3d_lan_incoming', [p], { free: [0] }))
    Module._free(p);
```

- `stringToNewUTF8` — the port's allocator (malloc + encode). Not a hand-rolled
  `lengthBytesUTF8/_malloc/stringToUTF8` sequence.
- `Module.wxCall(name, args, {free:[...]})` — the port's dispatcher; it takes
  ownership of the listed arguments.
- `Module._free` only when `wxCall` refused.

Source: `printer-link/lan-printer-link.js`, `deliver()`.

## 2. Reaching the page from wasm

```cpp
MAIN_THREAD_EM_ASM({ /* js */ }, arg);
```

Safe to call from a **worker thread**: `MAIN_THREAD_EM_ASM` marshals onto the main
thread. The official code does this on the print paths, which run on worker
threads, in exactly the same `open_waiter → send → next_answer` shape used here.

Verified by reading `send_file()` in the same stub: worker-thread caller,
`MAIN_THREAD_EM_ASM` for the send, then a blocking wait on a mutex/condvar. No
special handling required.

## 3. Request/reply ids

```cpp
if (m.contains("id") && m["id"].is_number_integer()) {
    g_waiters.find(m["id"].get<int>())
}
```

The id **must be a JSON number**. `split('\t')` yields strings, so a relay path has
to `parseInt`. A string id silently fails the type test and the call times out with
no error.

## 4. Replies with no page-side waiter

A relayed request's waiter lives in the wasm, so the JS reply handler must not
drop it:

```js
var cb = pending[m.id];
if (cb) { ...; return; }
deliver({ id: parseInt(m.id, 10), status: m.status, payload: m.payload || '' });
```

## 5. Two different destinations

| Message kind | Goes to | Why |
|---|---|---|
| printer ops | `B3DLan` | home-network helper speaks MQTT/FTPS |
| cloud ops | `B3DCloud` | our gateway speaks to agentd |

Sending a cloud op to `B3DLan` means a service that does not know the op drops it.

## 6. Symbol visibility

`b3d_cloud_*` is **not** exported to JS. It is reached by `dlsym` on the stub
handle, so:

- `WebAssembly.Module.exports()` will not list it — correct
- a string search in the binary **will** find it — the right acceptance check

Verified: the patched module is a valid 92-export wasm, and its cloud symbols are
present as strings but absent from the export list.

## 7. What CI must produce, and the order it must do it

```
1. check out slicers.wasm        (the build's own tree)
2. check out this repo           (our overlay)
3. copy the stub + bridge in     (lan_printer_agent.cpp, b3d-cloud.js)
4. add --pre-js for the bridge   (else the page never defines B3DCloud)
5. add LINK_DEPENDS for it       (else edits never relink)
6. build
```

Steps 4 and 5 must patch the real `CMakeLists.txt` and verify on disk; a patch that
edits a temp copy reports success and changes nothing.

## 8. Acceptance

```
wasm strings contain b3d_cloud       -> C++ side patched
emitted js contains B3DCloud         -> bridge really pre-js'd
emitted js contains /cloud           -> bridge points at the gateway
emitted js contains b3d_lan_incoming -> entry reachable
```

Checking only the first would pass a bundle that defines the cloud functions but
never ships the page half.
